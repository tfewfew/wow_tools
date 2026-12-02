"""Fit a deterministic icon pixel transform against paired AI redraws."""

import argparse
from dataclasses import asdict, dataclass
import hashlib
from io import BytesIO
from itertools import product
import json
import os
from pathlib import Path, PureWindowsPath
from tempfile import TemporaryDirectory
from zipfile import BadZipFile, ZIP_DEFLATED, ZipFile, ZipInfo

import numpy as np
from PIL import Image


TOOL = Path(__file__).resolve().parent
ICON_MAKER = TOOL.parent.parent
RELEASE_FILE = ICON_MAKER.parent.parent / "skills/wow-tools/scripts/clean-icons-release.json"
SAMPLES = {"box": Image.Resampling.BOX, "nearest": Image.Resampling.NEAREST}
LUMA = np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
EDGE_RANGE = 0.26
HIGHLIGHT_LEVEL = 0.84


@dataclass(frozen=True)
class Profile:
    grid: int
    colors: int
    sampling: str
    gamma: float = 1.0
    contrast: float = 1.0
    saturation: float = 1.0

    def __post_init__(self):
        if not 8 <= self.grid <= 64 or not 4 <= self.colors <= 32 or self.sampling not in SAMPLES:
            raise ValueError("Invalid grid size, palette size, or sampling method")
        if not all(0.5 <= factor <= 2 for factor in (self.gamma, self.contrast, self.saturation)):
            raise ValueError("Gamma, contrast, and saturation must be between 0.5 and 2")


def source_blocks(icon, grid):
    width, height = grid
    rgba = icon.resize((width * 4, height * 4), Image.Resampling.BOX)
    return (np.asarray(rgba, dtype=np.float32)
            .reshape(height, 4, width, 4, 4)
            .transpose(0, 2, 1, 3, 4).reshape(height, width, 16, 4) / 255)


def quantize_colors(colors, count):
    strip = Image.fromarray(colors[np.newaxis])
    reduced = strip.quantize(colors=count, method=Image.Quantize.MEDIANCUT,
                             dither=Image.Dither.NONE)
    return np.asarray(reduced.convert("RGB"))[0]


def protect_palette(colors, highlights, highlight_rgb, limit):
    # Keep bright cells on a separate palette, so a small highlight cannot be
    # absorbed into a large cluster of midtones during adaptive color reduction.
    result = np.empty_like(colors)
    if not highlights.any():
        return quantize_colors(colors.reshape(-1, 3), limit).reshape(colors.shape)
    highlight_limit = limit if highlights.all() else limit // 3
    result[highlights] = quantize_colors(highlight_rgb[highlights], highlight_limit)
    if not highlights.all():
        result[~highlights] = quantize_colors(colors[~highlights], limit - highlight_limit)
    return result


