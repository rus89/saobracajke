# ABOUTME: Verifies the rebuilt serbian_traffic.db against pinned expectations and the shipped DB.
# ABOUTME: Checks counts, id sets, coordinates, metadata, schema and random xlsx spot-checks; exits non-zero on mismatch.

"""Machine-verify a freshly built `serbian_traffic.db`.

The checks are the ones pinned in docs/plans/2026-11-30-data-refresh.md section 6:

1. total rows, unique accident ids and the extra rows that legitimately share an id;
2. per-year row counts;
3. the department/station/type lookup tables and the app schema;
4. the 2015-2024 accident_id sets compared both ways with the previously shipped DB;
5. the `dataset_meta` contract and that no row is newer than `latest_date`;
6. row-level date/id integrity and the en/em-dash normalisation;
7. coordinates: the 4 unrecoverable 2024 rows, the country bounding box, and a
   2024-vs-2015-2023 per-station distance check (fail if >0.2% of rows are >60 km away);
8. 50 random full-row spot-checks against the source xlsx files (fixed seed, every file);
9. `PRAGMA integrity_check`;
10. `kAssetDataVersion` in the app matches the bundle's `dataset_version`;

plus a schema compatibility check against the shipped DB.

Pass `--previous-zip` to point at another shipped DB archive (defaults to
`assets/db/serbian_traffic.db.zip`). Exit code 0 means every check passed.
"""

from __future__ import annotations

import argparse
import json
import math
import random
import re
import sqlite3
import statistics
import sys
import tempfile
import zipfile
from dataclasses import dataclass, field
from datetime import datetime
from pathlib import Path
from typing import Iterable
from urllib.parse import quote

from openpyxl import load_workbook

from fetch import verify_file

SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parent.parent
DEFAULT_MANIFEST = SCRIPT_DIR / "sources.json"
DEFAULT_PREVIOUS_ZIP = REPO_ROOT / "assets" / "db" / "serbian_traffic.db.zip"
DEFAULT_DART_VERSION_FILE = (
    REPO_ROOT / "lib" / "core" / "services" / "dataset_version.dart"
)
DATE_DB_FORMAT = "%Y-%m-%d %H:%M:%S"
DATE_INPUT_FORMAT = "%d.%m.%Y,%H:%M"
LON_RANGE = (17.5, 23.5)
LAT_RANGE = (41.5, 46.5)
MAX_COORD_DIVISIONS = 12
EARTH_RADIUS_KM = 6371.0088

EXPECTED_TOTAL_ROWS = 378_795
EXPECTED_UNIQUE_IDS = 376_408
EXPECTED_DUPLICATE_EXTRA_ROWS = 2_387
EXPECTED_PER_YEAR = {
    2015: 6_763,
    2016: 36_165,
    2017: 36_672,
    2018: 35_993,
    2019: 35_956,
    2020: 30_891,
    2021: 34_751,
    2022: 33_399,
    2023: 32_974,
    2024: 32_330,
    2025: 33_415,
    2026: 29_486,
}
EXPECTED_DEPARTMENTS = [
    "BEOGRAD", "BOR", "JAGODINA", "KIKINDA", "KRAGUJEVAC", "KRALJEVO", "KRUŠEVAC",
    "LESKOVAC", "NIŠ", "NOVI PAZAR", "NOVI SAD", "PANČEVO", "PIROT", "POŽAREVAC",
    "PRIJEPOLJE", "PROKUPLJE", "SMEDEREVO", "SOMBOR", "SREMSKA MITROVICA", "SUBOTICA",
    "UŽICE", "VALJEVO", "VRANJE", "ZAJEČAR", "ZRENJANIN", "ČAČAK", "ŠABAC",
]
EXPECTED_STATION_COUNT = 162
EXPECTED_TYPES = ["Sa mat.stetom", "Sa povredjenim", "Sa poginulim"]
EXPECTED_META = {
    "dataset_version": "2026-11",
    "first_date": "2015-01-01",
    "latest_date": "2026-10-31",
    "row_count": str(EXPECTED_TOTAL_ROWS),
}
EXPECTED_NULL_COORDINATE_IDS = {"1461279", "1502573", "1487587", "1497334"}
EXPECTED_2024_MAPPABLE_ROWS = 32_326
MAX_PCT_BEYOND_60_KM = 0.2
BUILT_AT_PATTERN = re.compile(r"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$")

