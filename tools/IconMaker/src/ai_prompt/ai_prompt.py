"""Edit Clean Icons with the approved 6-by-6 OpenAI image workflow."""

import argparse
import base64
from collections import defaultdict
from concurrent.futures import ThreadPoolExecutor
from contextlib import contextmanager
from datetime import datetime, timedelta, timezone
from decimal import Decimal, InvalidOperation
from hashlib import file_digest, sha256
from io import BytesIO
from itertools import cycle, islice
import json
import os
from pathlib import Path, PureWindowsPath
import re
from tempfile import TemporaryDirectory
from time import sleep
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen
from uuid import uuid4
from zipfile import BadZipFile, ZIP_DEFLATED, ZipFile

from PIL import Image, ImageChops, ImageDraw


ICONMAKER = Path(__file__).resolve().parents[2]
REPO = ICONMAKER.parents[1]
ORIGIN = ICONMAKER / "origin.zip"
RELEASE = REPO / "skills" / "wow-tools" / "scripts" / "clean-icons-release.json"
WORK_ROOT = REPO / ".local-backups" / "IconMaker" / "ai_prompt"
DELIVERY_ROOT = ICONMAKER / "artifect" / "ai_prompt"
CLIENTS = {"forerver": "Forever", "titan": "Titan"}
HONG_KONG = timezone(timedelta(hours=8))
REQUEST_ID = re.compile(r"[0-9]{8}-[0-9]{6}-[0-9]{6}")
MODEL = "gpt-image-2"
QUALITY = "low"
CANVAS = (1024, 1024)
ICON_SIZE = 128
GRAY = (128, 128, 128)
SIDE = 6
GAP = 32
MARGIN = 48
STARTS = tuple(MARGIN + index * (ICON_SIZE + GAP) for index in range(SIDE))
SLOTS = tuple((x, y, x + ICON_SIZE, y + ICON_SIZE) for y in STARTS for x in STARTS)
FORECAST_MICRO_USD = 16_000


def timestamp():
    return datetime.now(HONG_KONG).strftime("%Y%m%d-%H%M%S-%f")


def read_json(path):
    return json.loads(path.read_text(encoding="utf-8"))


def digest(path):
    with path.open("rb") as stream:
        return file_digest(stream, "sha256").hexdigest()


@contextmanager
def staged_file(target):
    target.parent.mkdir(parents=True, exist_ok=True)
    staging = target.with_name(f".{target.name}.{uuid4().hex}.tmp")
    try:
        yield staging
        staging.replace(target)
    finally:
        staging.unlink(missing_ok=True)


def write_bytes(target, data):
    with staged_file(target) as staging:
        staging.write_bytes(data)


def write_json(target, data):
    write_bytes(target, (json.dumps(data, ensure_ascii=False, indent=2) + "\n").encode("utf-8"))


@contextmanager
def work_lock(work):
    with (work / ".lock").open("a+b") as lock:
        lock.seek(0)
        try:
            if os.name == "nt":
                import msvcrt

                msvcrt.locking(lock.fileno(), msvcrt.LK_NBLCK, 1)
            else:
                import fcntl

                fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError as error:
            raise RuntimeError(f"Request is already running: {work.name}") from error
        yield


def checked_source(expected_hash):
    actual = digest(ORIGIN)
    if actual.lower() != expected_hash.lower():
        raise ValueError(f"origin.zip SHA-256 mismatch: expected {expected_hash}, got {actual}")


def group_textures(original, expected_count):
    buckets = defaultdict(list)
    seen = set()
    for entry in original.infolist():
        if entry.is_dir():
            continue
        parts = entry.filename.split("/")
        name = parts[-1]
        if (len(parts) != 2 or parts[0] != "ICONS" or not name.lower().endswith(".tga")
                or PureWindowsPath(name).name != name or any(char in name for char in ':<>|?*"')):
            raise ValueError(f"Unexpected origin.zip entry: {entry.filename}")
        folded = entry.filename.casefold()
        if folded in seen:
            raise ValueError(f"Duplicate texture path: {entry.filename}")
        seen.add(folded)
        buckets[entry.file_size, entry.CRC].append(entry.filename)
    if len(seen) != expected_count or not seen:
        raise ValueError(f"Expected {expected_count} textures, found {len(seen)}")

    groups = []
    for names in buckets.values():
        if len(names) == 1:
            groups.append(names)
        else:
            by_content = defaultdict(list)
            for name in names:
                by_content[sha256(original.read(name)).digest()].append(name)
            groups.extend(by_content.values())
    return groups


