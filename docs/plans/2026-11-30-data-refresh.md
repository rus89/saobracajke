# Data refresh — November 2026

**Status:** implemented 2026-11-30 on branch `data-refresh-2026-11` — data rebuilt and verified,
app-side version check and partial-year handling in place, version bumped to `1.3.0+7`. Remaining:
Play Store rollout (internal testing, then production) and on-device upgrade verification.

**Decisions taken (all as recommended in §8):** full 2015 → 2026-10-31 bundle; repair the 2024
coordinates (NULL the 4 unrecoverable); bundled Play update with the data-version check;
dashboard defaults to 2025 with 2026 selectable and labelled "delimično", with same-period
deltas; release as `1.3.0+7` (internal testing, then production); pipeline lives in
`scripts/data/` in this repo.

This plan answers "update this project with new and relevant data": where the shipped data
comes from, what changed at the source, exactly what a rebuild involves, and what the app has
to do so that users actually receive it.

---

## 1. Summary

| | Shipped bundle | Source today (2026-11-25) |
|---|---|---|
| Coverage | 2015-01-01 → **2025-11-30** | 2015-01-01 → **2026-10-31** |
| Accidents | **346,269** | **378,795** (+32,526 / +9.4 %) |
| Departments / stations / types | 27 / 162 / 3 | 27 / 162 / 3 |
| DB / asset size | 86.1 MB / 18.4 MB zip | ≈ 94 MB / ≈ 20 MB zip |
| Last rebuilt | on/around 2026-01-22 | dataset refreshes **monthly** |

A rebuild is worth doing for three reasons:

1. **~11 months of new records** — December 2025 (2,868 rows) plus January–October 2026
   (29,486 rows), and 172 late-reported 2025 rows the old bundle never got.
2. **The 2024 map is broken in the shipped app** — the official 2024 xlsx has its coordinates
   stored as decimal-point-stripped integers (`20358773` meaning `20.358773`). The old build
   copied them verbatim: 32,328 of 32,330 2024 rows are outside the country, so the map for
   2024 shows 2 dots. This rebuild can repair 99.99 % of them (§4.3).
3. **Future updates are cheap** — 10 of the 11 annual files are unchanged since the last build.
   Only the 2025 and 2026 files add rows.

What a rebuild cannot do by itself: reach **existing installs**. `DatabaseService` extracts the
zip only when no DB file exists, so an app update with a new zip would keep serving the old DB.
A data-version check is required (§5.2).

---

## 2. Provenance — how the current bundle was produced

The bundle is not built from this repo. It came from a sibling folder:

```
~/Documents/Projects/Flutter/data/saobracajke/
  excel/          11 source xlsx (rolling-2025 + annual 2016–2024 + 2015)
  raw_data/       11 headerless CSV files, saved from Excel
  convert_data.py pandas ETL: 9 positional columns → SQLite, indexes, VACUUM
  serbian_traffic.db(.zip)
```

Pipeline, reconstructed from that folder:

1. Download the xlsx resources from data.gov.rs by hand.
2. Open each in Excel/Calc and **Save As CSV** (semicolon separated, `dd.mm.yyyy,HH:MM`
   timestamps, comma decimal separators).
3. Put the CSVs in `raw_data/` with numeric prefixes.
4. Run `python convert_data.py` → `serbian_traffic_final.db`.
5. Zip the DB, copy to `assets/db/serbian_traffic.db.zip`.

Verified against the shipped DB: it is a **pure concatenation** of those 11 CSVs — row counts
match 1:1 (346,269), no filtering, no de-duplication, no schema drift. Because the build used
the *rolling* 2025 file (`nez-opendata-202512`, data to 2025-11-30) instead of the annual 2025
file, the shipped 2025 is missing December and 172 later-reported rows.

Consequences to fix in the new pipeline: manual Excel step, no pinned inputs/checksums, no
verification, no data version marker, and the 2024 coordinate bug went unnoticed.

---

## 3. Source vs shipped bundle, by year

Source: https://data.gov.rs/sr/datasets/podatsi-o-saobratshajnim-nezgodama-po-politsijskim-upravama-i-opshtinama/
(dataset id `5ccbf4597de2722e5424fe97`, 12 xlsx resources, all fetched and hashed for this plan).