# (column name, declared type, NOT NULL, part of PRIMARY KEY) as PRAGMA table_info reports it.
EXPECTED_TABLE_COLUMNS: dict[str, list[tuple[str, str, int, int]]] = {
    "departments": [("id", "INTEGER", 0, 1), ("name", "TEXT", 0, 0)],
    "stations": [("id", "INTEGER", 0, 1), ("name", "TEXT", 0, 0)],
    "types": [("id", "INTEGER", 0, 1), ("name", "TEXT", 0, 0)],
    "accidents": [
        ("id", "INTEGER", 0, 1),
        ("accident_id", "TEXT", 0, 0),
        ("department_id", "INTEGER", 0, 0),
        ("station_id", "INTEGER", 0, 0),
        ("type_id", "INTEGER", 0, 0),
        ("date_and_time", "TEXT", 0, 0),
        ("longitude", "REAL", 0, 0),
        ("latitude", "REAL", 0, 0),
        ("participants", "TEXT", 0, 0),
        ("official_desc", "TEXT", 0, 0),
        ("year", "INTEGER", 0, 0),
    ],
    "dataset_meta": [("key", "TEXT", 0, 1), ("value", "TEXT", 1, 0)],
}
EXPECTED_INDEXES = {
    "idx_date": ["date_and_time"],
    "idx_dept": ["department_id"],
    "idx_station": ["station_id"],
    "idx_type": ["type_id"],
    "idx_orig_id": ["accident_id"],
}


@dataclass
class Check:
    number: str
    name: str
    expected: str
    actual: str
    ok: bool
    details: list[str] = field(default_factory=list)


def log(message: str) -> None:
    print(f"[verify] {message}", flush=True)


def connect_readonly(path: Path) -> sqlite3.Connection:
    return sqlite3.connect(f"file:{quote(str(path.resolve()))}?mode=ro", uri=True)


def scalar(connection: sqlite3.Connection, sql: str, params: Iterable[object] = ()) -> object:
    return connection.execute(sql, tuple(params)).fetchone()[0]


def extract_previous_db(previous_zip: Path, workdir: Path) -> Path:
    """Unpack the single top-level .db entry from the shipped archive."""
    if not previous_zip.is_file():
        raise FileNotFoundError(f"previous DB archive not found: {previous_zip}")
    with zipfile.ZipFile(previous_zip) as archive:
        members = [
            info
            for info in archive.infolist()
            if not info.is_dir()
            and not info.filename.startswith("__MACOSX/")
            and not info.filename.startswith("._")
        ]
        chosen = next((i for i in members if i.filename == "serbian_traffic.db"), None)
        if chosen is None:
            db_members = [i for i in members if i.filename.lower().endswith(".db")]
            if len(db_members) != 1:
                raise ValueError(
                    f"{previous_zip} must contain exactly one .db entry, found "
                    f"{[i.filename for i in members]}"
                )
            chosen = db_members[0]
        target = workdir / "previous-serbian_traffic.db"
        with archive.open(chosen) as source, target.open("wb") as out:
            while True:
                chunk = source.read(1 << 20)
                if not chunk:
                    break
                out.write(chunk)
    return target


# --- source-side normalisation (must mirror scripts/data/build_db.py) -------------------


def _text(value: object) -> str | None:
    if value is None:
        return None
    text = str(value).strip()
    if not text:
        return None
    return text.replace("\u2013", "-").replace("\u2014", "-")


def _coordinate(value: object) -> float | None:
    if value is None:
        return None
    text = str(value).strip().replace(",", ".")
    if not text:
        return None
    number = float(text)
    if abs(number) > 1000:
        divisions = 0
        while abs(number) >= 100 and divisions < MAX_COORD_DIVISIONS:
            number /= 10.0
            divisions += 1
    return number


def _accident_id(value: object) -> str:
    if isinstance(value, bool):
        raise ValueError(f"boolean accident id: {value!r}")
    if isinstance(value, int):
        return str(value)
    if isinstance(value, float) and value.is_integer():
        return str(int(value))
    text = str(value).strip()
    if not text:
        raise ValueError(f"empty accident id: {value!r}")
    return text


def _coordinate_in_range(value: object, bounds: tuple[float, float]) -> float | None:
    number = _coordinate(value)
    if number is None or not math.isfinite(number):
        return None
    return number if bounds[0] <= number <= bounds[1] else None


# --- checks ------------------------------------------------------------------------------


