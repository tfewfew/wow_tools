"""Build a matte TGA variant of the pinned Clean Icons release."""

import argparse
from concurrent.futures import ProcessPoolExecutor
from contextlib import contextmanager
import hashlib
from io import BytesIO
import json
import os
from pathlib import Path, PurePosixPath
from shutil import copyfile
from tempfile import NamedTemporaryFile
from zipfile import ZIP_STORED, ZipFile, ZipInfo
from zlib import crc32

import numpy as np
from PIL import Image, ImageFilter


LUMA = np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
TONE_IN = np.array([0, .08, .25, .48, .70, .88, 1], dtype=np.float32)
TONE_OUT = np.array([.074, .119, .263, .437, .595, .712, .798], dtype=np.float32)
MATTE_STRENGTH = .55
ICON_MAKER = Path(__file__).resolve().parents[2]
RELEASE_FILE = ICON_MAKER.parents[1] / "skills" / "wow-tools" / "scripts" / "clean-icons-release.json"
CLIENTS = ("titan", "forerver")
SOURCE_ZIP = None


def paint_base(rgb, luma, alpha, radius=3):
    """Blend the least variable neighborhoods to retain edges between color blocks."""
    channels = np.dstack((rgb, luma, luma * luma)) * alpha[..., None]
    channels = np.dstack((channels, alpha))
    padded = np.pad(channels, ((radius + 1, radius), (radius + 1, radius), (0, 0)), mode="edge")
    sums = padded.cumsum(axis=0).cumsum(axis=1)
    span = radius + 1
    windows = sums[span:, span:] - sums[span:, :-span] - sums[:-span, span:] + sums[:-span, :-span]
    weights = np.maximum(windows[..., 5:], 1e-4)
    means = windows[..., :5] / weights
    variance = np.maximum(0.0, means[..., 4] - means[..., 3] ** 2)
    certainty = np.minimum(1.0, weights[..., 0] / (span * span)) / (.0008 + variance) ** 2
    height, width = luma.shape
    total = np.zeros_like(rgb)
    total_weight = np.zeros_like(luma)
    for y, x in ((0, 0), (0, radius), (radius, 0), (radius, radius)):
        region = np.s_[y:y + height, x:x + width]
        weight = certainty[region]
        total += means[region][..., :3] * weight[..., None]
        total_weight += weight
    return np.where(alpha[..., None] > 0, total / total_weight[..., None], rgb)


