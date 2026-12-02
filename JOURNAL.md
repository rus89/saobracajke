# Project Journal

Running notes for future-Claude. Search before reinvestigating.

---

## 2026-11-30 — Data refresh investigation (plan: docs/plans/2026-11-30-data-refresh.md)

Goal: refresh the bundled dataset. Investigated provenance, source, and rebuild path.
Awaiting decisions before implementing.

### Where the shipped DB actually came from
NOT built in this repo. Source: `~/Documents/Projects/Flutter/data/saobracajke/`
(`excel/` 11 xlsx, `raw_data/` 11 CSVs, `convert_data.py`, DB + zip). Pipeline was manual:
download xlsx → Save As CSV in Excel (semicolon, `dd.mm.yyyy,HH:MM`, comma decimals) →
`convert_data.py` (pandas, `header=None`, 9 positional columns) → SQLite → VACUUM → zip.
Verified: shipped DB is a pure concatenation of those 11 CSVs (346,269 rows, 1:1 per year).

### Current bundle vs source
- Bundle: 2015-01-01 → 2025-11-30, 346,269 rows, 86.1 MB DB / 18.4 MB zip.
- Source (dataset `5ccbf4597de2722e5424fe97`, MUP): monthly, last change 2026-11-25,
  12 xlsx resources, 2015 → **2026-10-31**. Rolling file is current-year only.
- Rebuild target: **378,795 rows** (+32,526): 2025 annual file +3,040 (Dec + 172 revised),
  2026 rolling +29,486. 376,408 unique accident ids.
- Old build used the rolling 2025 file, hence shipped 2025 lacks December.

### Bugs / traps found
- **2024 coordinates corrupt in the official xlsx**: decimal point stripped/rescaled
  (`20358773` = 20.358773). Shipped DB inherited it → 32,328/32,330 2024 rows outside the
  country, 2024 map shows ~2 dots. Deterministic fix: divide by 10 until in bbox → 32,326
  recoverable, 4 NULL. Validated against station centroids (median 2.08 km).
- **Source has no header rows**; 9 positional columns; dates always text; coordinates are
  `str` in 8 files, `float` in 3, `int` in 2024. Sheet names drift — use `sheetnames[0]`.
- 2,387 rows share an accident id legitimately (multi-scenario rows per accident) —
  do NOT dedupe by id, do NOT make `accident_id` unique.
- En-dash `–` → `-` normalisation exists in `participants`/`official_desc`; keep it.
- `DatabaseService` extracts the zip **only if the DB file is missing** → an app update with
  a new asset does NOT replace the old DB. A `dataset_meta.dataset_version` check is required
  in the same change, or users keep the stale data after updating.
- Newest year will be partial (2026 through Oct) → dashboard's "newest year" default would
  show a fake −11.8 % YoY delta; same-period growth is +7.1 %.

## 2026-04-22 — Initial project snapshot

Populated because the journal was empty. Baseline facts worth carrying forward:

### What the app is
Flutter read-only viewer for Serbian traffic-accident open data. Bundled SQLite
zip extracted on first launch. Three tabs (Pregled / Mapa / O Aplikaciji).
Current version: `1.0.1+2`. Serbian-only UI (no l10n wired up yet, though
`lib/l10n/` is scaffolded).

### What's already done — do NOT re-propose from IMPROVEMENTS.md
IMPROVEMENTS.md is **partially stale**. Before treating any item there as open,
cross-check against git log. Confirmed done:
- `StateNotifier` → `AsyncNotifier` migration for Dashboard (d2a6401)
- Real YoY deltas for fatalities/injuries/material damage (9369bfa) — was #1
- Dashboard + map error states with retry (f95b33e, 5d58c73) — was #2
- Async `setYear`/`setDepartment` race fix (0fe572d) — was #10/#18
- Widget tests for HomeScreen/dashboard (64c96dd)
- Integration test suite for critical user flows (10e1544)
- Dashboard filter persistence across restarts (4cb7e0b)
- Semantic colors for injuries/fatalities/damage (0d386cb)
- `ABOUTME:` headers on all `lib/` files (d5d9ddd)
- `analysis_options.yaml` tightened (1389a90)
- Pre-commit hook runs `flutter analyze` + `flutter test` (1f116c8)
- About screen with dataset link, disclaimer, contact (e369808, 8f2b21e, cd3fc5a)

