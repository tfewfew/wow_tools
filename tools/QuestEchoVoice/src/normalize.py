"""Scan and normalize QuestEcho Ogg Vorbis voice files in place."""

import argparse
from concurrent.futures import FIRST_COMPLETED, ThreadPoolExecutor, wait
from contextlib import closing, contextmanager
from dataclasses import asdict, dataclass
from difflib import SequenceMatcher
import hashlib
import json
import math
import msvcrt
import os
from pathlib import Path
import re
import shutil
import sqlite3
import subprocess
import sys
from tempfile import NamedTemporaryFile
from threading import Lock, Semaphore
from time import monotonic
import unicodedata


SRC = Path(__file__).resolve().parent
REPO = SRC.parents[2]
ARTIFECT = SRC.parent / "artifect"
RUNTIME = REPO / ".local-backups" / "questecho-audio-runtime"
MODEL = RUNTIME / "sherpa-onnx-sense-voice-zh-en-ja-ko-yue-int8-2024-07-17"
PARAMETERS = json.loads((SRC / "parameters.json").read_text(encoding="utf-8"))
DEFAULT_CLIENT = PARAMETERS["default_client"]
CLIENT_LOUDNESS = PARAMETERS["client_loudness_lufs"]
PROFILE = PARAMETERS["cache_profile"]
MAX_PEAK = PARAMETERS["max_true_peak_dbtp"]
PEAK_MARGIN = PARAMETERS["peak_margin_db"]
LOUDNESS_TOLERANCE = PARAMETERS["loudness_tolerance_lu"]
MAX_LIMITER_REDUCTION = PARAMETERS["max_limiter_reduction_db"]
LIMITER_ATTACK = PARAMETERS["limiter_attack_ms"]
LIMITER_RELEASE = PARAMETERS["limiter_release_ms"]
VOICE_EQ = PARAMETERS["voice_eq"]
VORBIS_QUALITY = PARAMETERS["vorbis_quality"]
DURATION_TOLERANCE_MS = PARAMETERS["duration_tolerance_ms"]
WAVEFORM_THRESHOLD = PARAMETERS["waveform_threshold_si_sdr_db"]
TEXT_THRESHOLD = PARAMETERS["text_similarity_threshold"]
BUFFER_SIZE = 1024 * 1024
REPORT_NAME = "questecho-audio-report.json"
NUMBER = r"[-+]?(?:\d+(?:\.\d+)?|inf|nan)"
AUDIO_STREAM = re.compile(r"^\s*Stream #\d+:\d+.*?: Audio: (\w+), (\d+) Hz, ([^,\r\n]+)", re.M)


@dataclass(frozen=True)
class Audio:
    lufs: float | None
    peak: float | None
    duration_us: int
    sample_rate: int
    layout: str


@dataclass
class Scan:
    path: Path
    md5: str | None = None
    audio: Audio | None = None
    after_eq: Audio | None = None
    fingerprint: tuple[int, int, int, int] | None = None
    error: str | None = None


@contextmanager
def temp_file(directory, suffix):
    with NamedTemporaryFile(prefix=".questecho-", suffix=suffix, dir=directory, delete=False) as handle:
        path = Path(handle.name)
    try:
        yield path
    finally:
        path.unlink(missing_ok=True)


@contextmanager
def batch_lock(directory):
    with (directory / "batch.lock").open("a+b") as lock:
        try:
            msvcrt.locking(lock.fileno(), msvcrt.LK_NBLCK, 1)
        except OSError as error:
            raise ValueError(f"Another audio batch is running in {directory}") from error
        yield


