"""Apply Pixel Beads-style nearest-neighbor sampling to images and Clean Icons packs.

Requires Pillow and NumPy. ZIP input contains ICONS/*.tga and produces a new ZIP.
"""

import argparse
from functools import lru_cache
from io import BytesIO
import os
from pathlib import Path, PureWindowsPath
from tempfile import TemporaryDirectory
from zipfile import BadZipFile, ZIP_DEFLATED, ZipFile, ZipInfo

import numpy as np
from PIL import Image


@lru_cache(maxsize=128)
def sample_indices(source_size, grid_size):
    # Canvas samples pixel centers and selects the lower source pixel on a tie.
    centers = 2 * np.arange(grid_size, dtype=np.int64) + 1
    return (centers * source_size - 1) // (2 * grid_size)


def convert_image(image, options):
    width, height = image.size
    step = options.pixel_size
    grid_width = (width + step - 1) // step
    grid_height = (height + step - 1) // step
    if grid_width > 2048 or grid_height > 2048 or grid_width * grid_height > 262144:
        raise ValueError(f"Pixel grid exceeds the web tool's limits: {grid_width}x{grid_height}")

    rgba = np.asarray(image.convert("RGBA"))
    x = sample_indices(width, grid_width)
    y = sample_indices(height, grid_height)
    cells = rgba[y[:, None], x[None, :]].copy()
    alpha = cells[:, :, 3]
    rgb = cells[:, :, :3]

    if np.any((alpha != 0) & (alpha != 255)):
        # Match the conversion through the browser's premultiplied canvas.
        levels = np.maximum(alpha.astype(np.uint16), 1)[:, :, None]
        premultiplied = (rgb.astype(np.uint16) * levels + 127) // 255
        to_unit = np.float32(1 / 255)
        color = premultiplied.astype(np.float32) * to_unit
        opacity = levels.astype(np.float32) * to_unit
        rgb[:] = np.rint(color * (np.float32(1) / opacity) * 255)

    if options.brightness or options.contrast or options.saturation:
        channels = rgb.astype(np.float64) * (1 + options.brightness / 100)
        contrast = 1 + options.contrast / 100
        channels = channels * contrast + 128 * (1 - contrast)
        saturation = 1 + options.saturation / 100
        gray = channels[:, :, 0] * 0.3086 + channels[:, :, 1] * 0.6094 + channels[:, :, 2] * 0.082
        channels = channels * saturation + gray[:, :, None] * (1 - saturation)
        rgb[:] = np.clip(np.floor(channels + 0.5), 0, 255)

    rgb[alpha == 0] = 0
    alpha[alpha != 0] = 255
    if not options.native_png:
        # Expand the same logical grid back to the input texture dimensions.
        full_x = sample_indices(grid_width, width)
        full_y = sample_indices(grid_height, height)
        cells = cells[full_y[:, None], full_x[None, :]]
    return Image.fromarray(cells)


def convert_pack(source, staged_output, options):
    with ZipFile(source) as original, ZipFile(staged_output, "w") as result:
        entries = []
        seen = set()
        for entry in original.infolist():
            parts = entry.filename.split("/")
            if len(parts) != 2 or parts[0].casefold() != "icons" or not parts[1].lower().endswith(".tga"):
                continue
            name = parts[1]
            if PureWindowsPath(name).name != name or any(char in name for char in ':<>|?*"'):
                raise ValueError(f"Invalid texture name: {entry.filename!r}")
            if name.casefold() in seen:
                raise ValueError(f"Duplicate texture name: {entry.filename}")
            seen.add(name.casefold())
            entries.append((entry, name))
        if not entries:
            raise ValueError("No ICONS/*.tga textures found in the input ZIP")

        image_format = "PNG" if options.native_png else "TGA"
        for index, (entry, name) in enumerate(entries, start=1):
            try:
                with Image.open(BytesIO(original.read(entry)), formats=["TGA"]) as image:
                    converted = convert_image(image, options)
                encoded = BytesIO()
                converted.save(encoded, format=image_format)
            except (OSError, ValueError) as error:
                raise ValueError(f"{entry.filename}: {error}") from error
            if options.native_png:
                name = str(Path(name).with_suffix(".png"))
            info = ZipInfo(f"ICONS/{name}", date_time=entry.date_time)
            result.writestr(info, encoded.getvalue(), compress_type=ZIP_DEFLATED, compresslevel=3)
            if index % 1000 == 0 or index == len(entries):
                print(f"{index:,}/{len(entries):,} textures", flush=True)


def bounded_int(minimum, maximum):
    def parse(value):
        number = int(value)
        if not minimum <= number <= maximum:
            raise argparse.ArgumentTypeError(f"expected {minimum} through {maximum}")
        return number
    return parse


def main():
    parser = argparse.ArgumentParser(
        description="Pixelate an image or every ICONS/*.tga in a Clean Icons ZIP.",
        epilog="Requires Pillow and NumPy. Example: %(prog)s source.zip pixel-3px.zip --pixel-size 3",
    )
    parser.add_argument("source", type=Path, help="input image or Clean Icons ZIP")
    parser.add_argument("output", type=Path, help="new output .tga, .png or .zip")
    parser.add_argument("--pixel-size", type=bounded_int(1, 100), required=True, metavar="PX",
                        help="source pixels per cell (1 to 100)")
    for adjustment in ("brightness", "contrast", "saturation"):
        parser.add_argument(f"--{adjustment}", type=bounded_int(-100, 200), default=0,
                            help=f"{adjustment} adjustment (-100 to 200, default: 0)")
    parser.add_argument("--native-png", action="store_true", help="use the 1x pixel grid as PNG instead of full-size TGA")
    options = parser.parse_args()
    source, output = options.source, options.output
    archive = source.suffix.lower() == ".zip"
    extension = ".zip" if archive else (".png" if options.native_png else ".tga")
    if output.suffix.lower() != extension:
        parser.error(f"output must end in {extension}")
    if output.exists():
        parser.error(f"output already exists: {output}")

    try:
        output.parent.mkdir(parents=True, exist_ok=True)
        with TemporaryDirectory(prefix=".pixelize-icons-", dir=output.parent) as directory:
            staged = Path(directory) / output.name
            if archive:
                convert_pack(source, staged, options)
            else:
                with Image.open(source) as image:
                    converted = convert_image(image, options)
                converted.save(staged, format="PNG" if options.native_png else "TGA")
            # Publish the completed file without replacing an existing result.
            os.link(staged, output)
    except (BadZipFile, OSError, ValueError) as error:
        parser.exit(1, f"{parser.prog}: {error}\n")
    print(output, flush=True)


if __name__ == "__main__":
    main()