| Year | Shipped DB | Source file | Δ |
|---:|---:|---:|---:|
| 2015 | 6,763 | 6,763 | 0 |
| 2016 | 36,165 | 36,165 | 0 |
| 2017 | 36,672 | 36,672 | 0 |
| 2018 | 35,993 | 35,993 | 0 |
| 2019 | 35,956 | 35,956 | 0 |
| 2020 | 30,891 | 30,891 | 0 |
| 2021 | 34,751 | 34,751 | 0 |
| 2022 | 33,399 | 33,399 | 0 |
| 2023 | 32,974 | 32,974 | 0 |
| 2024 | 32,330 | 32,330 | 0 (coordinates corrupt, see §4.3) |
| 2025 | 30,375 | **33,415** | **+3,040** (2,868 Dec + 172 revised) |
| 2026 | — | **29,486** (Jan–Oct) | **+29,486** |
| **Total** | **346,269** | **378,795** | **+32,526** |

Merged set has **376,408 unique accident ids**; 2,387 extra rows share an id legitimately (§4.4).

Input manifest (sha1 verified against the values published on the dataset page):

| File | Bytes | sha1 |
|---|---:|---|
| `nez-opendata-202611-20261125.xlsx` (2026, Jan–Oct) | 1,872,322 | `f79dc833e220fcd57716c2f91deefa36e12b0cef` |
| `nez-opendata-2025-20260125.xlsx` | 2,147,424 | `b41933524fca26ada9cd89116c98819259b7dbef` |
| `nez-opendata-2024-20250125.xlsx` | 1,986,469 | `ec918369a320083b7731175681b3c746d79f559b` |
| `nez-opendata-2023-20240125.xlsx` | 2,114,555 | `8c71a5e6b5baa23e59f6a81c82877c2d9a47a475` |
| `nez-opendata-2022-20230125.xlsx` | 2,140,048 | `0e2012fe4f12d880b33b368675b5902c112fd64f` |
| `nez-opendata-2021-20220125.xlsx` | 2,219,340 | `f93f482733456ca6b9c1e2353e3842aae97b8a61` |
| `nez-opendata-2020-20210125.xlsx` | 1,950,762 | `a789fc954f701637a417070cc4836cd006334a4f` |
| `nez-opendata-2019-20200125.xlsx` | 2,261,307 | `37f7ab7b49b9a495ff368ce67ae7abbbe97a6a98` |
| `nez-opendata-2018.xlsx` | 2,285,036 | `44021bdec1c5c191921ed28b53f17b344741e354` |
| `nez-opendata-2017.xlsx` | 2,319,735 | `2837261f8cca1890d4b7811b48f5c80f666b86fa` |
| `nez-opendata-2016.xlsx` | 2,285,351 | `339fd72ea44404fa0315a51bad6179ca189e1120` |
| `nez-opendata-2015.xlsx` | 451,955 | `edb9195cd9ecaabc0733d8cb1b92afeba8a99d1b` |

---

## 4. Findings the rebuild must respect

### 4.1 No header rows, positional columns
All 12 files: exactly 1 sheet, 9 columns, **no header row**, no title/metadata rows
(`ws.max_row` equals the data-row count). Columns are purely positional:

| # | Source column | Target |
|---|---|---|
| 1 | accident id (int) | `accidents.accident_id` TEXT |
| 2 | police department (`BEOGRAD`…) | `departments.name` → `department_id` |
| 3 | municipality / station (`BARAJEVO`…) | `stations.name` → `station_id` |
| 4 | `dd.mm.yyyy,HH:MM` text | `accidents.date_and_time` `YYYY-MM-DD HH:MM:SS` |
| 5 | X → **longitude** (float) | `accidents.longitude` |
| 6 | Y → **latitude** (float) | `accidents.latitude` |
| 7 | type (3 strings) | `types.name` → `type_id` |
| 8 | participants (5 strings) | `accidents.participants` |
| 9 | official description | `accidents.official_desc` |

