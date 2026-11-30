# ABOUTME: Builds the bundled SQLite accident database from the official MUP xlsx resources.
# ABOUTME: Parses the 9 positional columns, repairs coordinates, normalises text and writes dataset_meta.

"""Build `serbian_traffic.db` from the pinned xlsx files.

The source workbooks have no header row: every file has exactly one sheet and 9 positional
columns (accident id, department, station, date, X=longitude, Y=latitude, type,
participants, official description). Sheet names drift between publications, so the first
sheet is used and never selected by name.

Conventions are copied from the bundle shipped in 2026-01 so the Flutter app keeps working:

* `date_and_time` is `YYYY-MM-DD HH:MM:SS`, parsed strictly from `dd.mm.yyyy,HH:MM`;
* `accident_id` is stored as TEXT (ids are ints without leading zeros);
* text is trimmed, en/em dashes become ASCII `-`, empty strings become NULL;
* lookup tables are filled in first-seen order (department/station/type names are UNIQUE);
* rows are inserted in chronological file order (2015 -> 2026); nothing is de-duplicated
  (`accident_id` deliberately repeats for multi-scenario rows).

Coordinate repair: the official 2024 file lost its decimal points (`20358773` means
`20.358773`). Every coordinate is checked: if `abs(value) > 1000` it is divided by 10 until
`abs(value) < 100` (at most 12 divisions); the result is kept only when longitude is in
[17.5, 23.5] and latitude in [41.5, 46.5], otherwise that coordinate is stored as NULL.
The rule is a no-op for 2015-2023 and 2025-2026 and recovers 32,326 of the 32,330 2024 rows.

On success the DB carries a `dataset_meta` table with the contract the app relies on:
`dataset_version`, `first_date`, `latest_date`, `row_count`, `built_at` and `source_files`.
"""

from __future__ import annotations

import argparse
import json
import math
import os
import sqlite3
import sys
import time
import traceback
from datetime import datetime, timezone
from pathlib import Path

from openpyxl import load_workbook

from fetch import verify_file

SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parent.parent
DEFAULT_MANIFEST = SCRIPT_DIR / "sources.json"
DEFAULT_OUT = REPO_ROOT / "build" / "data" / "serbian_traffic.db"

DATE_INPUT_FORMAT = "%d.%m.%Y,%H:%M"
DATE_DB_FORMAT = "%Y-%m-%d %H:%M:%S"
LON_RANGE = (17.5, 23.5)
LAT_RANGE = (41.5, 46.5)
MAX_COORD_DIVISIONS = 12
INSERT_BATCH = 20_000

# The exact schema the Flutter app queries. Keep in sync with
# assets/db/serbian_traffic.db.zip: same tables, columns and indexes, plus dataset_meta.
SCHEMA_SQL = """
CREATE TABLE departments (id INTEGER PRIMARY KEY, name TEXT UNIQUE);
CREATE TABLE stations (id INTEGER PRIMARY KEY, name TEXT UNIQUE);
CREATE TABLE types (id INTEGER PRIMARY KEY, name TEXT UNIQUE);
CREATE TABLE accidents (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  accident_id TEXT, department_id INTEGER, station_id INTEGER, type_id INTEGER,
  date_and_time TEXT, longitude REAL, latitude REAL, participants TEXT, official_desc TEXT, year INTEGER,
  FOREIGN KEY(department_id) REFERENCES departments(id),
  FOREIGN KEY(station_id) REFERENCES stations(id),
  FOREIGN KEY(type_id) REFERENCES types(id)
);
CREATE TABLE dataset_meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);
"""
INDEX_SQL = (
    "CREATE INDEX idx_date ON accidents(date_and_time)",
    "CREATE INDEX idx_dept ON accidents(department_id)",
    "CREATE INDEX idx_station ON accidents(station_id)",
    "CREATE INDEX idx_type ON accidents(type_id)",
    "CREATE INDEX idx_orig_id ON accidents(accident_id)",
)
INSERT_SQL = (
    "INSERT INTO accidents (accident_id, department_id, station_id, type_id, "
    "date_and_time, longitude, latitude, participants, official_desc, year) "
    "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)"
)


class BuildError(RuntimeError):
    """A source or consistency problem that must stop the build."""


def log(message: str) -> None:
    print(f"[build] {message}", flush=True)