def convert(icon, profile):
    original = icon.convert("RGBA")
    width, height = original.size
    side = max(width, height)
    grid = (
        max(1, min(width, round(profile.grid * width / side))),
        max(1, min(height, round(profile.grid * height / side))),
    )
    small = original.resize(grid, SAMPLES[profile.sampling]).convert("RGB")
    colors = np.asarray(small, dtype=np.float32) / 255
    samples = source_blocks(original, grid)
    rgb = samples[:, :, :, :3]
    visible = samples[:, :, :, 3] > 0
    highlight_visible = samples[:, :, :, 3] >= 0.5

    # In cells spanning an edge, use an actual source color close to the
    # representative sample. An average can mix the subject and its backdrop.
    components = np.where(visible[:, :, :, None], rgb, 0)
    edges = np.max(np.ptp(components, axis=2), axis=2) >= EDGE_RANGE
    distance = np.sum((rgb - colors[:, :, None, :]) ** 2, axis=3)
    selected = np.argmin(np.where(visible, distance, 4), axis=2)
    edge_colors = np.take_along_axis(rgb, selected[:, :, None, None], axis=2)[:, :, 0]
    colors = np.where(edges[:, :, None], edge_colors, colors)

    # Keep bright cells without allowing the bright side of an edge to consume
    # a dark center between neighboring highlight cells.
    luma = np.where(highlight_visible, rgb @ LUMA, 0)
    hot = luma >= HIGHLIGHT_LEVEL
    hot_count = np.count_nonzero(hot, axis=2)
    nearby = np.pad((hot_count > 0).astype(np.uint8), 1)
    bright_neighbors = nearby[:-2, 1:-1] + nearby[2:, 1:-1] + nearby[1:-1, :-2] + nearby[1:-1, 2:]
    dark_edge = (luma[:, :, 5] < 0.42) & (bright_neighbors >= 2) & (hot_count < 8)
    highlights = ((hot_count >= 3) | (luma.max(axis=2) >= 0.96)) & ~dark_edge
    highlight_rgb = np.sum(rgb * hot[:, :, :, None], axis=2) / np.maximum(hot_count, 1)[:, :, None]
    gray = (colors @ LUMA)[:, :, None]
    tone = np.clip((gray - 0.5) * profile.contrast + 0.5, 0, 1) ** profile.gamma
    adjusted = np.clip(tone + (colors - gray) * profile.saturation, 0, 1)
    reduced = protect_palette(np.rint(adjusted * 255).astype(np.uint8), highlights,
                              np.rint(highlight_rgb * 255).astype(np.uint8), profile.colors)
    output = Image.fromarray(reduced).resize(original.size, Image.Resampling.NEAREST)
    output.putalpha(original.getchannel("A"))
    return output


def appearance(icon):
    # Use a shared resolution and soft thresholds to tolerate small AI grid drift.
    rgb = Image.new("RGB", icon.size)
    alpha = icon.convert("RGBA")
    rgb.paste(alpha, mask=alpha.getchannel("A"))
    pixels = np.asarray(rgb.resize((128, 128), Image.Resampling.NEAREST), dtype=np.float32) / 255
    luma = pixels @ LUMA
    chroma = np.ptp(pixels, axis=2)
    adjacent = np.concatenate([np.max(np.abs(np.diff(pixels, axis=axis)), axis=2).ravel()
                               for axis in (0, 1)])
    bins = (pixels * 7.99).astype(np.intp)
    counts = np.bincount((bins[:, :, 0] * 64 + bins[:, :, 1] * 8 + bins[:, :, 2]).ravel(), minlength=512)
    frequency = counts[counts > 0] / luma.size
    palette_entropy = -np.sum(frequency * np.log2(frequency)) / 9
    return (
        np.quantile(luma, [0.10, 0.25, 0.50, 0.75, 0.90]),
        np.quantile(chroma, [0.25, 0.50, 0.75, 0.90]),
        np.array([np.mean(adjacent <= 0.022), np.mean(adjacent >= 0.16), adjacent.mean()]),
        np.array([palette_entropy]),
    )


METRICS = ("tone", "chroma", "edges", "palette")
WEIGHTS = np.array([1.0, 0.8, 2.0, 0.85])


def score(actual, target):
    errors = np.array([np.mean(np.abs(left - right)) for left, right in zip(actual, target, strict=True)])
    return {"score": float(errors @ WEIGHTS / WEIGHTS.sum()),
            **{key: float(value) for key, value in zip(METRICS, errors, strict=True)}}