Nothing is dropped, no new columns — **the app schema does not need to change**.
Sheet names drift (`NEZ_OPENDATA_2015` → `NEZ_OPENDATA_2025_20260125` →
`NEZ_OPENDATA_202611_20261125`): select `wb.sheetnames[0]`, never by name.

### 4.2 Cell types vary by year
Dates are always text (`dd.mm.yyyy,HH:MM`, never Excel datetimes). Coordinates are
`float` in 2019/2020/2026 files, `str` in the rest — and `int` in 2024 (see below). Parse with a
single tolerant coercion: strip, replace `,` with `.`, float, reject non-numeric.

### 4.3 2024 coordinates are corrupt in the official file
The official 2024 xlsx stores coordinates as integers with the decimal point stripped or
re-scaled inconsistently: `20358773` → `20.358773`, `204688932` → `20.4688932`,
`446010017` → `44.6010017`, `448099` → `44.8099`, `204296` → `20.4296`. The shipped DB copied
them raw, so today **32,328 / 32,330 rows of 2024 are outside Serbia** (lon up to 2.1e15,
lat up to 4.5e18) and the 2024 map renders ~2 dots.

Repair rule: divide by 10 until the value falls in range (lon 18–23.5, lat 41.5–46.5).
Validation done for this plan:

- 32,326 of 32,330 rows recover to plausible coordinates; **4 rows are unrecoverable** and
  should be stored as `NULL` (ids 1461279, 1502573, 1487587, 1497334).
- Cross-check against each station's historical centroid (2015–2023): median distance
  **2.08 km**, p90 10.0 km, p99 21.1 km; **99.92 % within 60 km**. The ~25 rows beyond 60 km
  look like genuine source oddities; keep or null them, no heuristic can decide.