def load_manifest(path: Path) -> dict:
    try:
        manifest = json.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError:
        raise BuildError(f"manifest not found: {path}")
    except json.JSONDecodeError as exc:
        raise BuildError(f"manifest is not valid JSON: {path}: {exc}")

    files = manifest.get("files")
    if not isinstance(files, list) or not files:
        raise BuildError(f"manifest has no 'files' list: {path}")
    for key in ("dataset_version", "expected"):
        if key not in manifest:
            raise BuildError(f"manifest is missing '{key}': {path}")
    try:
        ordered = sorted(files, key=lambda f: (int(f["year"]), str(f["order"])))
    except (KeyError, TypeError, ValueError) as exc:
        raise BuildError(f"manifest file entries must have integer 'year' and 'order': {exc}")

    years = [int(f["year"]) for f in ordered]
    if len(set(years)) != len(years):
        raise BuildError(f"manifest lists a year more than once: {years}")
    if years != sorted(years):
        raise BuildError(f"manifest file order is not chronological: {years}")
    for entry in ordered:
        for key in ("file", "sha1", "bytes", "rows", "coverage"):
            if key not in entry:
                raise BuildError(f"manifest entry '{entry.get('file', '?')}' is missing '{key}'")
        coverage = entry["coverage"]
        if "first_date" not in coverage or "last_date" not in coverage:
            raise BuildError(
                f"manifest entry '{entry['file']}' has an incomplete coverage range"
            )
    return manifest


def text_norm(value: object) -> str | None:
    """Trim, normalise en/em dashes to '-', and turn an empty result into NULL."""
    if value is None:
        return None
    text = str(value).strip()
    if not text:
        return None
    return text.replace("\u2013", "-").replace("\u2014", "-")


def lookup_norm(value: object, column: str, where: str) -> str:
    text = text_norm(value)
    if text is None:
        raise BuildError(f"{where}: empty {column}")
    return text


def coerce_coordinate(value: object, column: str, where: str) -> float | None:
    """Accept float, int or text coordinates ('20,35' included); None stays None."""
    if value is None:
        return None
    if isinstance(value, bool):
        raise BuildError(f"{where}: {column} is a boolean: {value!r}")
    if isinstance(value, (int, float)):
        number = float(value)
    else:
        text = str(value).strip().replace(",", ".")
        if not text:
            return None
        try:
            number = float(text)
        except ValueError:
            raise BuildError(f"{where}: {column} is not numeric: {value!r}") from None
    if not math.isfinite(number):
        raise BuildError(f"{where}: {column} is not finite: {value!r}")
    return number


def repair_coordinate(number: float) -> tuple[float, int]:
    """Undo the 2024 decimal-point loss. Returns (value, divisions_applied)."""
    divisions = 0
    if abs(number) > 1000:
        while abs(number) >= 100 and divisions < MAX_COORD_DIVISIONS:
            number /= 10.0
            divisions += 1
    return number, divisions


def normalise_coordinate(raw: object, column: str, where: str) -> tuple[float | None, int]:
    """Coerce one coordinate and apply the decimal-point repair; None means an empty cell."""
    if raw is None or (isinstance(raw, str) and not raw.strip()):
        return None, 0
    number = coerce_coordinate(raw, column, where)
    assert number is not None  # coerce_coordinate only returns None for empty cells
    return repair_coordinate(number)


def normalise_date(value: object, where: str) -> tuple[datetime, str]:
    if not isinstance(value, str):
        raise BuildError(f"{where}: date cell is {type(value).__name__}, expected text 'dd.mm.yyyy,HH:MM'")
    text = value.strip()
    try:
        parsed = datetime.strptime(text, DATE_INPUT_FORMAT)
    except ValueError:
        raise BuildError(f"{where}: cannot parse date {value!r} with {DATE_INPUT_FORMAT!r}") from None
    return parsed, parsed.strftime(DATE_DB_FORMAT)


def normalise_id(value: object, where: str) -> str:
    if isinstance(value, bool):
        raise BuildError(f"{where}: accident id is a boolean: {value!r}")
    if isinstance(value, int):
        return str(value)
    if isinstance(value, str):
        text = value.strip()
        if text:
            return text
    raise BuildError(f"{where}: bad accident id {value!r} (expected a non-empty int/text)")