def archive_legacy_cache(cache_dir):
    legacy = RUNTIME / cache_dir.name
    database = legacy / "md5.sqlite3"
    if not database.is_file():
        return
    with batch_lock(legacy):
        if not database.is_file():
            return
        target = cache_dir / database.name
        if target.exists():
            raise ValueError(f"Both legacy and archived MD5 databases exist: {database}, {target}")
        objects = legacy / "objects"
        archived_objects = cache_dir / "objects"
        if objects.exists():
            # Move the existing cache as a unit and keep the legacy lock outside the moved directory.
            if (objects.resolve().parent != legacy.resolve()
                    or archived_objects.resolve().parent != cache_dir.resolve()):
                raise ValueError("Object directory must stay inside its cache")
            if archived_objects.exists():
                raise ValueError(f"Both legacy and archived object directories exist: {objects}, {archived_objects}")
        with closing(sqlite3.connect(database)) as connection:
            busy, _, _ = connection.execute("PRAGMA wal_checkpoint(TRUNCATE)").fetchone()
            if busy:
                raise ValueError(f"Legacy MD5 database is in use: {database}")
        if objects.is_dir():
            os.replace(objects, archived_objects)
        os.replace(database, target)
        print(f"Archived MD5 cache: {target}", flush=True)


def report_file(cache_dir, root):
    root_key = hashlib.sha256(os.path.normcase(str(root)).encode("utf-8")).hexdigest()[:16]
    directory = cache_dir / "reports" / f"{root.name}-{root_key}"
    directory.mkdir(parents=True, exist_ok=True)
    return directory / REPORT_NAME


def archive_legacy_report(root, report):
    legacy = root / REPORT_NAME
    if legacy.is_file() and not report.exists():
        with temp_file(report.parent, ".json.partial") as temporary:
            shutil.copyfile(legacy, temporary)
            os.replace(temporary, report)


def md5(path):
    digest = hashlib.md5(usedforsecurity=False)
    with path.open("rb", buffering=BUFFER_SIZE) as source:
        while block := source.read(BUFFER_SIZE):
            digest.update(block)
    return digest.hexdigest()


def file_stamp(path):
    stat = path.stat()
    return stat.st_dev, stat.st_ino, stat.st_size, stat.st_mtime_ns


class Cache:
    def __init__(self, connection, directory):
        self.connection = connection
        self.objects = directory / "objects"
        self.objects.mkdir(exist_ok=True)
        self.lock = Lock()
        self.connection.execute(
            "CREATE TABLE IF NOT EXISTS files (source_md5 TEXT PRIMARY KEY, target_md5 TEXT NOT NULL)"
        )
        self.connection.commit()
        self.sources = dict(self.connection.execute("SELECT source_md5, target_md5 FROM files"))
        self.targets = set(self.sources.values())
        self.stripes = [Lock() for _ in range(128)]

    def record(self, source, target):
        with self.lock:
            with self.connection:
                self.connection.execute(
                    "INSERT OR REPLACE INTO files (source_md5, target_md5) VALUES (?, ?)", (source, target)
                )
            self.sources[source] = target
            self.targets.add(target)

    def object_path(self, target):
        return self.objects / (target + ".ogg")