def check_rows(connection: sqlite3.Connection) -> Check:
    total = int(scalar(connection, "SELECT COUNT(*) FROM accidents"))
    unique = int(scalar(connection, "SELECT COUNT(DISTINCT accident_id) FROM accidents"))
    extra = total - unique
    ok = (total, unique, extra) == (
        EXPECTED_TOTAL_ROWS,
        EXPECTED_UNIQUE_IDS,
        EXPECTED_DUPLICATE_EXTRA_ROWS,
    )
    details: list[str] = []
    if not ok:
        details.append(
            f"expected {EXPECTED_TOTAL_ROWS:,} rows / {EXPECTED_UNIQUE_IDS:,} unique ids / "
            f"{EXPECTED_DUPLICATE_EXTRA_ROWS:,} extra rows; got "
            f"{total:,} / {unique:,} / {extra:,}"
        )
    return Check(
        "1",
        "rows / unique ids / extra",
        f"{EXPECTED_TOTAL_ROWS:,} / {EXPECTED_UNIQUE_IDS:,} / {EXPECTED_DUPLICATE_EXTRA_ROWS:,}",
        f"{total:,} / {unique:,} / {extra:,}",
        ok,
        details,
    )


def check_per_year(connection: sqlite3.Connection) -> Check:
    actual = {
        int(year): int(count)
        for year, count in connection.execute(
            "SELECT year, COUNT(*) FROM accidents GROUP BY year ORDER BY year"
        )
    }
    mismatches = {
        year: (expected, actual.get(year))
        for year, expected in sorted(EXPECTED_PER_YEAR.items())
        if actual.get(year) != expected
    }
    extra_years = sorted(set(actual) - set(EXPECTED_PER_YEAR))
    ok = not mismatches and not extra_years
    details = [
        f"{year}: expected {expected:,}, got {got:,}" for year, (expected, got) in mismatches.items()
    ]
    if extra_years:
        details.append(f"unexpected years present: {extra_years}")
    actual_text = (
        f"{len(actual)}/12 years exact"
        if ok
        else "; ".join(details[:4]) + (" ..." if len(details) > 4 else "")
    )
    return Check("2", "per-year counts", "12 pinned counts", actual_text, ok, details)


def check_lookups_and_schema(
    connection: sqlite3.Connection, previous: sqlite3.Connection | None, previous_error: str | None
) -> Check:
    details: list[str] = []
    departments = sorted(
        row[0] for row in connection.execute("SELECT name FROM departments")
    )
    if departments != EXPECTED_DEPARTMENTS:
        missing = sorted(set(EXPECTED_DEPARTMENTS) - set(departments))
        extra = sorted(set(departments) - set(EXPECTED_DEPARTMENTS))
        details.append(f"departments differ (missing {missing}, extra {extra})")

    station_names = sorted(row[0] for row in connection.execute("SELECT name FROM stations"))
    if len(station_names) != EXPECTED_STATION_COUNT:
        details.append(f"stations: expected {EXPECTED_STATION_COUNT}, got {len(station_names)}")
    if previous is not None:
        previous_stations = sorted(
            row[0] for row in previous.execute("SELECT name FROM stations")
        )
        if station_names != previous_stations:
            details.append(
                f"station names differ from shipped DB: missing "
                f"{sorted(set(previous_stations) - set(station_names))[:5]}, extra "
                f"{sorted(set(station_names) - set(previous_stations))[:5]}"
            )
    elif previous_error:
        details.append(f"cannot compare stations with shipped DB: {previous_error}")

    types = sorted(row[0] for row in connection.execute("SELECT name FROM types"))
    if types != sorted(EXPECTED_TYPES):
        details.append(f"types: expected {sorted(EXPECTED_TYPES)}, got {types}")

    # Schema compatibility: same tables, columns and indexes as the shipped app schema.
    tables = {
        row[0]
        for row in connection.execute("SELECT name FROM sqlite_master WHERE type = 'table'")
    }
    expected_tables = set(EXPECTED_TABLE_COLUMNS) | {"sqlite_sequence"}
    if tables != expected_tables:
        details.append(f"tables: expected {sorted(expected_tables)}, got {sorted(tables)}")
    for table, expected_columns in EXPECTED_TABLE_COLUMNS.items():
        actual_columns = [
            (row[1], (row[2] or "").upper(), int(row[3]), int(row[5]))
            for row in connection.execute(f"PRAGMA table_info({table})")
        ]
        if actual_columns != expected_columns:
            details.append(f"{table} columns: expected {expected_columns}, got {actual_columns}")
    indexes = {
        row[0]: [info[2] for info in connection.execute(f"PRAGMA index_info({row[0]})")]
        for row in connection.execute(
            "SELECT name FROM sqlite_master WHERE type = 'index' AND name NOT LIKE 'sqlite_autoindex%'"
        )
    }
    if indexes != EXPECTED_INDEXES:
        details.append(f"indexes: expected {EXPECTED_INDEXES}, got {indexes}")

    ok = not details
    actual_text = (
        f"{len(departments)} depts / {len(station_names)} stations / {len(types)} types, schema ok"
        if ok
        else "MISMATCH (see details)"
    )
    return Check("3", "lookup tables + schema", "27 / 162 / 3 + app schema", actual_text, ok, details)


