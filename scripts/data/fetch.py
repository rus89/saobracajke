# ABOUTME: Downloads the official MUP traffic-accident xlsx resources listed in sources.json.
# ABOUTME: Verifies each download against the pinned sha1 and byte size, skips files already correct.

"""Download the pinned data.gov.rs accident workbooks.

`sources.json` is the single source of truth: every resource's URL, file name, sha1 and
byte size are pinned there. This script downloads what is missing or wrong into a local
directory (default `build/data/sources`), verifying size and sha1 before the file is
accepted. Files that already match are skipped, so re-running is cheap.

Exit code 0 means every pinned file is present and verified; anything else is a failure.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parent.parent
DEFAULT_MANIFEST = SCRIPT_DIR / "sources.json"
DEFAULT_DEST = REPO_ROOT / "build" / "data" / "sources"
USER_AGENT = "saobracajke-data-pipeline/1.0 (data.gov.rs open-data rebuild)"
CHUNK_SIZE = 1 << 20  # 1 MiB


def log(message: str) -> None:
    print(f"[fetch] {message}", flush=True)


def sha1_of(path: Path) -> str:
    digest = hashlib.sha1()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(CHUNK_SIZE), b""):
            digest.update(chunk)
    return digest.hexdigest()


def verify_file(path: Path, entry: dict) -> None:
    """Reject a local source unless its bytes match the pinned manifest."""
    actual_size = path.stat().st_size
    expected_size = int(entry["bytes"])
    if actual_size != expected_size:
        raise ValueError(
            f"{path.name}: size mismatch: got {actual_size} bytes, expected {expected_size}"
        )
    actual_sha1 = sha1_of(path)
    expected_sha1 = entry["sha1"].lower()
    if actual_sha1 != expected_sha1:
        raise ValueError(
            f"{path.name}: sha1 mismatch: got {actual_sha1}, expected {expected_sha1}"
        )


def load_manifest(path: Path) -> dict:
    try:
        manifest = json.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError:
        raise SystemExit(f"[fetch] ERROR: manifest not found: {path}")
    except json.JSONDecodeError as exc:
        raise SystemExit(f"[fetch] ERROR: manifest is not valid JSON: {path}: {exc}")

    files = manifest.get("files")
    if not isinstance(files, list) or not files:
        raise SystemExit(f"[fetch] ERROR: manifest has no 'files' list: {path}")
    if "dataset_version" not in manifest:
        raise SystemExit(f"[fetch] ERROR: manifest has no 'dataset_version': {path}")
    for index, entry in enumerate(files):
        for key in ("file", "url", "sha1", "bytes", "rows", "year"):
            if key not in entry:
                raise SystemExit(
                    f"[fetch] ERROR: manifest file entry #{index} is missing '{key}'"
                )
        if len(entry["sha1"]) != 40 or any(c not in "0123456789abcdef" for c in entry["sha1"]):
            raise SystemExit(
                f"[fetch] ERROR: manifest entry '{entry['file']}' has an invalid sha1"
            )
    return manifest


def download_once(url: str, target: Path, timeout: float) -> None:
    """Stream `url` into `target`, replacing it atomically only after a full read."""
    request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    temp = target.with_name(target.name + ".part")
    try:
        with urllib.request.urlopen(request, timeout=timeout) as response, temp.open("wb") as out:
            for chunk in iter(lambda: response.read(CHUNK_SIZE), b""):
                out.write(chunk)
        os.replace(temp, target)
    finally:
        if temp.exists():
            temp.unlink()


def fetch_file(entry: dict, dest: Path, timeout: float, retries: int) -> str:
    """Ensure one pinned file is present and correct. Returns 'cached' or 'downloaded'."""
    target = dest / entry["file"]
    expected_size = int(entry["bytes"])
    expected_sha1 = entry["sha1"].lower()

    if target.exists():
        actual_size = target.stat().st_size
        actual_sha1 = sha1_of(target)
        if actual_size == expected_size and actual_sha1 == expected_sha1:
            log(f"{entry['file']}: ok (already present, sha1 {expected_sha1})")
            return "cached"
        log(
            f"{entry['file']}: present but wrong (size {actual_size}/{expected_size}, "
            f"sha1 {actual_sha1}/{expected_sha1}); re-downloading"
        )

    last_error: Exception | None = None
    for attempt in range(1, retries + 1):
        try:
            log(f"{entry['file']}: downloading {entry['url']} (attempt {attempt}/{retries})")
            started = time.monotonic()
            download_once(entry["url"], target, timeout)
            verify_file(target, entry)
            log(
                f"{entry['file']}: ok ({expected_size} bytes, sha1 {expected_sha1}, "
                f"{time.monotonic() - started:.1f}s)"
            )
            return "downloaded"
        except (urllib.error.URLError, urllib.error.HTTPError, TimeoutError, OSError, ValueError) as exc:
            last_error = exc
            if target.exists():
                target.unlink()
            log(f"{entry['file']}: attempt {attempt} failed: {exc}")
            if attempt < retries:
                time.sleep(min(2.0 * attempt, 10.0))

    raise RuntimeError(f"{entry['file']}: giving up after {retries} attempts: {last_error}")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Download and sha1-verify the xlsx resources pinned in sources.json.",
        epilog=(
            "Example: python3 scripts/data/fetch.py --dest build/data/sources\n"
            "Re-running is safe: files that already match the pinned sha1 are skipped."
        ),
    )
    parser.add_argument(
        "--manifest",
        type=Path,
        default=DEFAULT_MANIFEST,
        help=f"path to sources.json (default: {DEFAULT_MANIFEST})",
    )
    parser.add_argument(
        "--dest",
        type=Path,
        default=DEFAULT_DEST,
        help=f"directory for the downloaded xlsx files (default: {DEFAULT_DEST})",
    )
    parser.add_argument(
        "--force",
        action="store_true",
        help="re-download every file even if the existing copy is correct",
    )
    parser.add_argument(
        "--timeout",
        type=float,
        default=120.0,
        help="per-request network timeout in seconds (default: 120)",
    )
    parser.add_argument(
        "--retries",
        type=int,
        default=3,
        help="attempts per file (default: 3)",
    )
    args = parser.parse_args(argv)

    if args.retries < 1:
        parser.error("--retries must be >= 1")

    manifest = load_manifest(args.manifest)
    dest = args.dest.expanduser().resolve()
    dest.mkdir(parents=True, exist_ok=True)

    files = sorted(manifest["files"], key=lambda f: (int(f["year"]), str(f["order"])))
    log(
        f"manifest {args.manifest} (dataset {manifest['dataset_version']}, "
        f"{len(files)} files, {sum(int(f['rows']) for f in files)} rows)"
    )
    log(f"destination {dest}")

    counts = {"cached": 0, "downloaded": 0}
    failures: list[str] = []
    for entry in files:
        try:
            if args.force and (dest / entry["file"]).exists():
                (dest / entry["file"]).unlink()
            counts[fetch_file(entry, dest, args.timeout, args.retries)] += 1
        except Exception as exc:  # noqa: BLE001 - keep going so the report lists every failure
            failures.append(f"{entry['file']}: {exc}")

    for entry in files:
        target = dest / entry["file"]
        if not target.exists():
            failures.append(f"{entry['file']}: missing after fetch")

    total_bytes = sum((dest / e["file"]).stat().st_size for e in files if (dest / e["file"]).exists())
    log(
        f"done: {counts['downloaded']} downloaded, {counts['cached']} cached, "
        f"{total_bytes} bytes on disk"
    )
    if failures:
        for failure in failures:
            print(f"[fetch] ERROR: {failure}", file=sys.stderr, flush=True)
        print(f"[fetch] FAILED: {len(failures)} file(s) not verified", file=sys.stderr, flush=True)
        return 1

    log(f"OK: all {len(files)} files present and sha1-verified")
    return 0


if __name__ == "__main__":
    sys.exit(main())