def brush_marks(size, luma, seed):
    """Vary the dominant stroke direction and scale across the image."""
    width, height = size
    rng = np.random.default_rng(seed)
    side = int(np.hypot(width, height)) + 2
    x, y = (side - width) // 2, (side - height) // 2
    crop = x, y, x + width, y + height

    def stroke_field(rows, columns, angle):
        strip = rng.integers(0, 256, (max(2, rows), max(2, columns)), dtype=np.uint8)
        noise = Image.fromarray(strip).resize((side, side), Image.Resampling.BICUBIC)
        return np.asarray(noise.rotate(angle, Image.Resampling.BILINEAR).crop(crop), dtype=np.float32) / 255 - .5

    direction = stroke_field(6, 5, 11)
    tilt = int(rng.integers(-13, 14))
    forward = .72 * stroke_field(side // 4, side // 19, 39 + tilt) + .28 * stroke_field(side // 2, side // 10, 28 + tilt)
    backward = .72 * stroke_field(side // 4, side // 17, -36 + tilt) + .28 * stroke_field(side // 2, side // 9, -48 + tilt)
    dy, dx = np.gradient(luma)
    edges = (2 * dx * dy) / (.0008 + dx * dx + dy * dy)
    orientation = np.clip(.5 + 2.4 * direction + .22 * edges, .04, .96)
    return forward * orientation + backward * (1 - orientation)


def matte(image, seed):
    source = np.array(image.convert("RGBA"))
    rgb = source[..., :3].astype(np.float32) / 255
    alpha = source[..., 3].astype(np.float32) / 255
    luma = rgb @ LUMA
    base = paint_base(rgb, luma, alpha)
    base_luma = base @ LUMA
    detail = luma - base_luma
    # Compress fine white glints and broader hot spots separately.
    peak = np.clip((luma - .40) / .45, 0, 1)
    diffuse = np.clip(luma - (.32 + .36 * peak) * np.maximum(detail, 0), 0, 1)
    tone = np.interp(diffuse, TONE_IN, TONE_OUT).astype(np.float32)
    # Soft tonal steps and grain give flat gradients a painted surface.
    steps = np.round(tone * 15) / 15
    tone += .32 * (steps - tone) * np.clip(1 - np.abs(detail) * 4, 0, 1)
    stroke = brush_marks(image.size, base_luma, seed)
    tone += stroke * (.048 + .095 * np.sqrt(diffuse)) * (1 - .41 * peak)

    # Keep hue relationships while bringing highly saturated colors closer to pigment.
    pigment = .67 * rgb + .33 * base
    chroma = pigment - (pigment @ LUMA)[..., None]
    saturation = .75 - .14 * peak
    warmth = .28 + .72 * (1 - diffuse) ** 1.8
    styled = (tone[..., None] + saturation[..., None] * chroma
              + warmth[..., None] * np.array([.035, .007, -.017], dtype=np.float32))
    styled = rgb + MATTE_STRENGTH * (np.clip(styled, 0, 1) - rgb)
    source[..., :3] = np.where(
        source[..., 3:] > 0, np.rint(styled * 255), source[..., :3]
    ).astype(np.uint8)
    return Image.fromarray(source)


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def icon_names(archive, expected_count):
    names = []
    seen = set()
    for entry in archive.infolist():
        if entry.filename == "ICONS/":
            continue
        name = PurePosixPath(entry.filename).name
        key = name.casefold()
        if (entry.filename != f"ICONS/{name}" or not key.endswith(".tga") or key in seen
                or any(char in name for char in '\\:*?"<>|') or entry.file_size == 0):
            raise ValueError(f"Unexpected or duplicate icon entry: {entry.filename}")
        seen.add(key)
        names.append(entry.filename)
    if len(names) != expected_count:
        raise ValueError(f"Expected {expected_count:,} textures, got {len(names):,}")
    return names


def open_source(archive):
    global SOURCE_ZIP
    SOURCE_ZIP = ZipFile(archive)


def convert_entry(name):
    with SOURCE_ZIP.open(name) as stream, Image.open(stream, formats=["TGA"]) as image:
        if image.mode != "RGBA" or min(image.size) < 2:
            raise ValueError(f"Unexpected TGA mode or dimensions: {name}, {image.mode}, {image.size}")
        result = matte(image, crc32(name.casefold().encode("utf-8")))
        out = BytesIO()
        result.save(out, format="TGA", compression=image.info.get("compression"))
        return out.getvalue()


@contextmanager
def atomic_output(output):
    output.parent.mkdir(parents=True, exist_ok=True)
    with NamedTemporaryFile(dir=output.parent, suffix=".part", delete=False) as staged:
        stage = Path(staged.name)
    try:
        yield stage
        stage.replace(output)
    finally:
        stage.unlink(missing_ok=True)


def build_archive(source, output, release):
    with ZipFile(source) as archive:
        names = icon_names(archive, release["textureCount"])
    with ZipFile(output, "w") as target, ProcessPoolExecutor(
        max_workers=min(6, os.cpu_count() or 1), initializer=open_source, initargs=(source,)
    ) as pool:
        # Submit bounded batches so even a slow writer cannot accumulate a full archive in memory.
        for start in range(0, len(names), 480):
            batch = names[start:start + 480]
            for name, data in zip(batch, pool.map(convert_entry, batch, chunksize=12)):
                target.writestr(ZipInfo(name), data, compress_type=ZIP_STORED)
            if (start // 480) % 10 == 9 or start + len(batch) == len(names):
                print(f"Matte icons: {start + len(batch):,}/{len(names):,}", flush=True)


def archive_digest(output, manifest, provenance):
    try:
        previous = json.loads(manifest.read_text(encoding="utf-8"))
    except (FileNotFoundError, ValueError):
        return None
    if (output.is_file() and isinstance(previous, dict)
            and all(previous.get(key) == value for key, value in provenance.items())):
        output_digest = digest(output)
        if previous.get("outputSha256") == output_digest:
            return output_digest
    return None


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path, nargs="?", default=ICON_MAKER / "origin.zip",
                        help="pinned upstream Clean Icons ZIP (default: IconMaker/origin.zip)")
    parser.add_argument("--flavor", choices=("all", *CLIENTS), default="all", help="client archive to build")
    args = parser.parse_args()
    source = args.source.resolve()
    if not source.is_file():
        parser.error(f"Clean Icons ZIP missing: {source}. See tools/IconMaker/SKILL.md for setup.")
    release = json.loads(RELEASE_FILE.read_text(encoding="utf-8"))
    if digest(source).casefold() != release["sha256"].casefold():
        parser.error(f"Source SHA-256 does not match Clean Icons {release['version']}.")
    converter = Path(__file__).read_text(encoding="utf-8")
    provenance = {
        "sourceSha256": release["sha256"],
        "converterSha256": hashlib.sha256(converter.encode("utf-8")).hexdigest(),
    }
    previous_output = None
    previous_digest = None
    for flavor in CLIENTS if args.flavor == "all" else (args.flavor,):
        output = ICON_MAKER / "artifect" / "tool_soft" / flavor / f"CleanIcons-{release['version']}-Matte.zip"
        manifest = output.with_suffix(".zip.json")
        output_digest = archive_digest(output, manifest, provenance)
        if output_digest:
            print(f"Matte archive verified: {output}")
        else:
            with atomic_output(output) as stage:
                if previous_output:
                    copyfile(previous_output, stage)
                    output_digest = digest(stage)
                    if output_digest != previous_digest:
                        raise ValueError(f"Archive copy failed verification: {output}")
                else:
                    build_archive(source, stage, release)
                    output_digest = digest(stage)
            with atomic_output(manifest) as stage:
                stage.write_text(json.dumps({**provenance, "outputSha256": output_digest}, indent=2), encoding="utf-8")
            print(f"Matte archive ready: {output}")
        previous_output, previous_digest = output, output_digest


if __name__ == "__main__":
    main()