def check_id_sets(connection: sqlite3.Connection, previous: sqlite3.Connection | None,
                  previous_error: str | None) -> Check:
    if previous is None:
        return Check(
            "4",
            "2015-2024 id sets vs shipped DB",
            "10/10 years identical",
            "cannot compare",
            False,
            [f"shipped DB unavailable: {previous_error}"],
        )
    details: list[str] = []
    ok_years = 0
    for year in range(2015, 2025):
        current = {
            row[0] for row in connection.execute(
                "SELECT accident_id FROM accidents WHERE year = ?", (year,)
            )
        }
        shipped = {
            row[0] for row in previous.execute(
                "SELECT accident_id FROM accidents WHERE year = ?", (year,)
            )
        }
        missing = shipped - current
        extra = current - shipped
        if missing or extra:
            details.append(
                f"{year}: {len(missing)} id(s) missing vs shipped, {len(extra)} extra; "
                f"e.g. missing {sorted(missing)[:3]}, extra {sorted(extra)[:3]}"
            )
        else:
            ok_years += 1
    ok = ok_years == 10
    return Check(
        "4",
        "2015-2024 id sets vs shipped DB",
        "10/10 years identical",
        f"{ok_years}/10 years identical" if ok else "differences found",
        ok,
        details,
    )


def check_meta(connection: sqlite3.Connection, manifest: dict) -> Check:
    try:
        meta = {
            str(key): str(value)
            for key, value in connection.execute("SELECT key, value FROM dataset_meta")
        }
    except sqlite3.Error as exc:
        return Check("5", "dataset_meta contract", "6 keys", "missing table", False, [str(exc)])

    details: list[str] = []
    for key, expected in EXPECTED_META.items():
        if key not in meta:
            details.append(f"missing meta key '{key}'")
        elif meta[key] != expected:
            details.append(f"{key}: expected {expected!r}, got {meta[key]!r}")
    if "built_at" not in meta:
        details.append("missing meta key 'built_at'")
    elif not BUILT_AT_PATTERN.match(meta["built_at"]):
        details.append(f"built_at is not ISO-8601 UTC: {meta['built_at']!r}")

    manifest_entries = {
        entry["file"]: (entry["sha1"], int(entry["rows"])) for entry in manifest["files"]
    }
    try:
        source_files = json.loads(meta.get("source_files", "null"))
    except json.JSONDecodeError:
        source_files = None
    if not isinstance(source_files, list) or len(source_files) != len(manifest_entries):
        details.append(
            f"source_files: expected JSON list of {len(manifest_entries)} entries, "
            f"got {meta.get('source_files', '')[:120]!r}"
        )
    else:
        seen: dict[str, tuple[str, int]] = {}
        for item in source_files:
            if not isinstance(item, dict) or {"file", "sha1", "rows"} - set(item):
                details.append(f"source_files entry has the wrong shape: {item!r}")
                continue
            seen[item["file"]] = (item["sha1"], int(item["rows"]))
        if seen != manifest_entries:
            details.append("source_files entries do not match sources.json (file/sha1/rows)")

    latest = scalar(connection, "SELECT MAX(date_and_time) FROM accidents")
    latest_text = str(latest or "")
    if not latest_text.startswith(EXPECTED_META["latest_date"]):
        details.append(f"MAX(date_and_time) = {latest_text!r}, expected {EXPECTED_META['latest_date']}")

    unexpected_keys = sorted(set(meta) - set(EXPECTED_META) - {"built_at", "source_files"})
    if unexpected_keys:
        details.append(f"extra meta keys (not fatal): {unexpected_keys}")

    ok = not details
    actual_text = (
        f"6/6 keys ok; max {latest_text}"
        if ok
        else "MISMATCH (see details)"
    )
    return Check("5", "dataset_meta contract", "6 pinned keys + max date", actual_text, ok, details)


