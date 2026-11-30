# Refreshing the bundled accident database

The app ships a read-only SQLite database in `assets/db/serbian_traffic.db.zip`. It is built
from the 12 official MUP xlsx resources on
[data.gov.rs](https://data.gov.rs/sr/datasets/podatsi-o-saobratshajnim-nezgodama-po-politsijskim-upravama-i-opshtinama/)
(dataset `5ccbf4597de2722e5424fe97`). This document is the recurring recipe: fetch → build →
verify → zip. It also records the schema/meta contract and the one-off 2024 coordinate repair.

Everything here was executed end-to-end on 2026-11-30 for the `2026-11` bundle
(2015-01-01 → 2026-10-31, 378,795 rows).

---

## 1. Files

| Path | Tracked | Purpose |
|---|---|---|
| `scripts/data/sources.json` | yes | Pinned manifest: dataset metadata and, per resource, URL, local file name, sha1, byte size, rows, coverage. |
| `scripts/data/fetch.py` | yes | Downloads the manifest into a work dir, re-verifying sha1 and size; skips files already correct. |
| `scripts/data/build_db.py` | yes | Parses the xlsx files and writes the SQLite DB (schema, indexes, `dataset_meta`). |
| `scripts/data/verify_db.py` | yes | Machine checks a build against pinned expectations, the previously shipped DB and a seeded xlsx spot-check. Exits non-zero on any mismatch. |
| `docs/data-update.md` | yes | This document. |
| `build/data/sources/` | no (gitignored) | Downloaded xlsx files. |
| `build/data/serbian_traffic.db` | no | Built, unzipped database. |
| `build/data/serbian_traffic.db.zip` | no | Built asset; the lead copies it to `assets/db/serbian_traffic.db.zip`. |
| `build/data/logs/` | no | Command logs from the last build. |

`/build/` is already in `.gitignore`, so downloads, the 94 MB DB and the zip never enter git.

Python: 3.9+ with `openpyxl` (this build used 3.12.14 / openpyxl 3.1.5; no pandas needed).
The runtime used for the recorded build was
`/Users/milanrusimov/.dsh/dsh-runtimes/dsh-primary-runtime/dependencies/python/bin/python3`.

---

## 2. Full rebuild (one shot)

From the repo root:

```bash
PY=/Users/milanrusimov/.dsh/dsh-runtimes/dsh-primary-runtime/dependencies/python/bin/python3
mkdir -p build/data/logs

# 1. download and sha1-verify the 12 xlsx files (~23 MB, 24,034,304 bytes on disk)
$PY scripts/data/fetch.py --dest build/data/sources 2>&1 | tee build/data/logs/fetch.log

# 2. build the database (~16 s)
$PY scripts/data/build_db.py \
    --sources-dir build/data/sources \
    --out build/data/serbian_traffic.db 2>&1 | tee build/data/logs/build.log

# 3. verify every pinned expectation (~16 s). Non-zero exit means do not ship.
$PY scripts/data/verify_db.py \
    --db build/data/serbian_traffic.db \
    --sources-dir build/data/sources 2>&1 | tee build/data/logs/verify.log

# 4. zip with a flat entry (the app rejects entries containing '/')
cd build/data && zip -X -9 serbian_traffic.db.zip serbian_traffic.db
unzip -Z1 serbian_traffic.db.zip        # must print exactly: serbian_traffic.db
cd -
```

The lead then reviews the output and copies `build/data/serbian_traffic.db.zip` to
`assets/db/serbian_traffic.db.zip`. Nothing in this pipeline touches `assets/`, `lib/`,
`test/`, `pubspec.yaml` or git history.

Builds are reproducible: pinning the timestamp makes the DB byte-identical.

```bash
$PY scripts/data/build_db.py --sources-dir build/data/sources \
    --out build/data/serbian_traffic.db --built-at 2026-11-30T11:07:22Z
```

Re-running `fetch.py` is cheap — files whose sha1 already matches are skipped.

---

## 3. Pinned expectations for the 2026-11 build

`verify_db.py` hard-codes these numbers (this is the regression guard); the build is only
accepted when the table below matches. It runs 10 checks; check 10 compares
`kAssetDataVersion` with the bundle's `dataset_version`.

| Fixture | Value |
|---|---|
| Total `accidents` rows | **378,795** |
| Unique `accident_id` | **376,408** |
| Extra rows sharing an id (legitimate) | **2,387** |
| Per year | 2015 **6,763**; 2016 **36,165**; 2017 **36,672**; 2018 **35,993**; 2019 **35,956**; 2020 **30,891**; 2021 **34,751**; 2022 **33,399**; 2023 **32,974**; 2024 **32,330**; 2025 **33,415**; 2026 **29,486** |
| Coverage | 2015-01-01 → 2026-10-31 (last row `2026-10-31 23:55:00`) |
| Lookup tables | 27 departments, 162 stations, 3 types (`Sa mat.stetom`, `Sa povredjenim`, `Sa poginulim`) |
| 2024 coordinates | 32,326 repaired rows; **4 rows with a NULL coordinate** (ids 1461279, 1502573, 1487587, 1497334) |
| 2015–2024 id sets | identical to the 2026-01 shipped DB |
| DB size | 94,425,088 bytes (90.1 MiB) |
| Zip size | 20,212,798 bytes (19.3 MiB), one flat entry |
| sha256 (zip) | `a1a27ae15295fa4981b2858ffd084062b8da6e35964560a5d9bd657d6cae147b` |
| sha256 (`serbian_traffic.db`) | `79cff2f01f865953af766420ed695255702d26d0a7057d941fb837d0b9d76185` |
| `dataset_meta.built_at` of this artifact | `2026-11-30T11:07:22Z` |

Timings on this machine: fetch ≈ 3 s cold (~24 MB from data.gov.rs; instant when cached), build ≈ 16 s,
verify ≈ 16 s (it re-reads every xlsx for spot-checks), `zip -9` ≈ 15 s.

---

## 4. Updating when the dataset publishes next month

The dataset refreshes around the 25th with a new **rolling current-year file**; the 10 older
annual files normally stay unchanged. When 2026 closes, the rolling file is replaced by an
annual 2026 file (as happened with `nez-opendata-2025-20260125.xlsx`).

1. Open the dataset page and read the new resource's row in the resource table: **URL**
   (contains a new `YYYYMMDD-HHMMSS/` directory), file name, **sha1**, size, and publication
   (`dateModified`). The page's JSON-LD (`<script id="json_ld">`) also carries `contentUrl`,
   `contentSize` and `dateModified` for every resource.
2. Update `scripts/data/sources.json`:
   - replace the rolling entry (`order` `"12"`, `year` 2026) or add the next year's entry;
     set `file` (e.g. `rolling-2027.xlsx`), `url`, `sha1`, `bytes`, `rows`, `coverage`
     (`first_date`/`last_date`), `resource_title`, `page_created`/`page_modified`;
   - bump `dataset_version` (publication month, e.g. `2026-12`), `dataset.date_modified`,
     `dataset.manifest_verified`;
   - update `expected.latest_date`, `expected.row_count` and `expected.per_year`.
   `build_db.py` aborts if any downloaded file's sha1/size/rows/coverage differs from the
   manifest, so a stale manifest cannot silently ship wrong data.
3. Update the pinned constants in `scripts/data/verify_db.py` to the new numbers
   (`EXPECTED_TOTAL_ROWS`, `EXPECTED_UNIQUE_IDS`, `EXPECTED_DUPLICATE_EXTRA_ROWS`,
   `EXPECTED_PER_YEAR`, `EXPECTED_META`). Recompute the unique/duplicate counts with:
   `sqlite3 build/data/serbian_traffic.db "SELECT COUNT(*), COUNT(DISTINCT accident_id) FROM accidents;"`
   after a first build.
4. Run the four commands from §2. Fix data, not checks: do not loosen a failing check to make
   it pass.
5. Update the fixture table and hashes in §3, then hand the zip to the lead.
6. App side: set `kAssetDataVersion` in `lib/core/services/dataset_version.dart` to the new
   `dataset_version`. `verify_db.py` check 10 fails when the two disagree, so run step 3 after
   the bump. The About screen and the partial-year logic read `dataset_meta` at runtime.

Gotcha when a year's file is re-issued: check 4 compares the 2015–2024 `accident_id` sets with
the **currently shipped** DB. If MUP ever revises an older annual file, check 4 lists the exact
added/removed ids. Review them, and only then re-pin the expectations (and note it in
`JOURNAL.md`). The 2025 annual file is already used here, which is why 2025 is 33,415 rows
instead of the old rolling file's 30,375.

---

## 5. `dataset_meta` contract

`accidents`, `departments`, `stations`, `types` and the five indexes are unchanged from the
2026-01 bundle, so the current app schema still works. The only addition is:

```sql
CREATE TABLE dataset_meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);
```

| key | value format | 2026-11 value |
|---|---|---|
| `dataset_version` | `YYYY-MM` publication month | `2026-11` |
| `first_date` | `YYYY-MM-DD` | `2015-01-01` |
| `latest_date` | `YYYY-MM-DD` | `2026-10-31` |
| `row_count` | decimal string | `378795` |
| `built_at` | ISO-8601 UTC, second precision | `2026-11-30T11:07:22Z` |
| `source_files` | JSON array of `{"file", "sha1", "rows"}`, chronological | 12 entries |

The app reads `dataset_version` after extraction and re-extracts when it differs from
`kAssetDataVersion`; without that check `DatabaseService` keeps the old extracted DB forever,
so an app update would not deliver new data. The About screen / roster of years should read
`latest_date` and `row_count` from this table rather than hard-coding them.

Lookup-table ids are **not** part of the contract: they are assigned in first-seen order in
chronological file order (2015 first), whereas the old bundle happened to insert the rolling
2025 file first. The app joins by id and lists departments `ORDER BY name`, so lookups are
unaffected; only the numeric ids differ from the old bundle.

---

## 6. The 2024 coordinate repair

The official `year-2024.xlsx` stores coordinates as integers with the decimal point stripped
or rescaled inconsistently: `20358773` means `20.358773`, `446010017` means `44.6010017`,
`448099` means `44.8099`. The 2026-01 bundle copied them verbatim, so 32,328 of 32,330 rows
for 2024 were plotted outside Serbia (longitudes up to 2.1e15) and the 2024 map showed ~2 dots.

`build_db.py` applies this deterministic rule to every coordinate cell of every year (a no-op
for clean years):

1. Coerce to float (strip whitespace, comma decimal separator accepted).
2. If `abs(value) > 1000`, divide by 10 until `abs(value) < 100`, at most 12 divisions.
3. Keep the longitude only if it is in **17.5–23.5** and the latitude only if it is in
   **41.5–46.5**; otherwise store `NULL` for that coordinate.
4. Never clip a value that is already in range (e.g. the 7 legitimate southern rows at
   41.87–41.99 are kept).

Result for 2024: 32,326 of 32,330 rows recover (64,637 rescaled cells) and 4 rows have at
least one unrecoverable coordinate — ids `1461279`, `1502573`, `1487587`, `1497334`. Two rows
keep the one coordinate that *does* rescale into range (`1461279` lat 44.803348, `1502573` lat
44.775292, `1497334` lon 19.7500096); both coordinates are `NULL` only for `1487587`. `NULL`
coordinates simply do not render on the map, and the checks below confirm they are the only
such rows in the whole DB.

Validation in `verify_db.py` (check 7): each repaired 2024 point is compared with the median
coordinate of its police station from 2015–2023.

| Metric | Result |
|---|---|
| Rows validated | 32,326 (all 2024 rows with both coordinates) |
| Median distance to station median | **2.08 km** |
| p90 | **10.04 km** |
| p99 | 21.06 km |
| Rows >60 km away | 25 (**0.077 %**, limit 0.2 %); max 333 km |

The ~25 far rows are source oddities that no deterministic rule can improve; they are kept,
not nulled. Two 2024 rows (`19.0, 45.0` and `19.0, 44.0`) are inside the bounding box but are
almost certainly filler coordinates in the source; they pass the rule and are kept. This
heuristic is documented here so a future refresh does not "re-fix" it differently.

---

## 7. Source format quirks the pipeline relies on

- Exactly one sheet per file; **no header row**, **9 positional columns**:
  `id | department | station | dd.mm.yyyy,HH:MM | X=longitude | Y=latitude | type |
  participants | official description`. `ws.max_row` equals the data-row count.
- Sheet names drift (`NEZ_OPENDATA_2015` → `NEZ_OPENDATA_2025_20260125` →
  `NEZ_OPENDATA_202611_20261125`): the build always selects `wb.sheetnames[0]`, never by name.
- Dates are always text, never Excel datetimes. An unparsable date aborts the build.
- Coordinate cell types vary (`str` in 2015–2018/2021–2023/2025, `float` in 2019/2020/2026,
  `int` in 2024); one tolerant coercion handles all of them.
- `accident_id` legitimately repeats (2,387 extra rows in this build, e.g. 5 rows for
  `1565231`): the same accident appears once per collision scenario. Nothing is deduplicated
  and `accident_id` has no UNIQUE constraint.
- Text normalisation: trim, en dash `–` / em dash `—` → ASCII `-`, empty → `NULL` (the source
  has ~377k cells with dashes; the DB has 0 after normalisation).
- The current-year file is the rolling one (`nez-opendata-202611-20261125.xlsx` covers
  2026-01-01 → 2026-10-31). Do not use a stale rolling file for a completed year.
- 2015 is a partial year in the publisher's own data (6,763 rows) — that is expected and
  pinned.

---

## 8. Failure modes

| Symptom | Meaning / fix |
|---|---|
| `fetch.py` sha1 mismatch | The publisher changed or replaced a file. Re-read the dataset page and pin the new sha1 deliberately; never bypass the check. |
| `build_db.py` "sheet has N rows, manifest pins M" | The resource was revised; update `rows` (and expected totals) in `sources.json`. |
| `build_db.py` "cannot parse date" | Source format drifted; stop and inspect the xlsx, do not guess. |
| `verify_db.py` check 3 station mismatch | A department/station name changed upstream; inspect, update pinned names, note it in `JOURNAL.md`. |
| `verify_db.py` check 4 id-set diff | An older annual file was revised. Review the ids before re-pinning (see §4). |
| `verify_db.py` check 7 >0.2 % >60 km | The coordinate repair or the 2024 file changed; do not loosen the limit. |
| `verify_db.py` check 8 spot-check failure | Build and source disagree (normalisation, ordering or coordinate repair); investigate the row detail printed. |
| Zip has `__MACOSX/` or a directory entry | Recreate it with `cd build/data && zip -X -9 ...`; the app rejects entries containing `/`. |

`verify_db.py` also compares the rebuilt schema (tables, columns incl. NOT NULL/PK flags,
index columns) with the expected app schema, so a drifting `CREATE TABLE` is caught before it
reaches the app.