def icon_from(original, name):
    with Image.open(BytesIO(original.read(name)), formats=["TGA"]) as image:
        if image.size != (ICON_SIZE, ICON_SIZE):
            raise ValueError(f"{name}: expected {ICON_SIZE}x{ICON_SIZE}, got {image.size}")
        return image.convert("RGBA")


def board_entries(plan):
    return ((f"{index:04d}", groups) for index, groups in enumerate(plan["boards"], start=1))


def load_plan(work, flavor):
    plan = read_json(work / "plan.json")
    if plan["request"] != work.name or plan["flavor"] != flavor:
        raise ValueError(f"Request metadata does not match its directory: {work}")
    if digest(work / "prompt.txt") != plan["promptSha256"]:
        raise ValueError("Stored prompt changed. Start a new request to use an edited prompt.")
    if (plan["model"], plan["quality"], tuple(plan["size"])) != (MODEL, QUALITY, CANVAS):
        raise ValueError("This version of the workflow does not match the saved request.")
    return plan


def snapshot_prompt(work, source):
    snapshot = work / "prompt.txt"
    if source is None:
        if not snapshot.is_file():
            raise ValueError("Pass --prompt-file to provide this request's prompt.")
        return snapshot

    prompt = source.read_text(encoding="utf-8-sig")
    if not prompt.strip():
        raise ValueError("The prompt file is empty.")
    data = prompt.encode("utf-8")
    if snapshot.is_file():
        if snapshot.read_bytes() != data:
            raise ValueError("This request already has a different prompt. Start a new request for the new prompt.")
    else:
        write_bytes(snapshot, data)
    return snapshot


def prepare(work, flavor, prompt_source=None):
    prompt = snapshot_prompt(work, prompt_source)

    plan_path = work / "plan.json"
    if plan_path.exists():
        plan = load_plan(work, flavor)
        checked_source(plan["sourceSha256"])
    else:
        release = read_json(RELEASE)
        checked_source(release["sha256"])
        with ZipFile(ORIGIN) as original:
            groups = group_textures(original, release["textureCount"])
        plan = {
            "request": work.name,
            "flavor": flavor,
            "sourceVersion": release["version"],
            "sourceSha256": release["sha256"],
            "textureCount": release["textureCount"],
            "uniqueCount": len(groups),
            "promptSha256": digest(prompt),
            "model": MODEL,
            "quality": QUALITY,
            "size": list(CANVAS),
            "boards": [groups[i:i + len(SLOTS)] for i in range(0, len(groups), len(SLOTS))],
        }
        write_json(plan_path, plan)

    with ZipFile(ORIGIN) as original:
        for number, groups in board_entries(plan):
            target = work / "inputs" / f"{number}.png"
            if target.exists():
                continue
            board = Image.new("RGB", CANVAS, GRAY)
            # Repeat this board's source icons in unused slots of the last board.
            for box, names in zip(SLOTS, cycle(groups)):
                board.paste(icon_from(original, names[0]).convert("RGB"), box[:2])
            with staged_file(target) as staging:
                board.save(staging, format="PNG")
            if int(number) % 100 == 0:
                print(f"Prepared {number}/{len(plan['boards'])} boards", flush=True)
    print(f"{plan['textureCount']:,} textures, {plan['uniqueCount']:,} unique, "
          f"{len(plan['boards']):,} boards prepared", flush=True)
    return plan


def request_body(png, prompt):
    boundary = uuid4().hex
    fields = {
        "model": MODEL,
        "quality": QUALITY,
        "size": f"{CANVAS[0]}x{CANVAS[1]}",
        "n": "1",
        "output_format": "png",
        "prompt": prompt,
    }
    parts = [
        f'--{boundary}\r\nContent-Disposition: form-data; name="{name}"\r\n\r\n{value}\r\n'.encode("utf-8")
        for name, value in fields.items()
    ]
    parts.extend((
        f'--{boundary}\r\nContent-Disposition: form-data; name="image[]"; '
        f'filename="{png.name}"\r\nContent-Type: image/png\r\n\r\n'.encode("ascii"),
        png.read_bytes(),
        f"\r\n--{boundary}--\r\n".encode("ascii"),
    ))
    return boundary, b"".join(parts)