def check_row_integrity(connection: sqlite3.Connection) -> Check:
    bad_ids = int(
        scalar(
            connection,
            "SELECT COUNT(*) FROM accidents WHERE accident_id IS NULL OR TRIM(accident_id) = ''",
        )
    )
    null_dates = int(
        scalar(
            connection,
            "SELECT COUNT(*) FROM accidents "
            "WHERE date_and_time IS NULL OR TRIM(date_and_time) = ''",
        )
    )

    unparsable = 0
    wrong_format = 0
    year_mismatch = 0
    samples: list[str] = []
    for date_value, year_value in connection.execute(
        "SELECT date_and_time, year FROM accidents"
    ):
        try:
            parsed = datetime.strptime(str(date_value), DATE_DB_FORMAT)
        except (TypeError, ValueError):
            unparsable += 1
            if len(samples) < 3:
                samples.append(f"unparsable date {date_value!r}")
            continue
        if parsed.strftime(DATE_DB_FORMAT) != date_value:
            wrong_format += 1
            if len(samples) < 3:
                samples.append(f"non-ISO date {date_value!r}")
        if parsed.year != year_value:
            year_mismatch += 1
            if len(samples) < 3:
                samples.append(f"year column {year_value} != date year {parsed.year} ({date_value})")

    dash_cells = int(
        scalar(
            connection,
            "SELECT COUNT(*) FROM accidents WHERE "
            "instr(participants, char(8211)) > 0 OR instr(participants, char(8212)) > 0 OR "
            "instr(official_desc, char(8211)) > 0 OR instr(official_desc, char(8212)) > 0",
        )
    )
    ok = not (bad_ids or null_dates or unparsable or wrong_format or year_mismatch or dash_cells)
    details = list(samples)
    if bad_ids:
        details.append(f"{bad_ids} rows have a NULL/empty accident_id")
    if null_dates:
        details.append(f"{null_dates} rows have a NULL/empty date_and_time")
    if unparsable:
        details.append(f"{unparsable} rows have an unparsable date")
    if wrong_format:
        details.append(f"{wrong_format} rows are not strict ISO 'YYYY-MM-DD HH:MM:SS'")
    if year_mismatch:
        details.append(f"{year_mismatch} rows have a year column that disagrees with the date")
    if dash_cells:
        details.append(f"{dash_cells} rows still contain an en/em dash")
    return Check(
        "6",
        "row integrity / text",
        "0 bad ids, dates, year mismatches, dashes",
        f"ids {bad_ids}, dates {null_dates}/{unparsable}, year {year_mismatch}, dashes {dash_cells}",
        ok,
        details,
    )


def haversine_km(lon1: float, lat1: float, lon2: float, lat2: float) -> float:
    phi1, phi2 = math.radians(lat1), math.radians(lat2)
    d_phi = phi2 - phi1
    d_lambda = math.radians(lon2 - lon1)
    a = math.sin(d_phi / 2) ** 2 + math.cos(phi1) * math.cos(phi2) * math.sin(d_lambda / 2) ** 2
    return 2 * EARTH_RADIUS_KM * math.asin(math.sqrt(a))


def check_coordinates(connection: sqlite3.Connection) -> Check:
    details: list[str] = []
    null_rows = connection.execute(
        "SELECT accident_id, year FROM accidents "
        "WHERE longitude IS NULL OR latitude IS NULL"
    ).fetchall()
    null_ids = {str(row[0]) for row in null_rows}
    lon_null = int(scalar(connection, "SELECT COUNT(*) FROM accidents WHERE longitude IS NULL"))
    lat_null = int(scalar(connection, "SELECT COUNT(*) FROM accidents WHERE latitude IS NULL"))
    if len(null_rows) != len(EXPECTED_NULL_COORDINATE_IDS):
        details.append(
            f"expected {len(EXPECTED_NULL_COORDINATE_IDS)} rows with a NULL coordinate, "
            f"got {len(null_rows)}: {sorted(null_ids)}"
        )
    if null_ids != EXPECTED_NULL_COORDINATE_IDS:
        details.append(
            f"NULL-coordinate ids differ: missing {sorted(EXPECTED_NULL_COORDINATE_IDS - null_ids)}, "
            f"extra {sorted(null_ids - EXPECTED_NULL_COORDINATE_IDS)}"
        )
    if any(int(row[1]) != 2024 for row in null_rows):
        details.append("a NULL coordinate is outside the 2024 file")

    out_of_bbox = int(
        scalar(
            connection,
            "SELECT COUNT(*) FROM accidents WHERE "
            "(longitude IS NOT NULL AND (longitude < ? OR longitude > ?)) OR "
            "(latitude IS NOT NULL AND (latitude < ? OR latitude > ?))",
            (LON_RANGE[0], LON_RANGE[1], LAT_RANGE[0], LAT_RANGE[1]),
        )
    )
    if out_of_bbox:
        details.append(f"{out_of_bbox} non-NULL coordinate(s) fall outside the Serbia bounding box")

    station_points: dict[int, list[tuple[float, float]]] = {}
    for station_id, longitude, latitude in connection.execute(
        "SELECT station_id, longitude, latitude FROM accidents "
        "WHERE year BETWEEN 2015 AND 2023 AND longitude IS NOT NULL AND latitude IS NOT NULL"
    ):
        station_points.setdefault(int(station_id), []).append((float(longitude), float(latitude)))
    medians = {
        station_id: (
            statistics.median(point[0] for point in points),
            statistics.median(point[1] for point in points),
        )
        for station_id, points in station_points.items()
    }

    rows_2024 = connection.execute(
        "SELECT station_id, longitude, latitude FROM accidents "
        "WHERE year = 2024 AND longitude IS NOT NULL AND latitude IS NOT NULL"
    ).fetchall()
    if len(rows_2024) != EXPECTED_2024_MAPPABLE_ROWS:
        details.append(
            f"2024 mappable rows: expected {EXPECTED_2024_MAPPABLE_ROWS:,}, got {len(rows_2024):,}"
        )
    distances: list[float] = []
    unvalidated = 0
    for station_id, longitude, latitude in rows_2024:
        median = medians.get(int(station_id))
        if median is None:
            unvalidated += 1
            continue
        distances.append(haversine_km(float(longitude), float(latitude), median[0], median[1]))
    distances.sort()
    if not distances:
        details.append("no 2024 rows could be validated against station medians")
        median_km = p90_km = pct_beyond = float("nan")
        beyond = 0
    else:
        median_km = statistics.median(distances)
        p90_km = distances[int(0.9 * (len(distances) - 1))]
        beyond = sum(1 for distance in distances if distance > 60.0)
        pct_beyond = 100.0 * beyond / len(distances)
    if unvalidated:
        details.append(f"{unvalidated} 2024 rows use a station without 2015-2023 history")
    if pct_beyond > MAX_PCT_BEYOND_60_KM:
        details.append(
            f"{pct_beyond:.3f}% of 2024 rows are more than 60 km from their station median "
            f"(limit {MAX_PCT_BEYOND_60_KM}%)"
        )

    ok = not details
    actual_text = (
        f"{len(null_rows)} NULL rows ({lon_null} lon/{lat_null} lat), {out_of_bbox} out of bbox, "
        f"med {median_km:.2f}/p90 {p90_km:.2f} km, {pct_beyond:.3f}% >60 km"
        if ok
        else "MISMATCH (see details)"
    )
    return Check(
        "7",
        "coordinates / 2024 repair",
        "4 NULL 2024 rows; 0 out of bbox; <=0.2% >60 km",
        actual_text,
        ok,
        details,
    )