- The 7 rows at lat 41.87–41.99 are legitimate (Serbia's south tip) — do not clip them.

This is the only year affected; 2015–2023 and 2025–2026 coordinates are clean.

### 4.4 Duplicate accident ids are legitimate
2,387 rows share an accident id (e.g. 2025 `1539044`, 2026 `1587989`): the same accident appears
once per collision scenario with an identical date/department/station/type and a different
description. Id ranges also collide across year files (42 rows across adjacent years, 5 between
2025/2026 files — those are id collisions, not the same event). **Do not de-duplicate by id**
and do not make `accident_id` unique; only 31 rows in the whole set are byte-identical, all
within one file.

### 4.5 The annual 2025 file supersedes the old rolling file
Old build used `nez-opendata-202512` (through 2025-11-30). The annual 2025 file adds December
(2,868 rows) and 172 revised Jan–Nov rows. Use it instead of the old rolling file; keep the
current rolling 2026 file only for 2026.

### 4.6 Text normalisation must be preserved
The shipped DB replaces the en-dash `–` with `-` in `participants`/`official_desc`
(258,841 source rows contain en-dashes; 0 in the DB). Keep the same normalisation so UI strings
stay stable. Also keep the 162-row station table (the union of all years; `CRNA TRAVA` is absent
from the 2015 and 2018 files but present elsewhere).

### 4.7 Records are only through 2026-10-31
The rolling file is the current-year file: 2026 only, January 1 → October 31. There is no
November 2026 data yet (the dataset updates around the 25th of each month). The dashboard's
"latest year" would therefore be a **partial year** — see §8, decision D4.

---

## 5. Steps

### 5.1 Phase 1 — reproducible data build (new files, tracked in this repo)

Add `scripts/data/` and `docs/data-update.md`, with raw downloads ignored by git.

1. **`scripts/data/sources.json`** — the 12-resource manifest above (url, file name, sha1,
   year, created/modified dates), so a rebuild is pinned and reviewable.
2. **`scripts/data/fetch.py`** — download to a temp dir, verify sha1, fail loudly on mismatch.
3. **`scripts/data/build_db.py`** — replace `convert_data.py`:
   - open each xlsx read-only via `openpyxl`, take `sheetnames[0]`, assert 9 columns and
     `max_row == expected rows`;
   - parse columns positionally; date via `datetime.strptime('%d.%m.%Y,%H:%M')` → ISO string;
   - tolerant coordinate coercion + the §4.3 repair/scaling rule (and `NULL` for the 4 known
     bad ids); assert `year` derived from the date matches the file's year;
   - text normalisation identical to today (trim, `–`/`—` → `-`, empty → `NULL`);
   - build the **identical** schema (departments/stations/types/accidents + same 5 indexes),
     insert with `executemany`, derive the lookup tables in first-seen order;
   - add a `dataset_meta(key TEXT PRIMARY KEY, value TEXT)` table:
     `dataset_version` (`2026-11`), `latest_date` (`2026-10-31`), `built_at`,
     `source_files` (JSON list of file name + sha1 + rows), `row_count`;
   - `PRAGMA integrity_check`, `VACUUM`, then report size and per-year counts.
4. **`scripts/data/verify_db.py`** — machine-check the §6 checklist against both the new DB and
   the previous one (id-set equality for 2015–2024, expected per-year counts, bbox stats,
   type/department/station sets, duplicate count, 2024 repair distances, random spot-checks of
   full rows against the xlsx). Exit non-zero on any mismatch.
5. **Zip** exactly as the app expects: a **flat** entry named `serbian_traffic.db`
   (`DatabaseService` rejects entries containing `/` and ignores anything else in the archive),
   deflate level 9, then compare against the old zip for size sanity.
6. Copy to `assets/db/serbian_traffic.db.zip`, record sha256 in the update doc / journal, and
   keep the built DB + sources out of git.
7. Write `docs/data-update.md`: the recurring recipe (fetch → build → verify → zip → copy),
   the monthly refresh cadence, and the fixtures that pin expected numbers.

### 5.2 Phase 2 — app changes so the new data actually ships

1. **Data version check** (`lib/core/services/database_service.dart`):
   - add `const String kAssetDataVersion = '2026-11';`
   - if the extracted DB exists, open it read-only and read `dataset_meta.dataset_version`;
     if the table is missing, the value differs, or the file cannot be opened, delete and
     re-extract; if opening the freshly extracted DB fails, keep the existing
     `DatabaseBootstrapException` + retry UX.
   - keep the path-traversal guard and flat-entry assumption.
2. **Dataset info in the app**
   - `TrafficRepository.getDatasetInfo()` → `DatasetInfo(latestDate, version, rowCount)`
     reading `dataset_meta`;
   - About screen: "Izvor podataka" card gains a line such as
     *„Podaci: 2015–2026 · do 31.10.2026 · ažurirano 25.11.2026."*;
   - optional: show the same coverage line in the dashboard app-bar subtitle.
3. **Partial-year handling** (needs decision D4)
   - default the dashboard to the **last complete year** instead of the newest year;
   - mark the partial year in the year picker ("2026 · delimično");
   - when a partial year is selected, compare against the **same period of the previous year**
     (needs a `throughMonth`-aware aggregate query) instead of the full previous year, or
     suppress the deltas — otherwise 2026-vs-2025 shows a fake −11.8 % drop
     (29,486 Jan–Oct vs 33,415 full year; same-period growth is actually +7.1 %).
4. **Tests**
   - unit: version mismatch → re-extract (inject database factory/path so the singleton is
     testable); meta reading; partial-year default logic; same-period delta query;
   - repository tests stay in-memory (`sqflite_common_ffi`) + new `dataset_meta` fixture;
   - update `test/data/repositories/traffic_repository_test.dart` schema helper.
5. **Docs**: `README.md` data-coverage line, `CLAUDE.md` gotcha (version check replaces the
   "delete the old .db" workaround), `JOURNAL.md` entry.

### 5.3 Phase 3 — verification (see §6 for exact numbers)

```
flutter analyze
flutter test
./scripts/data/build_db.py --sources scripts/data/sources.json --out /tmp/data
python3 scripts/data/verify_db.py --db /tmp/data/serbian_traffic.db --previous <old.db>
# device: fresh install, then upgrade-over-old-DB path (old DB must be replaced)
flutter run --release
```

Device checks: dashboard 2025 numbers, 2026 picker + partial label, 2024 map now populated
(~32k markers), department filter with the new year, About screen coverage line, and the
upgrade path (install previous build, then this one, confirm data version replaces the DB
without a reinstall).

### 5.4 Phase 4 — release

1. Bump `pubspec.yaml` version (decision D5, e.g. `1.3.0+7`).
2. Changelog `fastlane/metadata/android/sr/changelogs/7.txt` in the existing Serbian style —
   new data through 31.10.2026, 2024 map fix, no other functional changes.
3. `docs/play_store.md` — add a note that the DB asset carries a version and that data updates
   ship as app updates.
4. `/release` skill: `flutter clean && ./scripts/build-release.sh`, verify signing, tag
   `v<version>`, upload to internal testing first (DB migration is the risky part).
5. Optional: refresh the data.gov.rs "reuse" page for the app with the new coverage.

---

## 6. Verification checklist (expected numbers)

- Total `accidents` rows: **378,795**; unique `accident_id`: **376,408**; id-duplicate extra
  rows: **2,387**.
- Per year: 2015 **6,763** · 2016 **36,165** · 2017 **36,672** · 2018 **35,993** ·
  2019 **35,956** · 2020 **30,891** · 2021 **34,751** · 2022 **33,399** · 2023 **32,974** ·
  2024 **32,330** · 2025 **33,415** · 2026 **29,486**.
- `departments` 27, `stations` 162, `types` 3 (`Sa mat.stetom`, `Sa povredjenim`,
  `Sa poginulim`).
- 2015–2024 `accident_id` sets identical to the shipped DB (0 rows added/removed).
- `latest_date` = `2026-10-31`; no row after that date.
- Coordinates: 0 rows outside lat 41.5–46.5 / lon 18–23.5 after repair, except **4 NULL** 2024
  rows; 2024 repaired-row distance check as in §4.3.
- `PRAGMA integrity_check` = `ok`; DB ≈ 94 MB, zip ≈ 20 MB.
- En-dash count in DB = 0; no `NULL` dates, no `NULL`/`0` ids.
- App: `flutter analyze` clean, `flutter test` green, upgrade path replaces the stale DB.

---

## 7. Risks and gotchas

| Risk | Mitigation |
|---|---|
| Existing installs keep the old DB (extraction is skipped when the file exists) | `dataset_version` check in `DatabaseService` (§5.2); test the upgrade path on a device |
| 2024 repair is a heuristic on top of official data | deterministic rule + bbox assertion + station-centroid validation; document it; NULL the 4 unrecoverable rows |
| Partial 2026 year makes full-year YoY deltas misleading | D4: default to last complete year; same-period deltas or suppress |
| Asset/DB growth (~2 MB asset, ~8 MB extracted) | acceptable; re-check AAB size and first-launch extraction time |
| Wrong zip layout breaks bootstrap | flat `serbian_traffic.db` entry only; verify extraction in a device build |
| Silent data regressions | `verify_db.py` pins counts/id-sets and diffs against the previous DB |
| ETL in repo gets stale | manifest + checksums + documented monthly recipe; file updates are additive |
| Pre-commit hook runs analyze + tests | run both before committing; never `--no-verify` |
| Rebuilding changes `id` sequencing and row order | app sorts by date and never exposes `accidents.id`; safe |

---

## 8. Decisions (resolved 2026-11-30)

All six were taken as recommended:

- **D1 Scope** — full 2015 → 2026-10 bundle.
- **D2 2024 coordinates** — repair the 32,326 recoverable rows and NULL the 4 bad ones.
- **D3 Delivery** — bundled Play Store update with the data-version check.
- **D4 Partial year** — default the dashboard to 2025; 2026 selectable, labelled
  "delimično", with same-period deltas.
- **D5 Release** — `1.3.0+7`, internal testing then production.
- **D6 Pipeline home** — `scripts/data/` in this repo.

---

## 9. Out of scope (candidate follow-ups)

- In-app data update / background refresh (D3 alternative).
- Deduplicating multi-scenario rows (would change published totals — leave alone).
- Adding fields not present in the source (weather, road class, speed limits, casualties
  counts): the 9 source columns are all the publisher offers today.
- Map viewport spatial filtering and the 1,000-row list cap (`IMPROVEMENTS.md` items).
- Automated monthly refresh (CI/cron) — no CI in this repo yet.