def image_request(png, prompt, key, attempt_path):
    boundary, body = request_body(png, prompt)
    request = Request(
        "https://api.openai.com/v1/images/edits",
        data=body,
        method="POST",
        headers={
            "Authorization": f"Bearer {key}",
            "Content-Type": f"multipart/form-data; boundary={boundary}",
        },
    )
    for retry in range(3):
        try:
            with urlopen(request, timeout=240) as response:
                return response.headers.get("x-request-id"), json.load(response)
        except HTTPError as error:
            with error:
                try:
                    code = json.load(error).get("error", {}).get("code")
                except (ValueError, AttributeError):
                    code = None
            if error.code == 429 and code == "rate_limit_exceeded" and retry < 2:
                retry_after = error.headers.get("Retry-After", "")
                pause = min(30, max(1, int(retry_after))) if retry_after.isdecimal() else 2 ** (retry + 1)
                sleep(pause)
                continue
            if 400 <= error.code < 500 and error.code != 408:
                attempt_path.unlink()
            safe_code = code if isinstance(code, str) and re.fullmatch(r"[a-z0-9_]{1,64}", code) else "unknown"
            raise RuntimeError(f"{png.stem}: OpenAI HTTP {error.code} ({safe_code})") from None
        except (URLError, TimeoutError, ValueError):
            raise RuntimeError(f"{png.stem}: API result uncertain. The cost estimate reserves this attempt.") from None


def usage_cost(usage):
    # USD per million tokens equals microdollars per token.
    if usage:
        try:
            details = usage["input_tokens_details"]
            return 5 * details["text_tokens"] + 8 * details["image_tokens"] + 30 * usage["output_tokens"]
        except (KeyError, TypeError):
            pass
    return FORECAST_MICRO_USD


def generate_board(work, number, prompt, key):
    png = work / "inputs" / f"{number}.png"
    attempt = work / "attempts" / f"{number}-{uuid4().hex}.json"
    write_json(attempt, {"estimatedMicroUsd": FORECAST_MICRO_USD})
    request_id, payload = image_request(png, prompt, key, attempt)
    usage = payload.get("usage")
    cost = usage_cost(usage)
    result = {"requestId": request_id, "usage": usage, "data": payload.get("data")}
    write_json(attempt, {"requestId": request_id, "usage": usage, "estimatedMicroUsd": cost})
    write_json(work / "responses" / f"{number}.json", result)
    return cost