def check_spot_rows(
    connection: sqlite3.Connection,
    sources_dir: Path,
    manifest: dict,
    sample_size: int,
    seed: int,
) -> Check:
    files = sorted(manifest["files"], key=lambda entry: (int(entry["year"]), str(entry["order"])))
    source_errors: list[str] = []
    for entry in files:
        try:
            verify_file(sources_dir / entry["file"], entry)
        except (OSError, ValueError) as exc:
            source_errors.append(str(exc))
    if source_errors:
        return Check(
            "8", "random xlsx spot-checks", "sources match pinned sha1 and byte size",
            "source fingerprint mismatch", False, source_errors,
        )
    rng = random.Random(seed)
    per_file = [sample_size // len(files)] * len(files)
    for index in rng.sample(range(len(files)), sample_size - sum(per_file)):
        per_file[index] += 1

    sampled: list[tuple[dict, list[int]]] = []
    for entry, count in zip(files, per_file):
        row_count = int(entry["rows"])
        sampled.append((entry, sorted(rng.sample(range(row_count), count))))

    details: list[str] = []
    checked = 0
    failures = 0
    for entry, row_indexes in sampled:
        path = sources_dir / entry["file"]
        if not path.is_file():
            failures += len(row_indexes)
            checked += len(row_indexes)
            details.append(f"{entry['file']}: missing source file {path}")
            continue
        workbook = load_workbook(path, read_only=True, data_only=True)
        try:
            sheet = workbook[workbook.sheetnames[0]]
            wanted = set(row_indexes)
            rows: dict[int, tuple] = {}
            for index, row in enumerate(
                sheet.iter_rows(min_row=1, max_col=9, values_only=True)
            ):
                if index in wanted:
                    rows[index] = row
                    if len(rows) == len(wanted):
                        break
            for index in row_indexes:
                checked += 1
                where = f"{entry['file']} row {index + 1}"
                if index not in rows:
                    failures += 1
                    details.append(f"{where}: could not re-read the source row")
                    continue
                raw = rows[index]
                try:
                    expected_id = _accident_id(raw[0])
                    parsed = datetime.strptime(str(raw[3]).strip(), DATE_INPUT_FORMAT)
                    expected = {
                        "date_and_time": parsed.strftime(DATE_DB_FORMAT),
                        "department": _text(raw[1]),
                        "station": _text(raw[2]),
                        "type": _text(raw[6]),
                        "longitude": _coordinate_in_range(raw[4], LON_RANGE),
                        "latitude": _coordinate_in_range(raw[5], LAT_RANGE),
                        "participants": _text(raw[7]),
                        "official_desc": _text(raw[8]),
                    }
                except (TypeError, ValueError) as exc:
                    failures += 1
                    details.append(f"{where}: cannot normalise source row: {exc}")
                    continue

                candidates = connection.execute(
                    "SELECT a.accident_id, a.date_and_time, d.name, s.name, t.name, "
                    "a.longitude, a.latitude, a.participants, a.official_desc "
                    "FROM accidents a "
                    "JOIN departments d ON a.department_id = d.id "
                    "JOIN stations s ON a.station_id = s.id "
                    "JOIN types t ON a.type_id = t.id "
                    "WHERE a.accident_id = ? AND a.date_and_time = ?",
                    (expected_id, expected["date_and_time"]),
                ).fetchall()

                if not any(_row_matches(candidate, expected) for candidate in candidates):
                    failures += 1
                    if len(details) < 8:
                        details.append(
                            f"{where}: no DB row matches id={expected_id} date={expected['date_and_time']} "
                            f"({len(candidates)} candidate(s); expected {expected})"
                        )
        finally:
            workbook.close()

    ok = failures == 0 and checked == sample_size
    actual_text = f"{checked - failures}/{checked} full rows matched" if ok else f"{failures}/{checked} mismatched"
    if checked != sample_size:
        details.append(f"expected {sample_size} spot-checks, performed {checked}")
    return Check(
        "8",
        "random xlsx spot-checks",
        f"{sample_size} rows, every file, seed {seed}",
        actual_text,
        ok,
        details,
    )


def _row_matches(candidate: tuple, expected: dict[str, object]) -> bool:
    """Compare one DB row (joined names) with the normalised source row."""
    accident_id, date_and_time, department, station, accident_type, longitude, latitude, participants, description = candidate
    if date_and_time != expected["date_and_time"]:
        return False
    if department != expected["department"] or station != expected["station"]:
        return False
    if accident_type != expected["type"]:
        return False
    for actual, wanted in (
        (longitude, expected["longitude"]),
        (latitude, expected["latitude"]),
    ):
        if wanted is None:
            if actual is not None:
                return False
        elif actual is None or abs(float(actual) - float(wanted)) > 1e-4:
            return False
    if participants != expected["participants"]:
        return False
    if description != expected["official_desc"]:
        return False
    return True


def check_integrity(connection: sqlite3.Connection) -> Check:
    result = str(connection.execute("PRAGMA integrity_check").fetchone()[0])
    return Check(
        "9",
        "PRAGMA integrity_check",
        "ok",
        result,
        result == "ok",
        [] if result == "ok" else [f"integrity_check returned {result!r}"],
    )


# --- reporting ---------------------------------------------------------------------------


def check_dart_version(manifest: dict) -> Check:
    """Guards the app/bundle pairing: a mismatch means updates keep the old DB."""
    expected = str(manifest.get("dataset_version", ""))
    try:
        text = DEFAULT_DART_VERSION_FILE.read_text(encoding="utf-8")
    except OSError as exc:
        return Check(
            "10",
            "Dart asset version",
            f"kAssetDataVersion == {expected}",
            f"cannot read {DEFAULT_DART_VERSION_FILE}",
            False,
            [str(exc)],
        )
    match = re.search(r"kAssetDataVersion\s*=\s*'([^']+)'", text)
    actual = match.group(1) if match else None
    details: list[str] = []
    if actual is None:
        details.append(
            f"kAssetDataVersion constant not found in {DEFAULT_DART_VERSION_FILE.name}"
        )
    elif actual != expected:
        details.append(
            f"kAssetDataVersion is {actual!r}, bundle dataset_version is {expected!r}"
        )
    return Check(
        "10",
        "Dart asset version",
        f"kAssetDataVersion == {expected}",
        actual or "missing",
        not details,
        details,
    )


def print_table(checks: list[Check]) -> None:
    headers = ("CHECK", "EXPECTED", "ACTUAL", "RESULT")
    rows = [
        (f"{check.number}. {check.name}", check.expected, check.actual,
         "PASS" if check.ok else "FAIL")
        for check in checks
    ]
    widths = [len(header) for header in headers]
    for row in rows:
        for index, value in enumerate(row):
            widths[index] = max(widths[index], len(value))
    widths = [min(width, 92) for width in widths]

    def render(values: tuple[str, ...]) -> str:
        cells = [value if len(value) <= width else value[: width - 1] + "…"
                 for value, width in zip(values, widths)]
        return "  ".join(cell.ljust(width) for cell, width in zip(cells, widths)).rstrip()

    print()
    print(render(headers))
    print("  ".join("-" * width for width in widths))
    for row in rows:
        print(render(row))


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Machine-verify a rebuilt serbian_traffic.db against pinned expectations.",
        epilog=(
            "Example: python3 scripts/data/verify_db.py "
            "--db build/data/serbian_traffic.db --sources-dir build/data/sources\n"
            "Exit code 0 means every check passed; 1 means at least one did not."
        ),
    )
    parser.add_argument("--db", type=Path, required=True, help="the rebuilt SQLite database")
    parser.add_argument(
        "--previous-zip",
        type=Path,
        default=DEFAULT_PREVIOUS_ZIP,
        help=f"shipped DB archive to compare id sets with (default: {DEFAULT_PREVIOUS_ZIP})",
    )
    parser.add_argument(
        "--sources-dir",
        type=Path,
        required=True,
        help="directory with the xlsx files used for the build (for spot-checks)",
    )
    parser.add_argument(
        "--manifest",
        type=Path,
        default=DEFAULT_MANIFEST,
        help=f"path to sources.json (default: {DEFAULT_MANIFEST})",
    )
    parser.add_argument(
        "--sample-size",
        type=int,
        default=50,
        help="number of xlsx rows to spot-check (default: 50)",
    )
    parser.add_argument(
        "--seed",
        type=int,
        default=20261130,
        help="random seed for the spot-checks (default: 20261130)",
    )
    args = parser.parse_args(argv)

    database = args.db.expanduser().resolve()
    if not database.is_file():
        print(f"[verify] ERROR: database not found: {database}", file=sys.stderr, flush=True)
        return 1
    try:
        manifest = json.loads(args.manifest.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        print(f"[verify] ERROR: cannot read manifest {args.manifest}: {exc}", file=sys.stderr, flush=True)
        return 1
    sources_dir = args.sources_dir.expanduser().resolve()

    log(f"db: {database} ({database.stat().st_size:,} bytes)")
    log(f"manifest: {args.manifest} (dataset {manifest.get('dataset_version')})")
    log(f"sources: {sources_dir}")

    with tempfile.TemporaryDirectory(prefix="verify-previous-") as workdir:
        previous: sqlite3.Connection | None = None
        previous_error: str | None = None
        try:
            previous_db = extract_previous_db(args.previous_zip.expanduser().resolve(), Path(workdir))
            previous = connect_readonly(previous_db)
            log(f"shipped DB: {args.previous_zip} (extracted for id-set comparison)")
        except Exception as exc:  # noqa: BLE001 - report and keep verifying the rest
            previous_error = str(exc)
            log(f"WARNING: shipped DB unavailable: {previous_error}")

        try:
            connection = connect_readonly(database)
        except sqlite3.Error as exc:
            print(f"[verify] ERROR: cannot open {database}: {exc}", file=sys.stderr, flush=True)
            return 1

        checks: list[Check] = []
        runners = [
            ("1", lambda: check_rows(connection)),
            ("2", lambda: check_per_year(connection)),
            ("3", lambda: check_lookups_and_schema(connection, previous, previous_error)),
            ("4", lambda: check_id_sets(connection, previous, previous_error)),
            ("5", lambda: check_meta(connection, manifest)),
            ("6", lambda: check_row_integrity(connection)),
            ("7", lambda: check_coordinates(connection)),
            ("8", lambda: check_spot_rows(connection, sources_dir, manifest, args.sample_size, args.seed)),
            ("9", lambda: check_integrity(connection)),
            ("10", lambda: check_dart_version(manifest)),
        ]
        for number, runner in runners:
            try:
                checks.append(runner())
            except Exception as exc:  # noqa: BLE001 - one failed check must not hide the others
                checks.append(
                    Check(number, "check crashed", "a result", f"{type(exc).__name__}: {exc}", False,
                          [f"unexpected error: {exc!r}"])
                )
            log(f"check {number}: {'PASS' if checks[-1].ok else 'FAIL'} - {checks[-1].name}")
        connection.close()
        if previous is not None:
            previous.close()

        print_table(checks)
        failures = [check for check in checks if not check.ok]
        if failures:
            print()
            print("FAILURE DETAILS")
            for check in failures:
                print(f"  {check.number}. {check.name}: {check.expected}")
                for detail in check.details:
                    print(f"     - {detail}")
            print()
            print(f"[verify] FAILED: {len(failures)}/{len(checks)} checks did not pass")
            return 1

        print()
        print(f"[verify] OK: all {len(checks)} checks passed")
        return 0


if __name__ == "__main__":
    sys.exit(main())
