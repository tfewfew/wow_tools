"""Prepare transparent cursor boards and rebuild the source BLP atlases."""

import argparse
from collections import defaultdict
from io import BytesIO
from pathlib import Path
import struct
from tempfile import TemporaryDirectory
from zipfile import ZIP_DEFLATED, ZipFile

import numpy as np
from PIL import Image

from ai_prompt import (CANVAS, ICON_SIZE, SLOTS, digest, read_json, staged_file, work_lock,
                       write_bytes, write_json)


BLP_HEADER_SIZE = 1172
NEAREST = Image.Resampling.NEAREST


def blp_header(data):
    magic, kind, encoding, _, _, _, width, height = struct.unpack_from("<4sI4B2I", data)
    offsets = struct.unpack_from("<16I", data, 20)
    lengths = struct.unpack_from("<16I", data, 84)
    mipmaps = [(offset, length) for offset, length in zip(offsets, lengths) if offset]
    if magic != b"BLP2" or kind != 1 or encoding not in (1, 2, 3) or not mipmaps:
        raise ValueError("Unsupported BLP2 header")
    if any(offset < BLP_HEADER_SIZE or length <= 0 or offset + length > len(data)
           for offset, length in mipmaps):
        raise ValueError("Invalid BLP2 mipmap range")
    return (width, height), encoding, mipmaps