def generate(work, plan, workers, budget):
    pending = [
        number for number, _ in board_entries(plan)
        if not (work / "responses" / f"{number}.json").is_file()
        and not (work / "generated" / f"{number}.png").is_file()
    ]
    attempts = work / "attempts"
    spent = sum(read_json(path)["estimatedMicroUsd"] for path in attempts.glob("*.json"))
    if not pending:
        print(f"Every board has a response. Estimated cost USD {spent / 1_000_000:.4f}", flush=True)
        return
    key = os.environ.get("OPENAI_API_KEY")
    if not key:
        raise ValueError("Set OPENAI_API_KEY in this process before generating.")
    prompt = (work / "prompt.txt").read_text(encoding="utf-8")
    for number in pending:
        if not (work / "inputs" / f"{number}.png").is_file():
            raise ValueError(f"Missing input board {number}. Run prepare first.")

    with ThreadPoolExecutor(max_workers=workers) as pool:
        remaining = iter(pending)
        completed = 0
        while completed < len(pending):
            capacity = min(workers, (budget - spent) // FORECAST_MICRO_USD)
            if capacity < 1:
                raise RuntimeError(f"Estimated budget reached at USD {spent / 1_000_000:.4f}. "
                                   "Resume with a higher total budget.")
            batch = list(islice(remaining, capacity))
            tasks = [pool.submit(generate_board, work, number, prompt, key) for number in batch]
            spent += sum(task.result() for task in tasks)
            completed += len(batch)
            print(f"Generated {completed}/{len(pending)} pending boards. "
                  f"Estimated total USD {spent / 1_000_000:.4f}", flush=True)


def validate_board(image_bytes, real_slots):
    with Image.open(BytesIO(image_bytes), formats=["PNG"]) as raw:
        if raw.size != CANVAS:
            raise ValueError(f"Expected {CANVAS} PNG, got {raw.size}")
        image = raw.convert("RGB")
    red, green, blue = ImageChops.difference(image, Image.new("RGB", CANVAS, GRAY)).split()
    deviation = ImageChops.lighter(ImageChops.lighter(red, green), blue)
    gutter = Image.new("L", CANVAS, 255)
    drawing = ImageDraw.Draw(gutter)
    for left, top, right, bottom in SLOTS:
        drawing.rectangle((left, top, right - 1, bottom - 1), fill=0)
    histogram = deviation.histogram(mask=gutter)
    gray_fraction = sum(histogram[:25]) / sum(histogram)
    if gray_fraction < 0.90:
        raise ValueError(f"Only {gray_fraction:.1%} of the gutter matches the gray background")
    for index, box in enumerate(SLOTS[:real_slots], start=1):
        histogram = deviation.crop(box).histogram()
        if sum(histogram[:25]) >= 0.96 * ICON_SIZE ** 2:
            raise ValueError(f"Slot {index} is nearly blank")
    return gray_fraction


def collect(work, plan):
    failures = []
    collected = 0
    for number, groups in board_entries(plan):
        response = work / "responses" / f"{number}.json"
        output = work / "generated" / f"{number}.png"
        if output.is_file():
            response.unlink(missing_ok=True)
            collected += 1
            continue
        if not response.is_file():
            failures.append(f"{number}: missing response")
            continue

        try:
            record = read_json(response)
            image_bytes = base64.b64decode(record["data"][0]["b64_json"], validate=True)
            fraction = validate_board(image_bytes, len(groups))
        except (OSError, ValueError, KeyError, IndexError, TypeError) as error:
            rejected = work / "rejected" / f"{number}-{timestamp()}.json"
            rejected.parent.mkdir(parents=True, exist_ok=True)
            response.rename(rejected)
            failures.append(f"{number}: {error}")
            continue
        write_json(work / "receipts" / f"{number}.json", {
            "requestId": record["requestId"],
            "usage": record["usage"],
            "sha256": sha256(image_bytes).hexdigest(),
            "gutterGrayFraction": fraction,
        })
        write_bytes(output, image_bytes)
        response.unlink()
        collected += 1

    print(f"Collected {collected}/{len(plan['boards'])} boards", flush=True)
    if failures:
        details = "\n".join(failures[:12])
        raise RuntimeError(f"{len(failures)} board(s) need generation. Resume the same request.\n{details}")


def crop(work, plan):
    checked_source(plan["sourceSha256"])
    with ZipFile(ORIGIN) as original:
        for number, groups in board_entries(plan):
            target = work / "crops" / f"{number}.zip"
            if target.exists():
                continue
            generated = work / "generated" / f"{number}.png"
            receipt = read_json(work / "receipts" / f"{number}.json")
            if digest(generated) != receipt["sha256"]:
                raise ValueError(f"Generated board {number} no longer matches its receipt.")
            with Image.open(generated, formats=["PNG"]) as board, staged_file(target) as staging:
                with ZipFile(staging, "w", compression=ZIP_DEFLATED, compresslevel=3) as archive:
                    for box, names in zip(SLOTS, groups):
                        icon = board.crop(box).convert("RGB")
                        icon.putalpha(icon_from(original, names[0]).getchannel("A"))
                        buffer = BytesIO()
                        icon.save(buffer, format="TGA")
                        encoded = buffer.getvalue()
                        for name in names:
                            archive.writestr(name, encoded)
            if int(number) % 100 == 0:
                print(f"Cropped {number}/{len(plan['boards'])} boards", flush=True)
    print(f"{plan['textureCount']:,} game textures cropped", flush=True)


def verify_archive(archive, expected):
    with ZipFile(archive) as result:
        names = result.namelist()
        if len(names) != len(expected) or set(names) != expected:
            raise ValueError(f"ZIP texture paths do not match the source: {archive}")
        invalid = result.testzip()
        if invalid is not None:
            raise ValueError(f"Invalid CRC in {archive}: {invalid}")


def publish(work, plan):
    flavor = plan["flavor"]
    destination = DELIVERY_ROOT / flavor / work.name
    zip_name = f"CleanIcons-{CLIENTS[flavor]}-{plan['sourceVersion']}-AI-Prompt.zip"
    expected = {name for groups in plan["boards"] for names in groups for name in names}
    if len(expected) != plan["textureCount"]:
        raise ValueError("Delivery texture count does not match the saved plan.")

    if destination.exists():
        if ({file.name for file in destination.iterdir()} != {zip_name, "prompt.txt"}
                or digest(destination / "prompt.txt") != plan["promptSha256"]):
            raise ValueError(f"Existing delivery does not match this request: {destination}")
        verify_archive(destination / zip_name, expected)
    else:
        destination.parent.mkdir(parents=True, exist_ok=True)
        with TemporaryDirectory(prefix=".publishing-", dir=destination.parent) as stage:
            staging = Path(stage)
            with ZipFile(staging / zip_name, "w", compression=ZIP_DEFLATED, compresslevel=3) as result:
                for number, groups in board_entries(plan):
                    archive_path = work / "crops" / f"{number}.zip"
                    with ZipFile(archive_path) as board:
                        for names in groups:
                            for name in names:
                                result.writestr(name, board.read(name))
            verify_archive(staging / zip_name, expected)
            (staging / "prompt.txt").write_bytes((work / "prompt.txt").read_bytes())
            staging.rename(destination)

    write_json(work / "delivery.json", {
        "directory": str(destination),
        "zip": zip_name,
        "zipSha256": digest(destination / zip_name),
        "promptSha256": plan["promptSha256"],
        "textureCount": plan["textureCount"],
    })
    print(destination, flush=True)


def usd_budget(value):
    try:
        amount = Decimal(value)
        if amount.is_finite() and 0 < amount <= 1_000_000:
            return int(amount * 1_000_000)
    except InvalidOperation:
        pass
    raise argparse.ArgumentTypeError("budget must be a positive USD amount up to 1,000,000")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("prepare", "generate", "collect", "crop", "publish", "run"))
    parser.add_argument("--flavor", choices=CLIENTS, required=True)
    parser.add_argument("--request", help="resume a request by its printed timestamp")
    parser.add_argument("--prompt-file", type=Path, help="UTF-8 prompt for a new request")
    parser.add_argument("--workers", type=int, choices=range(1, 9), default=4)
    parser.add_argument("--budget-usd", type=usd_budget, default=17_000_000,
                        help="estimated total generation budget for the request (default: 17 USD)")
    options = parser.parse_args()
    prepares = options.action in ("prepare", "run")
    if options.request is None and not prepares:
        parser.error(f"{options.action} requires --request from prepare")
    if options.prompt_file is not None and not prepares:
        parser.error("--prompt-file applies to prepare and run")
    if options.request is None and options.prompt_file is None:
        parser.error("a new request requires --prompt-file")
    if options.request is not None and not REQUEST_ID.fullmatch(options.request):
        parser.error("--request must be a timestamp printed by prepare or run")

    work = WORK_ROOT / options.flavor / (options.request or timestamp())
    try:
        if options.request is None:
            work.mkdir(parents=True)
        elif not work.is_dir():
            raise ValueError(f"Unknown request: {work}")
        print(f"Request: {work.name}", flush=True)
        with work_lock(work):
            if prepares:
                plan = prepare(work, options.flavor, options.prompt_file)
            else:
                plan = load_plan(work, options.flavor)
            if options.action in ("generate", "run"):
                generate(work, plan, options.workers, options.budget_usd)
            if options.action in ("collect", "run"):
                collect(work, plan)
            if options.action in ("crop", "run"):
                crop(work, plan)
            if options.action in ("publish", "run"):
                publish(work, plan)
    except (BadZipFile, OSError, ValueError, RuntimeError) as error:
        parser.exit(1, f"{parser.prog}: {error}\n")


if __name__ == "__main__":
    main()