class Processor:
    def __init__(self, ffmpeg, cache, workers, target_lufs):
        self.ffmpeg = ffmpeg
        self.cache = cache
        self.target_lufs = target_lufs
        self.text_slots = Semaphore(min(workers, 4))
        self.model_lock = Lock()
        self.recognizer = None

    def run_ffmpeg(self, *arguments):
        command = [
            str(self.ffmpeg), "-hide_banner", "-nostdin", "-nostats", "-xerror",
            "-loglevel", "info", "-filter_threads", "1", "-filter_complex_threads", "1",
            *map(str, arguments),
        ]
        run = subprocess.run(
            command, capture_output=True, bufsize=BUFFER_SIZE, creationflags=subprocess.CREATE_NO_WINDOW
        )
        log = run.stderr.decode("utf-8", errors="replace")
        if run.returncode:
            raise ValueError(log.strip()[-1600:] or f"FFmpeg exit code {run.returncode}")
        return run.stdout, log

    @staticmethod
    def input_args(path):
        return ("-threads", "1", "-blocksize", str(BUFFER_SIZE), "-i", path)

    def inspect(self, path, reference=None, processing=None):
        input_args = self.input_args(path)
        meter = "peak=true:framelog=verbose"
        if reference is not None:
            input_args += self.input_args(reference)
            filters = [
                "-filter_complex",
                f"[0:a:0]asetpts=N/SR/TB,asplit=2[meter][current];[meter]ebur128@source={meter}[summary];"
                "[current]asetpts=N/SR/TB,aresample=16000[a];"
                f"[1:a:0]{processing},aresample=16000[b];[a][b]asisdr[comparison]",
                "-map", "[summary]", "-map", "[comparison]",
            ]
        else:
            filters = [
                "-filter_complex",
                f"[0:a:0]asetpts=N/SR/TB,asplit=2[raw][eq];[raw]ebur128@source={meter}[original];"
                f"[eq]{VOICE_EQ},ebur128@shaped={meter}[shaped]",
                "-map", "[original]", "-map", "[shaped]",
            ]
        progress, log = self.run_ffmpeg(*input_args, *filters, "-progress", "pipe:1", "-f", "null", "-")
        streams = AUDIO_STREAM.findall(log.split("Stream mapping:", 1)[0])
        if not streams or streams[0][0] != "vorbis":
            raise ValueError("Expected an Ogg Vorbis audio stream")
        _, rate, layout = streams[0]
        # Some original Ogg headers understate the length of the actual decoded samples.
        durations = re.findall(rb"^out_time_us=(\d+)\s*$", progress, re.M)
        if not durations:
            raise ValueError("FFmpeg did not return the decoded audio duration")
        duration_us = max(map(int, durations))

        def read_meter(name):
            block = re.search(rf"\[ebur128@{name} @ [^\]]+\] Summary:([^\[]+)", log)
            if not block:
                raise ValueError(f"FFmpeg did not return the {name} loudness report")
            loudness = re.search(rf"^\s*I:\s*({NUMBER}) LUFS", block[1], re.M)
            peak = re.search(rf"^\s*Peak:\s*({NUMBER}) dBFS", block[1], re.M)
            if not (loudness and peak):
                raise ValueError(f"FFmpeg did not return usable {name} measurements")
            level, peak = float(loudness[1]), float(peak[1])
            return Audio(
                level if math.isfinite(level) and level > -70 and duration_us >= 400_000 else None,
                peak if math.isfinite(peak) else None,
                duration_us, int(rate), layout,
            )

        source = read_meter("source")
        if reference is None:
            return source, read_meter("shaped")
        similarity = [float(value) for value in re.findall(rf"SI-SDR ch\d+:\s*({NUMBER}) dB", log)]
        return source, min((value for value in similarity if not math.isnan(value)), default=-math.inf)

    def scan(self, path):
        item = Scan(path)
        try:
            item.fingerprint = file_stamp(path)
            item.md5 = md5(path)
            if item.md5 not in self.cache.targets and item.md5 not in self.cache.sources:
                item.audio, item.after_eq = self.inspect(path)
            if file_stamp(path) != item.fingerprint:
                raise ValueError("Source changed during scanning")
        except (OSError, ValueError) as error:
            item.error = str(error)
        return item

    def transcribe(self, path):
        import numpy as np

        with self.text_slots:
            with self.model_lock:
                if self.recognizer is None:
                    import sherpa_onnx

                    self.recognizer = sherpa_onnx.OfflineRecognizer.from_sense_voice(
                        model=str(MODEL / "model.int8.onnx"), tokens=str(MODEL / "tokens.txt"),
                        language="auto", num_threads=1,
                    )
            raw, _ = self.run_ffmpeg(
                *self.input_args(path), "-map", "0:a:0", "-ac", "1", "-ar", "16000",
                "-c:a", "pcm_f32le", "-f", "f32le", "pipe:1",
            )
            samples = np.frombuffer(raw, dtype="<f4")
            peak = np.max(np.abs(samples), initial=0)
            if peak > 0:
                samples = samples * (0.7 / peak)
            # Limit attention memory on long book narration while keeping cuts near quiet points.
            parts = []
            start = 0
            while start < samples.size:
                end = min(start + 25 * 16000, samples.size)
                if end < samples.size:
                    tail = samples[end - 16000:end].reshape(-1, 320)
                    end += -16000 + (int(np.argmin(np.mean(tail * tail, axis=1))) + 1) * 320
                stream = self.recognizer.create_stream()
                stream.accept_waveform(16000, samples[start:end])
                self.recognizer.decode_stream(stream)
                parts.append(stream.result.text)
                start = end
            return "".join(parts)

    def review_text(self, old, new):
        before, after = self.transcribe(old), self.transcribe(new)

        def canonical(text):
            return "".join(c for c in unicodedata.normalize("NFKC", text).casefold() if c.isalnum())

        expected, heard = canonical(before), canonical(after)
        score = SequenceMatcher(None, expected, heard, autojunk=False).ratio() if expected and heard else 0
        return dict(before=before, after=after, similarity=round(score, 4), passed=score >= TEXT_THRESHOLD)

    def restore(self, path, original_md5, target_md5):
        backup = self.cache.object_path(target_md5)
        with temp_file(path.parent, ".partial") as copy:
            shutil.copyfile(backup, copy)
            if md5(copy) != target_md5:
                raise ValueError(f"Backup MD5 mismatch: {backup.name}")
            if md5(path) != original_md5:
                raise ValueError("Source changed during processing")
            os.replace(copy, path)

    def encode_candidate(self, source, candidate, processing):
        processing = f"{processing},asetpts=N/SR/TB"
        self.run_ffmpeg(
            *self.input_args(source), "-map", "0:a:0",
            "-af", processing,
            "-map_metadata", "0", "-c:a", "libvorbis", "-q:a", VORBIS_QUALITY, "-threads", "1",
            "-f", "ogg", "-y", candidate,
        )
        return self.inspect(candidate, reference=source, processing=processing)

    def render(self, item, result):
        source = item.path
        before, shaped = item.audio, item.after_eq
        if before is None:
            before, shaped = self.inspect(source)
            result["input"] = asdict(before)
        if before.peak is None:
            self.cache.record(item.md5, item.md5)
            return "silent"
        if shaped.peak is None:
            raise ValueError("Voice equalization removed all measurable audio")
        result["after_eq"] = asdict(shaped)
        wanted = self.target_lufs - shaped.lufs if shaped.lufs is not None else 0
        limiter_ceiling = MAX_PEAK - PEAK_MARGIN
        gain_limit = limiter_ceiling - shaped.peak + MAX_LIMITER_REDUCTION
        gain = min(wanted, gain_limit)
        output_gain = 0.0
        duration_tolerance_us = DURATION_TOLERANCE_MS * 1000

        with temp_file(self.cache.objects, ".partial") as candidate:
            for attempt in range(4):
                limiter = (
                    f"alimiter=limit={10 ** (limiter_ceiling / 20):.6f}:attack={LIMITER_ATTACK}:"
                    f"release={LIMITER_RELEASE}:level=0:latency=1"
                )
                processing = (
                    f"asetpts=N/SR/TB,{VOICE_EQ},volume={gain:.4f}dB,{limiter},"
                    f"volume={output_gain:.4f}dB"
                )
                after, similarity = self.encode_candidate(source, candidate, processing)
                if after.duration_us - before.duration_us > duration_tolerance_us:
                    # A short final block can decode as a longer Vorbis tail. A small
                    # silent pad can move the ending out of that block. Recheck the result.
                    after, similarity = self.encode_candidate(source, candidate, f"{processing},apad=pad_len=128")
                if after.peak is None:
                    raise ValueError("Encoded audio unexpectedly has no signal")
                if after.peak > MAX_PEAK:
                    # Vorbis can recreate peaks above the limiter ceiling. Attenuate after
                    # limiting so a retry does not increase the amount of compression.
                    output_gain -= after.peak - MAX_PEAK + PEAK_MARGIN
                    continue
                if output_gain < 0 or after.lufs is None or shaped.lufs is None:
                    break
                delta = self.target_lufs - after.lufs
                next_gain = min(gain + delta, gain_limit)
                if abs(delta) <= LOUDNESS_TOLERANCE or abs(gain - next_gain) <= LOUDNESS_TOLERANCE or attempt == 3:
                    break
                gain = next_gain
            if after.peak > MAX_PEAK:
                raise ValueError(f"Encoded true peak remains above {MAX_PEAK} dBTP")
            if (before.sample_rate, before.layout) != (after.sample_rate, after.layout):
                raise ValueError("Sample rate or channel layout changed")
            if abs(before.duration_us - after.duration_us) > duration_tolerance_us:
                raise ValueError(f"Duration changed by more than {DURATION_TOLERANCE_MS} ms")
            if shaped.lufs is not None and after.lufs is None:
                raise ValueError("Encoded audio has no measurable loudness")
            result.update(
                output=asdict(after), gain_db=round(gain + output_gain, 4),
                loudness_delta_lu=round(after.lufs - self.target_lufs, 2) if after.lufs is not None else None,
                si_sdr_db=round(similarity, 3) if math.isfinite(similarity) else None,
                waveform_passed=similarity >= WAVEFORM_THRESHOLD,
            )
            if similarity < WAVEFORM_THRESHOLD:
                review = self.review_text(source, candidate)
                result["text_review"] = review
                if not review["passed"]:
                    return "text_mismatch"
            target_md5 = md5(candidate)
            os.replace(candidate, self.cache.object_path(target_md5))
            self.cache.record(item.md5, target_md5)
            result["target_md5"] = target_md5
            self.restore(source, item.md5, target_md5)
            return "normalized"

    def process(self, item):
        result = dict(source_md5=item.md5, input=asdict(item.audio) if item.audio else None)
        if item.error:
            return dict(result, status="failed", error=item.error)
        try:
            with self.cache.stripes[int(item.md5[:8], 16) % len(self.cache.stripes)]:
                if file_stamp(item.path) != item.fingerprint:
                    raise ValueError("Source changed after the batch scan")
                if item.md5 in self.cache.targets:
                    return dict(result, status="already_target", target_md5=item.md5)
                if target_md5 := self.cache.sources.get(item.md5):
                    backup = self.cache.object_path(target_md5)
                    if backup.is_file() and md5(backup) == target_md5:
                        self.restore(item.path, item.md5, target_md5)
                        return dict(result, status="restored", target_md5=target_md5)
                if md5(item.path) != item.md5:
                    raise ValueError("Source changed after the batch scan")
                status = self.render(item, result)
                if status == "silent":
                    result["target_md5"] = item.md5
                return dict(result, status=status)
        except (OSError, ValueError, RuntimeError, ImportError, sqlite3.Error) as error:
            return dict(result, status="failed", error=str(error))