def decode_blp(data, level=0):
    (width, height), encoding, mipmaps = blp_header(data)
    offset, length = mipmaps[level]
    size = (max(1, width >> level), max(1, height >> level))
    if encoding == 3:
        if length != size[0] * size[1] * 4:
            raise ValueError("Invalid BLP2 BGRA data length")
        return Image.frombytes("RGBA", size, data[offset:offset + length], "raw", "BGRA")

    if encoding == 1:
        # Each mip has palette indices followed by a separate, possibly packed alpha plane.
        count = size[0] * size[1]
        depth = data[9]
        if depth not in (0, 1, 4, 8) or length < count + (count * depth + 7) // 8:
            raise ValueError("Invalid BLP2 paletted mipmap")
        palette = np.frombuffer(data, dtype=np.uint8, count=1024, offset=148).reshape(256, 4)
        indices = np.frombuffer(data, dtype=np.uint8, count=count, offset=offset)
        pixels = palette[indices][:, [2, 1, 0, 3]].copy()
        alpha = np.frombuffer(data, dtype=np.uint8, count=(count * depth + 7) // 8,
                              offset=offset + count)
        if depth == 0:
            pixels[:, 3] = 255
        elif depth == 1:
            pixels[:, 3] = np.unpackbits(alpha, bitorder="little")[:count] * 255
        elif depth == 4:
            pixels[0::2, 3] = (alpha & 15) * 17
            pixels[1::2, 3] = (alpha[:count // 2] >> 4) * 17
        else:
            pixels[:, 3] = alpha
        return Image.fromarray(pixels.reshape(size[1], size[0], 4))

    if level:
        # Pillow decodes the first mip level. Point its header at the requested level.
        header = bytearray(data[:BLP_HEADER_SIZE])
        struct.pack_into("<III", header, 12, *size, BLP_HEADER_SIZE)
        struct.pack_into("<I", header, 84, length)
        data = header + data[offset:offset + length]
    with Image.open(BytesIO(data), formats=["BLP"]) as image:
        return image.convert("RGBA")


def source_alpha(image, source):
    pixels = np.array(image)
    pixels[:, :, 3] = np.asarray(source.getchannel("A"))
    pixels[pixels[:, :, 3] == 0] = 0
    return Image.fromarray(pixels)


def encode_blp(image, original):
    _, _, mipmaps = blp_header(original)
    levels = [source_alpha(image, decode_blp(original))]
    for level in range(1, len(mipmaps)):
        source = decode_blp(original, level)
        smaller = image.resize(source.size, Image.Resampling.BOX)
        levels.append(source_alpha(smaller, source))

    header = bytearray(BLP_HEADER_SIZE)
    struct.pack_into("<4sI4B2I", header, 0, b"BLP2", 1, 3, 8, 8,
                     len(levels) > 1, *image.size)
    chunks = [header]
    offset = BLP_HEADER_SIZE
    for index, level in enumerate(levels):
        data = level.tobytes("raw", "BGRA")
        struct.pack_into("<I", header, 20 + 4 * index, offset)
        struct.pack_into("<I", header, 84 + 4 * index, len(data))
        chunks.append(data)
        offset += len(data)
    return b"".join(chunks)


def archive_paths(archive):
    paths = [item.filename for item in archive.infolist() if not item.is_dir()]
    if not paths or len(paths) != len({path.casefold() for path in paths}):
        raise ValueError("Invalid cursor ZIP contents")
    if any(not path.startswith("Interface/Cursor/") or not path.lower().endswith(".blp")
           or ".." in path.split("/") or "\\" in path for path in paths):
        raise ValueError("Unexpected texture outside Interface/Cursor")
    return paths


def prepare(work, source, schedules, prompt):
    groups = [group for schedule in schedules for board in read_json(schedule)["boards"]
              for group in board if group]
    boards = [groups[index:index + len(SLOTS)] for index in range(0, len(groups), len(SLOTS))]
    with ZipFile(source) as archive:
        paths = set(archive_paths(archive))
        rectangles = set()
        for group in groups:
            for asset in group:
                name = asset["path"]
                box = tuple(asset["box"])
                fit = tuple(asset["fit"])
                if (name not in paths or (name, box) in rectangles
                        or not (0 <= fit[0] < fit[2] <= ICON_SIZE and 0 <= fit[1] < fit[3] <= ICON_SIZE)):
                    raise ValueError(f"Invalid cursor plan entry: {asset}")
                rectangles.add((name, box))
        for index, board in enumerate(boards, 1):
            image = Image.new("RGBA", CANVAS)
            # A nearly empty sprite sheet can cause the model to center its subject.
            # Fill spare cells with references from the prior board. Collect only the planned cells.
            references = board
            if len(board) < 6 and index > 1:
                references = board + boards[index - 2][len(board):]
            for box, group in zip(SLOTS, references):
                asset = group[0]
                original = decode_blp(archive.read(asset["path"]))
                sprite = original.crop(tuple(asset["box"]))
                left, top, right, bottom = asset["fit"]
                sprite = source_alpha(sprite, sprite).resize((right - left, bottom - top), NEAREST)
                image.paste(sprite, (box[0] + left, box[1] + top))
            target = work / "inputs" / f"{index:04d}.png"
            with staged_file(target) as staged:
                image.save(staged, "PNG")
    (work / "prompt.txt").write_bytes(prompt.read_bytes())
    write_json(work / "plan.json", {"source": str(source), "sourceSha256": digest(source),
                                   "promptSha256": digest(work / "prompt.txt"), "boards": boards})
    print(f"Prepared {len(boards)} transparent boards with {len(groups)} distinct sprites")


def register(candidate, reference):
    reference_mask = np.asarray(reference.getchannel("A")) >= 128
    best_score = -1
    best_image = candidate
    best_overlap = 0.0
    for size in (120, 128, 136):
        resized = candidate.resize((size, size), NEAREST)
        offset = (ICON_SIZE - size) // 2
        for y in (-8, -4, 0, 4, 8):
            for x in (-8, -4, 0, 4, 8):
                canvas = Image.new("RGBA", (ICON_SIZE, ICON_SIZE))
                canvas.paste(resized, (offset + x, offset + y))
                mask = np.asarray(canvas.getchannel("A")) >= 220
                union = np.count_nonzero(mask | reference_mask)
                overlap = np.count_nonzero(mask & reference_mask) / max(union, 1)
                score = overlap - .001 * (abs(x) + abs(y) + abs(size - ICON_SIZE))
                if score > best_score:
                    best_score, best_overlap, best_image = score, overlap, canvas
    return best_image, best_overlap


def collect(work, plan, index, image_path):
    slots = plan["boards"][index - 1]
    name = f"{index:04d}.png"
    with Image.open(image_path, formats=["PNG"]) as response:
        if response.mode != "RGBA" or response.width != response.height:
            raise ValueError("Model response must be a square PNG with an alpha channel")
        image = response.resize(CANVAS, NEAREST)

    with Image.open(work / "inputs" / name) as reference:
        placed = Image.new("RGBA", CANVAS)
        overlaps = []
        for box in SLOTS[:len(slots)]:
            sprite, overlap = register(image.crop(box), reference.crop(box))
            placed.paste(sprite, box[:2])
            overlaps.append(overlap)
    count = sum(overlap >= .45 for overlap in overlaps)
    if count < len(overlaps) * .80:
        raise ValueError(f"Only {count}/{len(overlaps)} sprites match input positions on board {index}")
    write_bytes(work / "responses" / name, image_path.read_bytes())
    with staged_file(work / "generated" / name) as staged:
        placed.save(staged, "PNG")
    write_json(work / "receipts" / f"{index:04d}.json", {"source": f"responses/{name}",
                                                       "overlaps": overlaps})
    print(f"Collected board {index}: {count}/{len(overlaps)} strong mask matches")


def apply_colors(original, generated):
    target = np.array(original)
    model = np.asarray(generated.resize(original.size, NEAREST))
    alpha = target[:, :, 3]
    paint = (model[:, :, 3] >= 245) & (alpha > 0)
    target[paint, :3] = model[paint, :3]
    known_y, known_x = np.nonzero(paint & (alpha >= 128))
    if known_y.size:
        radius = max(2, round(max(original.size) / 16))
        for y, x in zip(*np.nonzero((alpha > 0) & ~paint)):
            distances = (known_y - y) ** 2 + (known_x - x) ** 2
            nearest = np.argmin(distances)
            if distances[nearest] <= radius ** 2:
                target[y, x, :3] = model[known_y[nearest], known_x[nearest], :3]
    target[alpha == 0] = 0
    return Image.fromarray(target), int(np.count_nonzero(paint))


def verify_blp(original, output):
    size, _, levels = blp_header(original)
    result_size, _, result_levels = blp_header(output)
    if (size, len(levels)) != (result_size, len(result_levels)):
        raise ValueError("Output changed source dimensions or mipmap count")
    for level in range(len(levels)):
        a = np.asarray(decode_blp(original, level).getchannel("A"))
        b = np.asarray(decode_blp(output, level))
        if not np.array_equal(a, b[:, :, 3]) or b[a == 0].any():
            raise ValueError(f"Output changed source transparency at mip level {level}")


def publish(work, plan, destination):
    source = Path(plan["source"])
    if digest(source) != plan["sourceSha256"] or digest(work / "prompt.txt") != plan["promptSha256"]:
        raise ValueError("Source ZIP or prompt changed after preparing this request")
    by_file = defaultdict(list)
    for index, groups in enumerate(plan["boards"], 1):
        with Image.open(work / "generated" / f"{index:04d}.png", formats=["PNG"]) as sheet:
            for box, targets in zip(SLOTS, groups):
                tile = sheet.crop(box)
                for target in targets:
                    by_file[target["path"]].append((tuple(target["box"]), tile.crop(tuple(target["fit"]))))

    destination.parent.mkdir(parents=True, exist_ok=True)
    name = source.name.removesuffix("-Original.zip") + "-AI-4px-Transparent.zip"
    painted_sprites = 0
    empty_crops = []
    with TemporaryDirectory(prefix=".publishing-", dir=destination.parent) as directory:
        stage = Path(directory)
        target = stage / name
        with ZipFile(source) as archive, ZipFile(target, "w", ZIP_DEFLATED) as result:
            paths = archive_paths(archive)
            for path in paths:
                original = archive.read(path)
                if path not in by_file:
                    result.writestr(path, original)
                    continue
                image = decode_blp(original)
                for box, tile in by_file[path]:
                    updated, count = apply_colors(image.crop(box), tile)
                    if count:
                        painted_sprites += 1
                    elif updated.getchannel("A").getbbox():
                        empty_crops.append({"path": path, "box": box})
                    image.paste(updated, box[:2])
                output = encode_blp(image, original)
                verify_blp(original, output)
                result.writestr(path, output)
        if empty_crops:
            write_json(work / "empty-crops.json", empty_crops)
            raise ValueError(f"{len(empty_crops)} visible sprites had no usable generation")
        with ZipFile(target) as archive:
            if archive_paths(archive) != paths or archive.testzip() is not None:
                raise ValueError("Generated ZIP failed texture path or CRC validation")
        (stage / "prompt.txt").write_bytes((work / "prompt.txt").read_bytes())
        stage.rename(destination)

    write_json(work / "delivery.json", {"zip": str(destination / name),
                                        "zipSha256": digest(destination / name),
                                        "sourceFiles": len(paths), "convertedFiles": len(by_file),
                                        "paintedSprites": painted_sprites})
    print(destination / name)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("prepare", "collect", "publish"))
    parser.add_argument("--work", type=Path, required=True)
    parser.add_argument("--source", type=Path)
    parser.add_argument("--schedule", type=Path, action="append")
    parser.add_argument("--prompt", type=Path)
    parser.add_argument("--board", type=int)
    parser.add_argument("--image", type=Path)
    parser.add_argument("--destination", type=Path)
    args = parser.parse_args()
    work = args.work.resolve()
    if args.action == "prepare":
        if not (args.source and args.schedule and args.prompt):
            parser.error("prepare requires --source, --schedule and --prompt")
        work.mkdir(parents=True, exist_ok=False)
        with work_lock(work):
            prepare(work, args.source.resolve(), args.schedule, args.prompt)
        return

    with work_lock(work):
        plan = read_json(work / "plan.json")
        if args.action == "collect":
            if not (args.board and args.image and 1 <= args.board <= len(plan["boards"])):
                parser.error("collect requires a valid --board number and --image")
            collect(work, plan, args.board, args.image.resolve())
        else:
            if not args.destination:
                parser.error("publish requires --destination")
            publish(work, plan, args.destination.resolve())


if __name__ == "__main__":
    main()