def baseline(image):
    size = tuple((side + 2) // 3 for side in image.size)
    # Pixel Beads picks the lower source pixel where a destination center ties.
    indices = [((2 * np.arange(cells) + 1) * pixels - 1) // (2 * cells)
               for pixels, cells in zip(image.size, size, strict=True)]
    rgba = np.asarray(image.convert("RGBA"))
    grid = Image.fromarray(rgba[indices[1][:, None], indices[0][None, :]])
    return grid.resize(image.size, Image.Resampling.NEAREST)


def preservation(source, output):
    # On 128 px samples, one output cell represents exactly four source pixels
    # along either axis. Measure bright-cell recall and adjacent color steps.
    grid = (32, 32)
    samples = source_blocks(source, grid)
    old_centers = samples[:, :, 5, :3]
    small = np.asarray(output.convert("RGB").resize(grid, Image.Resampling.NEAREST), dtype=np.float32) / 255
    eligible = np.max(np.where(samples[:, :, :, 3] >= 0.5, samples[:, :, :, :3] @ LUMA, 0), axis=2) >= HIGHLIGHT_LEVEL
    retained = small @ LUMA >= HIGHLIGHT_LEVEL - 0.005
    old_edges = [np.max(np.abs(np.diff(old_centers, axis=axis)), axis=2) >= 0.30 for axis in (0, 1)]
    new_edges = [np.max(np.abs(np.diff(small, axis=axis)), axis=2) >= 0.20 for axis in (0, 1)]
    return {
        "brightCells": int(eligible.sum()), "brightCellsKept": int((eligible & retained).sum()),
        "strongEdges": sum(int(edge.sum()) for edge in old_edges),
        "strongEdgesKept": sum(int((a & b).sum()) for a, b in zip(old_edges, new_edges, strict=True)),
    }


def fit(dataset, output_profile, report_path, preview_dir):
    split = json.loads((dataset / "split.json").read_text(encoding="utf-8"))
    ordered, holdout_names = split["ordered"], set(split["holdout"])
    if len(ordered) != len(set(ordered)) or not holdout_names or not holdout_names < set(ordered):
        raise ValueError("Invalid sample split")
    pairs = {}
    for name in ordered:
        if PureWindowsPath(name).name != name:
            raise ValueError(f"Invalid sample name: {name}")
        with Image.open(dataset / "source" / f"{name}.png") as source:
            icon = source.convert("RGBA")
        with Image.open(dataset / "ai" / f"{name}.png") as target:
            desired = appearance(target)
        pairs[name] = (icon, desired)
    training = [pair for name, pair in pairs.items() if name not in holdout_names]

    def training_score(profile):
        return float(np.mean([score(appearance(convert(icon, profile)), target)["score"]
                              for icon, target in training]))

    geometry = [Profile(32, colors, sampling) for colors, sampling in product((12, 14, 16, 18, 20), SAMPLES)]
    geometry.sort(key=training_score)
    candidates = list(dict.fromkeys(
        Profile(start.grid, start.colors, start.sampling, gamma, contrast, saturation)
        for start, (gamma, contrast, saturation) in product(
            geometry[:4], product((0.88, 1.0, 1.12), (1.0, 1.12, 1.24), (0.92, 1.0, 1.12)))
    ))
    profile = min(candidates, key=training_score)
    for path in (output_profile, report_path):
        path.parent.mkdir(parents=True, exist_ok=True)
    output_profile.write_text(json.dumps(asdict(profile), indent=2) + "\n", encoding="utf-8")

    preview_dir.mkdir(parents=True, exist_ok=True)
    results = {}
    for name, (icon, target) in pairs.items():
        output = convert(icon, profile)
        output.save(preview_dir / f"{name}.png")
        results[name] = {
            "split": "holdout" if name in holdout_names else "train",
            "origin": score(appearance(icon), target),
            "nearest3": score(appearance(baseline(icon)), target),
            "fitted": score(appearance(output), target),
            "preservation": preservation(icon, output),
        }
    methods = ("origin", "nearest3", "fitted")
    aggregate = {
        group: {method: float(np.mean([item[method]["score"] for item in results.values()
                                      if item["split"] == group])) for method in methods}
        for group in ("train", "holdout")
    }
    report = {
        "profile": asdict(profile),
        "geometryCandidates": len(geometry),
        "toneCandidates": len(candidates),
        "weights": dict(zip(METRICS, map(float, WEIGHTS), strict=True)),
        "meanStyleDistanceLowerIsBetter": aggregate,
        "images": results,
    }
    report_path.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(asdict(profile)), flush=True)
    print(json.dumps(aggregate), flush=True)


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def build_pack(source, output, flavor, profile):
    release = json.loads(RELEASE_FILE.read_text(encoding="utf-8"))
    source_hash = digest(source)
    if source_hash != release["sha256"]:
        raise ValueError("Source differs from the locked IconMaker origin ZIP")
    manifest = output.with_suffix(".zip.json")
    if output.suffix.lower() != ".zip" or output.exists() or manifest.exists():
        raise ValueError("Output and its manifest must be new ZIP and ZIP.JSON files")

    output.parent.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory(prefix=".pixel-fit-", dir=output.parent) as directory:
        packed = Path(directory) / output.name
        with ZipFile(source) as upstream, ZipFile(packed, "w") as archive:
            entries = [entry for entry in upstream.infolist()
                       if entry.filename.casefold().startswith("icons/")
                       and entry.filename.lower().endswith(".tga")]
            names = [entry.filename.split("/")[-1] for entry in entries]
            if len(entries) != release["textureCount"] or len({name.casefold() for name in names}) != len(entries):
                raise ValueError("Source texture inventory differs from the locked release")
            for index, (entry, name) in enumerate(zip(entries, names, strict=True), start=1):
                if entry.filename.count("/") != 1 or PureWindowsPath(name).name != name:
                    raise ValueError(f"Invalid source member: {entry.filename}")
                with upstream.open(entry) as stream, Image.open(stream, formats=["TGA"]) as icon:
                    pixels = convert(icon, profile)
                buffer = BytesIO()
                pixels.save(buffer, format="TGA")
                archive.writestr(ZipInfo(f"ICONS/{name}", date_time=entry.date_time), buffer.getvalue(),
                                 compress_type=ZIP_DEFLATED, compresslevel=3)
                if index % 4000 == 0 or index == len(entries):
                    print(f"{index:,}/{len(entries):,} textures", flush=True)
        packed_manifest = Path(directory) / manifest.name
        metadata = {
            "sourceVersion": release["version"], "sourceSha256": source_hash,
            "outputSha256": digest(packed), "textureCount": len(entries), "flavor": flavor,
            "format": "rgba-tga", "pixelSize": round(128 / profile.grid),
            "effect": "tool_pixel_fit", "profile": asdict(profile),
        }
        packed_manifest.write_text(json.dumps(metadata, indent=2) + "\n", encoding="utf-8")
        os.link(packed, output)
        try:
            os.link(packed_manifest, manifest)
        except OSError:
            if output.samefile(packed):
                output.unlink()
            raise
    print(output, flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    fitting = commands.add_parser("fit", help="fit and evaluate a profile with paired PNG samples")
    fitting.add_argument("dataset", type=Path)
    fitting.add_argument("--profile", type=Path, required=True)
    fitting.add_argument("--report", type=Path, required=True)
    fitting.add_argument("--preview-dir", type=Path, required=True)
    packing = commands.add_parser("pack", help="convert the locked IconMaker pack")
    packing.add_argument("output", type=Path)
    packing.add_argument("--source", type=Path, default=ICON_MAKER / "origin.zip")
    packing.add_argument("--flavor", choices=("forerver", "titan"), required=True)
    packing.add_argument("--profile", type=Path, default=TOOL / "profile.json")
    options = parser.parse_args()
    try:
        if options.command == "fit":
            fit(options.dataset, options.profile, options.report, options.preview_dir)
        else:
            profile = Profile(**json.loads(options.profile.read_text(encoding="utf-8")))
            build_pack(options.source, options.output, options.flavor, profile)
    except (BadZipFile, OSError, ValueError) as error:
        parser.exit(1, f"{parser.prog}: {error}\n")


if __name__ == "__main__":
    main()