def default_built_at() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def normalise_built_at(value: str | None) -> str:
    if value is None:
        return default_built_at()
    text = value.strip()
    try:
        parsed = datetime.fromisoformat(text.replace("Z", "+00:00"))
    except ValueError:
        raise BuildError(
            f"--built-at must be ISO-8601, e.g. 2026-11-30T11:00:00Z, got {value!r}"
        ) from None
    if parsed.tzinfo is None:
        parsed = parsed.replace(tzinfo=timezone.utc)
    return parsed.astimezone(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def lookup_id(table: str, name: str, cache: dict[str, int], connection: sqlite3.Connection) -> int:
    existing = cache.get(name)
    if existing is not None:
        return existing
    cursor = connection.execute(f"INSERT INTO {table} (name) VALUES (?)", (name,))
    identifier = int(cursor.lastrowid)
    cache[name] = identifier
    return identifier


def read_file(entry: dict, sources_dir: Path, connection: sqlite3.Connection,
              dept_cache: dict[str, int], station_cache: dict[str, int],
              type_cache: dict[str, int]) -> dict[str, object]:
    """Parse one workbook and insert its rows. Returns per-file statistics."""
    path = sources_dir / entry["file"]
    if not path.exists():
        raise BuildError(f"missing source file: {path} (run scripts/data/fetch.py first)")
    try:
        verify_file(path, entry)
    except ValueError as exc:
        raise BuildError(str(exc)) from exc

    year = int(entry["year"])
    expected_rows = int(entry["rows"])
    started = time.monotonic()
    log(f"{entry['file']}: opening {path} ({path.stat().st_size:,} bytes, {expected_rows:,} expected rows)")

    workbook = load_workbook(path, read_only=True, data_only=True)
    try:
        if len(workbook.sheetnames) != 1:
            raise BuildError(
                f"{entry['file']}: expected exactly 1 sheet, found {len(workbook.sheetnames)}: "
                f"{workbook.sheetnames}"
            )
        sheet = workbook[workbook.sheetnames[0]]
        if sheet.max_row != expected_rows:
            raise BuildError(
                f"{entry['file']}: sheet has {sheet.max_row} rows, manifest pins {expected_rows}"
            )
        if sheet.max_column != 9:
            raise BuildError(
                f"{entry['file']}: sheet has {sheet.max_column} columns, expected 9"
            )

        rows_inserted = 0
        repaired_cells = 0
        lon_null = 0
        lat_null = 0
        rows_with_null_coordinate = 0
        min_date: datetime | None = None
        max_date: datetime | None = None
        batch: list[tuple[object, ...]] = []

        for row_number, row in enumerate(sheet.iter_rows(min_row=1, max_col=9, values_only=True), start=1):
            where = f"{entry['file']} row {row_number}"
            if row is None or len(row) != 9:
                raise BuildError(f"{where}: expected 9 cell values, got {row!r}")
            raw_id, raw_dept, raw_station, raw_date, raw_lon, raw_lat, raw_type, raw_participants, raw_desc = row

            accident_id = normalise_id(raw_id, where)
            parsed_date, date_and_time = normalise_date(raw_date, where)
            if parsed_date.year != year:
                raise BuildError(
                    f"{where}: date {date_and_time} is not in the manifest year {year}"
                )

            longitude, lon_divisions = normalise_coordinate(raw_lon, "X (longitude)", where)
            latitude, lat_divisions = normalise_coordinate(raw_lat, "Y (latitude)", where)

            if longitude is None:
                lon_null += 1
            elif not LON_RANGE[0] <= longitude <= LON_RANGE[1]:
                longitude = None
                lon_null += 1
            if latitude is None:
                lat_null += 1
            elif not LAT_RANGE[0] <= latitude <= LAT_RANGE[1]:
                latitude = None
                lat_null += 1
            if longitude is None or latitude is None:
                rows_with_null_coordinate += 1
            repaired_cells += (1 if lon_divisions else 0) + (1 if lat_divisions else 0)

            department = lookup_norm(raw_dept, "department", where)
            station = lookup_norm(raw_station, "station", where)
            accident_type = lookup_norm(raw_type, "type", where)

            if min_date is None or parsed_date < min_date:
                min_date = parsed_date
            if max_date is None or parsed_date > max_date:
                max_date = parsed_date

            batch.append((
                accident_id,
                lookup_id("departments", department, dept_cache, connection),
                lookup_id("stations", station, station_cache, connection),
                lookup_id("types", accident_type, type_cache, connection),
                date_and_time,
                longitude,
                latitude,
                text_norm(raw_participants),
                text_norm(raw_desc),
                parsed_date.year,
            ))
            rows_inserted += 1

            if len(batch) >= INSERT_BATCH:
                connection.executemany(INSERT_SQL, batch)
                batch.clear()

        if batch:
            connection.executemany(INSERT_SQL, batch)
            batch.clear()

        if rows_inserted != expected_rows:
            raise BuildError(
                f"{entry['file']}: inserted {rows_inserted} rows, manifest pins {expected_rows}"
            )
        coverage = entry["coverage"]
        actual_first = min_date.date().isoformat() if min_date else None
        actual_last = max_date.date().isoformat() if max_date else None
        if actual_first != coverage["first_date"] or actual_last != coverage["last_date"]:
            raise BuildError(
                f"{entry['file']}: parsed coverage {actual_first}..{actual_last}, "
                f"manifest pins {coverage['first_date']}..{coverage['last_date']}"
            )

        stats = {
            "file": entry["file"],
            "year": year,
            "rows": rows_inserted,
            "coverage": f"{actual_first}..{actual_last}",
            "repaired_cells": repaired_cells,
            "lon_null": lon_null,
            "lat_null": lat_null,
            "rows_with_null_coordinate": rows_with_null_coordinate,
            "source_bytes": path.stat().st_size,
        }
        log(
            f"{entry['file']}: {rows_inserted:,} rows in {time.monotonic() - started:.1f}s "
            f"(coverage {actual_first}..{actual_last}, repaired cells {repaired_cells:,}, "
            f"NULL coords {rows_with_null_coordinate})"
        )
        return stats
    finally:
        workbook.close()


def build(manifest: dict, sources_dir: Path, out: Path, built_at: str) -> dict[str, object]:
    out = out.expanduser().resolve()
    out.parent.mkdir(parents=True, exist_ok=True)
    temp_path = out.with_name(out.name + ".building")
    for stale in (temp_path, temp_path.with_name(temp_path.name + "-journal")):
        if stale.exists():
            stale.unlink()

    expected = manifest["expected"]
    dataset_version = str(manifest["dataset_version"])
    ordered_files = sorted(manifest["files"], key=lambda f: (int(f["year"]), str(f["order"])))
    log(f"output {out}")
    log(f"dataset_version {dataset_version}; sources dir {sources_dir}")

    connection = sqlite3.connect(temp_path)
    try:
        connection.execute("PRAGMA journal_mode=DELETE")
        connection.execute("PRAGMA synchronous=OFF")
        connection.execute("PRAGMA foreign_keys=OFF")
        connection.executescript(SCHEMA_SQL)
        connection.execute("BEGIN")

        dept_cache: dict[str, int] = {}
        station_cache: dict[str, int] = {}
        type_cache: dict[str, int] = {}
        stats: list[dict[str, object]] = []
        for entry in ordered_files:
            stats.append(
                read_file(entry, sources_dir, connection, dept_cache, station_cache, type_cache)
            )
        connection.commit()

        log("creating indexes")
        for statement in INDEX_SQL:
            connection.execute(statement)

        total_rows = connection.execute("SELECT COUNT(*) FROM accidents").fetchone()[0]
        per_year = {
            int(year): int(count)
            for year, count in connection.execute(
                "SELECT year, COUNT(*) FROM accidents GROUP BY year ORDER BY year"
            )
        }
        first_date = connection.execute("SELECT MIN(date_and_time) FROM accidents").fetchone()[0]
        latest_date = connection.execute("SELECT MAX(date_and_time) FROM accidents").fetchone()[0]

        expected_per_year = {int(year): int(count) for year, count in expected["per_year"].items()}
        if total_rows != int(expected["row_count"]):
            raise BuildError(
                f"built {total_rows} rows, manifest pins {expected['row_count']}"
            )
        if per_year != expected_per_year:
            raise BuildError(f"per-year counts differ from manifest: {per_year} != {expected_per_year}")
        if latest_date[:10] != expected["latest_date"]:
            raise BuildError(
                f"latest date {latest_date}, manifest pins {expected['latest_date']}"
            )
        if first_date[:10] != expected["first_date"]:
            raise BuildError(f"first date {first_date}, manifest pins {expected['first_date']}")

        meta = {
            "dataset_version": dataset_version,
            "first_date": first_date[:10],
            "latest_date": latest_date[:10],
            "row_count": str(total_rows),
            "built_at": built_at,
            "source_files": json.dumps(
                [
                    {"file": entry["file"], "sha1": entry["sha1"], "rows": int(entry["rows"])}
                    for entry in ordered_files
                ],
                ensure_ascii=False,
                separators=(",", ":"),
            ),
        }
        connection.executemany(
            "INSERT INTO dataset_meta (key, value) VALUES (?, ?)", list(meta.items())
        )
        connection.commit()

        log("running PRAGMA integrity_check")
        integrity = connection.execute("PRAGMA integrity_check").fetchone()[0]
        if integrity != "ok":
            raise BuildError(f"PRAGMA integrity_check failed: {integrity}")

        log("VACUUM")
        connection.execute("VACUUM")
    finally:
        connection.close()

    os.replace(temp_path, out)

    report = {
        "out": str(out),
        "size_bytes": out.stat().st_size,
        "total_rows": total_rows,
        "per_year": per_year,
        "first_date": first_date,
        "latest_date": latest_date,
        "dataset_version": dataset_version,
        "built_at": built_at,
        "stats": stats,
        "departments": len(dept_cache),
        "stations": len(station_cache),
        "types": len(type_cache),
    }
    return report


def print_report(report: dict[str, object]) -> None:
    log("per-year result:")
    print(
        f"  {'year':>4}  {'rows':>7}  {'source bytes':>12}  {'repaired cells':>14}  "
        f"{'NULL lon':>8}  {'NULL lat':>8}",
        flush=True,
    )
    for item in report["stats"]:
        print(
            f"  {item['year']:>4}  {item['rows']:>7,}  {item['source_bytes']:>12,}  "
            f"{item['repaired_cells']:>14,}  {item['lon_null']:>8,}  {item['lat_null']:>8,}",
            flush=True,
        )
    size_mb = int(report["size_bytes"]) / (1024 * 1024)
    log(
        f"lookups: {report['departments']} departments, {report['stations']} stations, "
        f"{report['types']} types"
    )
    log(
        f"rows {int(report['total_rows']):,}; coverage {report['first_date']} .. {report['latest_date']}"
    )
    log(f"wrote {report['out']} ({int(report['size_bytes']):,} bytes, {size_mb:.1f} MiB)")


def cleanup_temp(out: Path) -> None:
    """Remove a half-built database left behind by a failed run."""
    out = out.expanduser().resolve()
    temp_path = out.with_name(out.name + ".building")
    suffixes = ("", "-journal", "-wal", "-shm")
    for suffix in suffixes:
        stale = Path(str(temp_path) + suffix)
        if stale.exists():
            stale.unlink()


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Build serbian_traffic.db from the sha1-verified xlsx sources.",
        epilog=(
            "Example: python3 scripts/data/build_db.py "
            "--sources-dir build/data/sources --out build/data/serbian_traffic.db\n"
            "The build is strict: sheet/row/date/coverage mismatches and unparsable cells abort it."
        ),
    )
    parser.add_argument(
        "--sources-dir",
        type=Path,
        required=True,
        help="directory holding the xlsx files downloaded by fetch.py",
    )
    parser.add_argument(
        "--out",
        type=Path,
        required=True,
        help="path of the SQLite database to write (replaced atomically)",
    )
    parser.add_argument(
        "--manifest",
        type=Path,
        default=DEFAULT_MANIFEST,
        help=f"path to sources.json (default: {DEFAULT_MANIFEST})",
    )
    parser.add_argument(
        "--built-at",
        default=None,
        help="ISO-8601 UTC build timestamp for dataset_meta (default: now, e.g. 2026-11-30T11:00:00Z)",
    )
    args = parser.parse_args(argv)

    started = time.monotonic()
    try:
        manifest = load_manifest(args.manifest)
        report = build(
            manifest,
            args.sources_dir.expanduser().resolve(),
            args.out,
            normalise_built_at(args.built_at),
        )
        print_report(report)
    except BuildError as exc:
        cleanup_temp(args.out)
        print(f"[build] ERROR: {exc}", file=sys.stderr, flush=True)
        return 1
    except Exception:  # noqa: BLE001 - report the traceback, exit non-zero
        cleanup_temp(args.out)
        traceback.print_exc()
        print("[build] ERROR: unexpected failure (see traceback above)", file=sys.stderr, flush=True)
        return 1

    log(f"OK: build finished in {time.monotonic() - started:.1f}s")
    return 0


if __name__ == "__main__":
    sys.exit(main())