def in_parallel(function, items, workers, title):
    indexes = iter(enumerate(items))
    results = [None] * len(items)
    start = monotonic()
    print(f"{title}: {len(items):,} files, {workers} workers", flush=True)
    with ThreadPoolExecutor(max_workers=workers) as pool:
        def enqueue():
            if entry := next(indexes, None):
                index, item = entry
                pending[pool.submit(function, item)] = index

        pending = {}
        for _ in range(min(len(items), workers * 8)):
            enqueue()
        completed = 0
        while pending:
            done, _ = wait(pending, return_when=FIRST_COMPLETED)
            for future in done:
                results[pending.pop(future)] = future.result()
                enqueue()
                completed += 1
                if completed % 250 == 0 or completed == len(items):
                    print(f"{title}: {completed:,}/{len(items):,} ({monotonic() - start:.1f}s)", flush=True)
    return results


def discover(root):
    def fail(error):
        raise error

    files = []
    for directory, folders, names in os.walk(root, onerror=fail):
        parent = Path(directory)
        folders[:] = [name for name in folders if not (parent / name).is_junction() and not (parent / name).is_symlink()]
        files.extend(
            path for path in (parent / name for name in names)
            if path.suffix.lower() == ".ogg" and not path.is_symlink()
        )
    return sorted(files)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("audio_directory", type=Path)
    parser.add_argument("--client-version", choices=CLIENT_LOUDNESS, default=DEFAULT_CLIENT)
    parser.add_argument("--workers", type=int, default=min(24, os.cpu_count() or 8))
    parser.add_argument("--archive-only", action="store_true", help="Move the legacy cache and retain its report")
    args = parser.parse_args()
    if not 1 <= args.workers <= 64:
        parser.error("--workers must be between 1 and 64")
    root = args.audio_directory.resolve()
    if not root.is_dir():
        parser.error(f"Audio directory does not exist: {root}")
    for local in (RUNTIME.resolve(), ARTIFECT.resolve()):
        if local.is_relative_to(root) or root.is_relative_to(local):
            parser.error("Audio directory must be separate from the tool runtime and artifacts")

    target_lufs = CLIENT_LOUDNESS[args.client_version]
    cache_dir = ARTIFECT / f"{args.client_version}-{PROFILE}"
    cache_dir.mkdir(parents=True, exist_ok=True)
    try:
        with batch_lock(cache_dir):
            archive_legacy_cache(cache_dir)
            report = report_file(cache_dir, root)
            archive_legacy_report(root, report)
            if args.archive_only:
                print(f"Artifacts: {cache_dir}\nReport: {report}", flush=True)
                return 0
            counts = normalize(parser, args, root, cache_dir, report, target_lufs)
    except (OSError, ValueError, sqlite3.Error) as error:
        parser.error(str(error))
    return 1 if counts.get("failed") or counts.get("text_mismatch") else 0


