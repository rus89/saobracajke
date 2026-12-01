Global rules at `~/.claude/CLAUDE.md` apply — project-specific context below.

## Project

Flutter app visualizing Serbian traffic accident open data. Data is read-only — bundled as `assets/db/serbian_traffic.db.zip`, extracted to device storage on first launch.

## Commands

```bash
flutter run              # Run on connected device/emulator
flutter test             # Run all tests
flutter test integration_test/  # Run integration tests (real device/emulator required)
flutter analyze          # Static analysis
flutter build appbundle --release  # Release build (see /release skill for full steps)
```

A pre-commit hook (`.git/hooks/pre-commit`) runs `flutter analyze` and `flutter test` automatically — fix locally before committing; don't skip with `--no-verify`.

## Git completion

- Commit finished work on its task branch, merge it into `main`, and verify the result on a freshly fetched `origin/main`.
- Switch back to `main` and delete finished branches locally and from `origin` after verifying their work is on `main`. Leave `main` as the only local and remote branch once all work is merged.

## Architecture

Clean Architecture with three layers:

```
lib/
  core/          # Shared infrastructure (DatabaseService, theme, DI providers)
  data/          # Repository implementations (SqliteTrafficRepository)
  domain/        # Interfaces, models, AccidentTypes enum/normalization
  presentation/
    logic/       # Riverpod providers (accidents_provider, dashboard_provider)
    ui/
      screens/   # home_screen (dashboard stats), map_screen (accident map), about_screen
      widgets/   # Reusable UI components; dashboard/ subdirectory for chart widgets
```

State management: flutter_riverpod. Entry point: `lib/main.dart` (SplashScreen bootstraps DB, then pushes `presentation/ui/main_scaffold.dart` — a NavigationBar + IndexedStack shell with three tabs: Pregled / Mapa / O Aplikaciji).

Key dependencies: `flutter_map` (map rendering), `fl_chart` (dashboard charts), `sqflite` (local DB).

Test layout: `test/` mirrors `lib/` (unit/widget tests); `integration_test/app_test.dart` holds full-app flows. `lib/l10n/` is scaffolded but empty — Serbian-only UI for now.

## Data

`assets/db/serbian_traffic.db.zip` is built by `scripts/data/` (fetch → build_db → verify). See `docs/data-update.md` for the monthly refresh recipe and `docs/plans/2026-11-30-data-refresh.md` for the reasoning behind the current build.

## Gotchas

- **DB bootstrap**: `DatabaseService` is a singleton. It extracts the bundled zip on first launch and re-extracts when the extracted DB was built from older data: the DB carries a `dataset_meta` table whose `dataset_version` must equal `kAssetDataVersion` in `lib/core/services/dataset_version.dart`. Bump both together whenever `assets/db/serbian_traffic.db.zip` is rebuilt (see `docs/data-update.md`). On failure it throws `DatabaseBootstrapException`, which SplashScreen catches and renders with a retry button.
- **Partial year**: the data may end mid-year (e.g. 2026-10-31). `DatasetInfo` in the DB metadata drives the dashboard default year (last complete year) and same-period year-over-year deltas — don't hardcode the assumption that the newest year is complete.
- **Testing**: Repository tests use `sqflite_common_ffi` with in-memory SQLite (`databaseFactoryFfi`). Do not mock the database — use in-memory.
- **`getAccidents()` cap**: The list query hard-limits to 1000 rows. This is intentional for map performance.
- **`AccidentTypes.normalize()`**: Raw DB type names must be passed through this before display or counting — the DB contains inconsistent strings.
- **Planning docs**: `IMPROVEMENTS.md` (repo root) tracks known improvement opportunities (year-over-year deltas, error UX, Riverpod migration). `docs/plans/` holds implementation plans. Check both before starting a larger feature.

## ASO tasks

For Google Play title or short-description changes, read
[the store listing workflow](docs/play_store.md#store-listing-play-console)
before editing. Record the app commit for `aso check --base REF`. Run the
documented local check before marking a draft ready. For a worktree, pass
`--app-dir /absolute/path/to/app-worktree` to both checker commands.
Version the approved Serbian title and short description in `aso/sr.json`.
Publish only when the task requests publication. Run `aso verify-live` after
publication and require every requested field to match before marking the
publishing task complete. Follow up on pending review or unavailable results.
Record a dated Play Console baseline before publishing and evaluate download
outcomes after the agreed observation period.