Still open from IMPROVEMENTS.md: map viewport spatial filtering (#6), `_UNSET_`
sentinel in `copyWith` (#7), `debugPrint` in prod (#8), dead filter dialog on
map (#9), hardcoded Serbian strings / l10n (#11), CI/CD (#12), dead
`AccidentCard` / `DashboardRepository` (#5, #13), search UI (#14), date range
filtering (#15), export (#16), accessibility semantics (#20).

### Pre-commit hook worktree gotcha
`.git/hooks/pre-commit` unsets `GIT_DIR`, `GIT_WORK_TREE`, and `GIT_COMMON_DIR`
before running Flutter. If any of those env vars leak through (common inside
git worktrees), Flutter misdetects its own SDK version as `0.0.0-unknown` and
pub resolution blows up. Don't strip the `unset` lines. History: 1f116c8 added
the hook, e092ca5 added the `GIT_COMMON_DIR` fix after the worktree setup broke.

### Active parallel work
`feat/dark-redesign` branch has substantial dark-theme redesign work across
Home, Map, About, section headers, and `YearDepartmentFilter` (horizontal
layout + dark chip styling). Don't duplicate that on `main` — rebase or wait.

### Testing notes worth remembering
- Repository tests use `sqflite_common_ffi` + in-memory DB. No mocks.
- `integration_test/app_test.dart` needs a real device/emulator.
- Pre-commit hook catches analyze+test failures — local green is the contract.

### 2026-11-30 — Data refresh implemented (branch `data-refresh-2026-11`)

Decisions taken as recommended (full history through 2026-10-31, repair 2024 coords, bundled
Play update, 2025 default + partial 2026, release `1.3.0+7`, pipeline in `scripts/data/`).

- New bundle: 378,795 rows / 376,408 unique ids, 2015-01-01 → 2026-10-31. DB 94,425,088 B,
  zip 20,212,798 B (one flat entry), zip sha256 `a1a27ae15295fa4981b2858ffd084062b8da6e35964560a5d9bd657d6cae147b`.
  Asset swapped; old zip backed up outside the repo during the change.
- `scripts/data/` = `sources.json` (12 pinned resources + sha1) → `fetch.py` → `build_db.py` →
  `verify_db.py` (10 checks, incl. id sets vs previous bundle, 2024 repair distance validation,
  50 seeded xlsx spot-checks, and `kAssetDataVersion` ↔ `dataset_version` pairing).
  Recipe: `docs/data-update.md`. Build ~16 s, fetch ~3 s, verify ~16 s.
- App: DB now carries `dataset_meta`; `DatabaseService` re-extracts when the stored
  `dataset_version` differs from `kAssetDataVersion` (so app updates actually deliver data).
  `DatasetInfo` + `TrafficRepository.getDatasetInfo()` drive the dashboard default year and
  partial-year UI: default = last complete year (2025), 2026 marked „delimično“, and YoY deltas
  for 2026 sum Jan–Oct 2025 instead of the full year. About shows „Podaci od 2015. do 31.10.2026.“.
- 2024 coordinates: 32,326 repaired (divide truncated/scaled ints down to the bbox), 4 rows with
  a NULL coordinate. Before this change 32,328/32,330 2024 rows were plotted outside the country.
- Status: `flutter analyze` clean, 136 tests green, `verify_db.py` 10/10. Remaining: Play Store
  rollout (internal testing first) and the on-device upgrade test (install 1.2.1+6, then 1.3.0+7).
- Environment note: in the agent sandbox `flutter` aborts writing its SDK cache; verification was
  run against an APFS clone of the SDK outside the repo (HOME/PUB_CACHE redirected). Normal local
  `flutter analyze` / `flutter test` need no workaround.

### 2026-11-30 — 1.3.0+7 submitted to Play review

AAB built by Milan at 12:32 and submitted for review the same day.
- AAB: 61,310,643 B, sha256 `dff4eb2ed382f652305db3db19b243a2dc98f99de6cf3b9f2c87f243287d665c`
  (+1.74 MB vs the previous bundle; the DB asset grew by 1.84 MB).
- Verified before/after the build: embedded `assets/db/serbian_traffic.db.zip` is byte-identical
  to the repo asset (sha256 `a1a27ae1…`, 378,795 rows, `dataset_version 2026-11`), manifest has
  versionCode 7 / versionName 1.3.0, upload-key signature `CN=serbia.opendata` (jarsigner says
  "jar verified"), targetSdk 36 / minSdk 24, ABI splits arm64-v8a + armeabi-v7a + x86_64.
- Play changelog was 660 chars (limit is 500) — trimmed to 477 in `changelogs/7.txt`.
- Keep `build/app/outputs/mapping/release/mapping.txt` and `build/debug-info/` for crash
  deobfuscation.
- Outstanding: production rollout after review approval, and watch the first launch after
  upgrade (the 94 MB DB is re-extracted once because the dataset version changed).

### 2026-11-30 — Map coverage by selected year

- Map overview uses weighted SQLite clusters over the selected year and police
  department. At zoom 15 and above, it loads individual accidents inside the
  viewport. The overview count includes all plottable matches. Area counts
  show the records covered by the area query, against the same filtered total.
- Use half-open year boundaries against `idx_date`. Bundled timestamps have a
  space separator, so ISO `T` bounds used by the capped query had skipped January 1.
  Preserve separate rows with repeated external accident IDs. Four 2024 rows
  lack coordinates and remain in the total.
- Verified weighted coverage and pin details against the bundled database on an
  Android emulator, using the 33,415 records for 2025 and a Belgrade viewport.

### 2026-11-30 — Restore the basemap

- CARTO returned HTTP 200 with an API-key watermark image. A tile request can
  succeed and still fail to display geographic features. Verify rendered roads
  and labels on device in addition to the accident count.
- The map uses standard OpenStreetMap tiles with visible attribution, the app's
  User-Agent, and flutter_map's HTTP cache. Tile loading runs only on the map tab.

### 2026-11-30 — Responsive Home cards

- Home centers its content at up to 1,000 logical pixels. Metric cards use
  full-width rows for compact screens and equal columns when space and type
  size allow. Badges, headings, and the partial-year selector can grow with text.
- Charts use card constraints. Axis labels thin as space decreases, legends
  wrap, and temporal pies fit inside their chart boxes.
- Visually checked at 320dp on `myEmu` and 1280dp on the landscape tablet. The
  widget matrix covers five widths at normal and 2× text size.

### 2026-11-30 — Dashboard data coverage

- The publisher's 2015 data is incomplete even though its dates span the year.
  The dashboard excludes it as a year-over-year baseline.
- The monthly charts use dataset date bounds for availability. A covered month
  with no matching crashes plots zero. Months outside coverage have no points
  and are named beneath both charts.

### 2026-11-30 — Local crash results

- The map and offline list share station, month, severity, year, and department
  filters. Results include crashes without coordinates and use stable SQLite
  paging. Geographic bounds apply to the map.
- Resolve severity filters from normalized names to type IDs. Source spelling
  and casing vary. Half-open date ranges keep the date index usable.
- The public Play listing describes version 1.3.0. Its corrected Serbian
  description is saved in Play Console. Milan directed that it stay pending
  alongside the existing privacy policy URL change.

### 2026-11-30 — Recoverable dataset upgrades

- Bootstrap validates the staged dataset version, SQLite integrity, and accident
  queries before replacing the installed file. The app uses a readable installed
  dataset after a failed update and retries the update on the next launch.
- Blocking the staging path on Android left the installed file byte-identical
  and let the dashboard open. Removing the blocker and relaunching installed the
  complete replacement.
- On Android 14, the Play-signed `1.2.1+6` → `1.3.0+7` in-place update preserved
  the app identity and installed `2026-11` with 378,795 accidents, up from 346,269.
  The Play testing APKs also preserved the selected year and showed coverage
  through 31 October 2026 on relaunch. Version code 7 was already published to
  production when these checks ran.

### 2026-11-30 — Android signing and map privacy

- Gradle requires the upload keystore, alias, and both passwords for release
  APKs and bundles. A checkout without signing can still build a debug APK.
- Play Console shows production 1.3.0 and open and closed testing 1.0.0. The
  production APK requests CARTO tiles. The 1.0.0 tag and the current map source
  request OpenStreetMap tiles. Check the tile provider in each distributed
  build when reviewing the app-wide Data safety declaration.
- The saved declaration says no data is collected or shared. [CARTO's basemap
  terms](https://www.carto.com/legal/basemap-terms/index.html#s10) describe source
  IP processing and retention of truncated request logs for 30 days in the US.
  [Google Play's guidance](https://support.google.com/googleplay/android-developer/answer/10787469?hl=en)
  ties the data type to actual use. Establish how each provider uses request
  IPs and whether the sharing exemption applies before changing the declaration.
- Use the [Serbia Open Data privacy policy](https://rus89.github.io/serbia-open-data-website/privacy.html)
  for the in-app link and the Play Store listing.

### 2026-11-30 — Review fixes

- A readable database without metadata derives coverage from its accident
  dates. The dashboard compares January–November 2025 with the same months
  of 2024 when it falls back to the previous bundle.
- The offline list retains loaded pages and scroll position while the map is
  visible. Filter changes discard results for the previous selection.
- The builder and verifier check workbook size and SHA1 before parsing.
  The builder keeps the previous output in place until the atomic rename.
- Android integration tests poll for the expected UI during database and
  tile work. Screenshot capture pumps frames while tiles load and waits for
  a tappable pin before opening the detail sheet.


### 2026-12-01 — Shared portfolio presentation and checks

- About and splash use the Android product name Saobracajke. About pairs it
  with Serbia Open Data and opens the portfolio through the existing external
  launcher and copyable fallback. Feedback and privacy retain their destinations.
  The database bootstrap error screen also opens About without database access.
- Serbian Latin grouped numbers and decimal percentages cover KPI cards, deltas,
  charts (including touch tooltips), map counts, and offline list totals. Dates
  include the final year dot and time uses zero-padded 24-hour hours.
- Overview separates MUP/data.gov.rs provenance and full dataset date coverage
  from the selected-year statistics and partial-year comparison.
- CI follows Udahni's separate analyze/test matrix on pull requests and main
  pushes, using Flutter 3.41.3 and the normal sqlite3 native build hook. No
  additional harness skills, dependencies, or hooks are needed for this scope.


### 2026-12-01 — Support without package metadata

- PackageInfo failure leaves About usable. Feedback always composes a mail with
  the product subject, adds version information only when available, and retains
  its copyable email fallback when launching mail fails.
- Dashboard failures display a Serbian retry message rather than the underlying
  exception text. Focused regressions cover both failure paths.


### 2026-12-01 — Material navigation parity

- MainScaffold uses Material 3 NavigationBar/NavigationDestination, retaining
  the existing IndexedStack and map/filter state. Labels and Serbian semantics
  remain the same; selected icons and indicator use the dark emerald palette.
- Tests check destination switching preserves the map controller and stack,
  and selected/unselected icon and label contrast. Integration navigation
  finders, feedback label, and final-dot date matching follow the current UI.
  Screenshot capture navigates by icons and needs no type-finder change.


### 2026-12-01 — Map and chart display labels

- Map marker and location chooser dates use the same Serbian formatter as
  accident details. Map severity labels and monthly chart legends normalize
  source keys through AccidentTypes.displayLabel before presenting them.

### 2026-12-01 — Introduction and screen guidance

- Successful database bootstrap opens a four-card introduction until Skip or
  Finish is persisted. Database failure retains the existing retry/About path.
- About can replay the guide and restore inline tips. Replay uses a route above
  the existing shell so selected tab, map controller, scroll, and filter state
  survive. It clears only dismissed-tip preferences.
- Overview and map/list have separate dismissible tips and persistent help
  buttons. Details distinguish accident counts from person counts, partial
  coverage, historical data, offline results, and online basemap tiles.
- Dismissals merge the current preferences cache before writing and reread it
  afterward; the concurrent-topic regression covers avoiding lost dismissals.
- The existing Riverpod/preferences stack is sufficient; no package, hook, or
  additional harness bundle is needed. Local Flutter analysis is clean and
  the full unit/widget suite passes. Device integration is reviewed separately.

### 2026-12-01 — Help on short screens

- At 320×230 logical pixels with 2× text, both help dialogs overflowed because
  their titles stayed outside the scrolling content. AlertDialog now scrolls
  title and content together while keeping Close reachable. Regressions open
  and close each actual dark-theme topic at those dimensions.

### 2026-12-01 — About presentation parity

- About centers the bundled 80px app icon, Saobracajke identity, publisher,
  traffic subtitle, and optional version. Its three information cards and
  four external action cards follow GeoAgro's headings, order, 28px icons,
  and typography while retaining the dark emerald palette.
- At 1024 logical pixels, the introduction and independence cards share a row.
  Source coverage dates and limitations remain visible; external links retain
  their copyable fallbacks. Guide replay follows the common cards and preserves
  the existing shell through its existing callback.
- Regression checks cover centered asset identity, card order, 320/1024 widths
  at double text size, support fallback, and shell-preserving guide replay.
  Existing Flutter checks and harness suffice; no dependency or hook added.
- Screen-reader actions include a semantic tap handler even when descendant
  labels are excluded. The portfolio regression checks the rendered semantics
  node. Version display uses “Verzija” and retains the build number; the mail
  body preserves its existing version format. Source copy names MUP.

### 2026-12-01 — About guide action card

- Guide replay uses the same full-width action card as the external actions,
  immediately after privacy with the 12px spacing token. The title is Ponovi
  uvod, with its guide subtitle, replay icon, and right chevron.
- Regressions verify final position, privacy alignment/gap, tapping the card
  edge, and launching the real guide without replacing tab/filter/map state.
- Existing Flutter checks and harness remain sufficient for this focused
  presentation change; no dependency, hook, or reference bundle added.

### 2026-12-01 — Introduction presentation parity

- The four traffic introduction cards use the Alergeni layout: 80px icons,
  32px title spacing, default Material typography and pill buttons, and a
  Skip/dots/Next footer. The existing dark background and emerald palette stay.
- Dots announce the current step to screen readers. Cards scroll and the
  controls wrap on narrow screens with enlarged text, including 320×230 at 2×.
- Replay starts from the first card, restores tips, and completes on Pregled
  while keeping the existing shell, map controller, and filter preferences.
  Android back dismisses replay to About without completing it.
- Regression checks cover visual metrics, forward/back swiping, persisted skip
  and finish, both replay completion paths, and platform back. Existing Flutter
  tools and harness suffice; no dependency, hook, or reference bundle added.


### 2026-12-01 — Material branding alignment

- Main screens use Android Material Roboto typography, 22sp surface toolbar
  titles, readable supporting labels, 48dp pill primary controls, and the
  common 16dp card/content spacing while keeping navy and emerald identity.
- Filled emerald controls use navy foreground for text contrast. Navigation
  retains a tonal indicator with 12sp labels and distinct selection weights.
- About presents its centered identity on an opaque surface gradient tinted
  with 12% emerald. Introduction geometry and its local Material theme stay.
- Monthly charts reserve both endpoint label widths and scroll horizontally
  when enlarged text needs more room than the available plot width. The
  320dp/double-text regression covers label collision after the type changes.
- The existing Flutter checks and harness suffice; no package, hook, MCP
  server, or reference bundle is needed for this presentation scope.

### 2026-12-01 — Approved app icon

- Approved navy/emerald road icon is retained in `assets/icon/icon.svg`, with
  its 1024px PNG used by About and platform icon generation. Play metadata
  includes the approved 512px image in `fastlane/metadata/android/sr/images`.
- Adaptive foreground and monochrome sources use a 150-unit viewBox around
  the 100-unit artwork. This maps the artwork canvas to 72dp within Android's
  108dp layer; the symbol occupies about two thirds of the masked viewport.
  The launcher generator uses zero additional inset and navy background.
- `rsvg-convert assets/icon/foreground.svg -o assets/icon/foreground.png` and
  the equivalent monochrome command render the transparent source layers;
  `dart run flutter_launcher_icons` regenerates Android, iOS, web, Windows,
  and macOS icons from the configured PNGs.
- Launcher generator 0.14.4 also replaces the iOS boolean
  `ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS` with AppIcon;
  preserve its YES value when reviewing generated output.
- Existing Flutter checks and harness suffice for this asset-only change;
  no dependency, hook, or additional bundle is needed.

## 2026-12-01 — ASO completion checks

Serbian title and short-description expectations are versioned in `aso/sr.json`.
The companion website repository provides shared draft and live-store checks.
The app production lane skips listing metadata and screenshots, so bundle
publication cannot establish that approved listing copy is publicly visible.
Download outcomes need a dated Console baseline and a later seasonal comparison.


## 2026-12-02 — Government source disclosure

- About loads its exact independence disclaimer and official source action from
  `assets/government_sources.json`; `aso/sr-full-description.txt` repeats the
  disclaimer in the first paragraph and puts each official source URL on its own
  line. Existing information and support/dataset resource destinations remain.
- The reachable navigation regression pins expected copy and URL independently
  of the manifest so deleting both the manifest source and listing source cannot
  silently remove the disclosure.
- Android debug/release validation runs locally; government availability checks
  belong before Play submission via the companion `scripts/aso check-sources`.
  Public full-description readback is required after an authorized publication.
- Existing Flutter harness and hooks are sufficient; no dependency, hook, MCP
  server or reference bundle was added. No Play publication was requested.
- Traffic listing text is based on existing app/project copy, rather than
  reconstructed live Play text (the web reader could not access the listing).
  The MUP dataset page matches pipeline dataset `5ccbf4597de2722e5424fe97` and
  documents its accident resources. This work does not claim a public match.
- Verification: `flutter analyze --no-pub` is clean and `flutter test --no-pub`
  passes 236 tests, including `test/government_disclosure_test.dart`. Live
  `aso check-sources` passed on 2026-12-02. Listing publication is unverified.
- About loads the tiny manifest without rootBundle Future caching. The existing
  cold-start widget test disposes a screen while metadata/assets are pending;
  uncached loading prevents that test zone from stranding later source actions.
- The exact sentence sits directly below About’s identity header, before the
  explanatory cards, so it is visible near the top of the phone layout.
- Final Android debug rebuild passed `checkGovernmentDisclosure` and was
  replace-installed on emulator-5558. Actual About shows the exact sentence
  directly below the identity header, before explanatory cards; resumed activity
  is `com.serbiaOpenData.saobracajke/.MainActivity`. App left running for review.
  The emulator’s original physical size/density were restored after the brief
  phone-layout check; the 393×852 widget regression also checks top visibility.


## 2026-12-02 — Android release provenance gate

- Production publishing requires an explicit `version:` and an existing exact
  `refs/tags/v<version>` at the current clean checkout. Version and nonempty
  Serbian changelog are read from that commit before building; the tag, HEAD,
  and source cleanliness are checked again before uploading against the pinned
  starting commit. Ignored signing files and generated build outputs are allowed.
- The release checklist and local release skill require committing version and
  notes before verifying/tagging, then publishing from that tagged checkout.
  Existing upload signing validation, Keychain wrapper, package, rollout status,
  and metadata upload exclusions remain intact.
- Regression tests use temporary Git repositories; the Fastlane runtime test
  replaces signing and Play actions. Reuse the locked Alergeni gems with a
  one-off `BUNDLE_PATH=../alergeni/vendor/bundle` when this clone has no bundle.
- Existing Flutter and Ruby harnesses suffice; no dependency, hook, MCP server,
  installer, or reference bundle was added. No release or Play call was made.
- Verification: committed-snapshot shell regressions and the real locked
  Fastlane runtime test pass; the latter also pins the app’s original upload
  options. `flutter analyze --no-pub` is clean and `flutter test --no-pub` passes
  237 tests. Emulator rebuild/relaunch is coordinated separately for this task.


## 2026-12-02 — Top-5 repo integration and release automation

- Flutter SDK pin moved to `.fvmrc`; both CI jobs read it via `flutter-version-file`.
- `tool/compliance/` vendors the app-store-compliance guard (mjmirza/app-store-compliance @ d48a5e16); `tool/aso/` vendors facundoolano/aso (ece0625e, reference only).
- Fastlane `production` lane now uploads the Serbian listing; new metadata-only `listing` lane. Both are gated on the companion `aso` checker via `ASO_TOOL` and regenerate supply metadata with `scripts/sync-play-metadata.sh`.
- New `.github/workflows/release.yml` runs Flutter checks and the compliance guard on `v*` tags.
- DSH project skills: `.dsh/skills/play-listing` and `.dsh/skills/release-production`.
- Known guard finding: `FLUTTER-PRIVACY-MANIFEST-MISSING` (iOS-only) blocks release tags until an app-level PrivacyInfo.xcprivacy lands or the job is relaxed.