def normalize(parser, args, root, cache_dir, report, target_lufs):
    ffmpeg = RUNTIME / "ffmpeg.exe"
    python_deps = RUNTIME / "python"
    if not all(path.is_file() for path in (ffmpeg, MODEL / "model.int8.onnx", MODEL / "tokens.txt")):
        parser.error("Runtime files are missing. See tools/QuestEchoVoice/src/deployment.md.")
    sys.path.insert(0, str(python_deps))
    try:
        import numpy  # noqa: F401
        import sherpa_onnx  # noqa: F401
    except (ImportError, OSError) as error:
        parser.error(f"Offline text review dependencies are missing: {error}. See deployment.md.")
    files = discover(root)
    if not files:
        parser.error("No .ogg files found")
    with closing(sqlite3.connect(cache_dir / "md5.sqlite3", check_same_thread=False)) as connection:
        connection.execute("PRAGMA journal_mode=WAL")
        processor = Processor(ffmpeg, Cache(connection, cache_dir), args.workers, target_lufs)
        scanned = in_parallel(processor.scan, files, args.workers, "Scan")
        processed = in_parallel(processor.process, scanned, args.workers, "Normalize")
    return write_report(report, root, files, processed, args.client_version, target_lufs)


def write_report(path, root, files, processed, client_version, target_lufs):
    counts = {}
    for audio_path, row in zip(files, processed):
        row["file"] = audio_path.relative_to(root).as_posix()
        status = row["status"]
        counts[status] = counts.get(status, 0) + 1
    report = {
        "directory": str(root), "client_version": client_version, "target_lufs": target_lufs,
        "max_true_peak_dbtp": MAX_PEAK,
        "waveform_threshold_si_sdr_db": WAVEFORM_THRESHOLD, "text_similarity_threshold": TEXT_THRESHOLD,
        "counts": counts, "files": processed,
    }
    with temp_file(path.parent, ".json.partial") as temporary:
        with temporary.open("w", encoding="utf-8", buffering=BUFFER_SIZE) as output:
            json.dump(report, output, ensure_ascii=False, allow_nan=False, separators=(",", ":"))
        os.replace(temporary, path)
    print(f"{json.dumps(counts)}\nReport: {path}", flush=True)
    return counts


if __name__ == "__main__":
    raise SystemExit(main())
