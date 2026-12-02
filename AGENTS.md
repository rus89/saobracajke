# Saobraćajke

## Working with Milan

- Lead with the result or next action. Limit lists to five items, number multi-step work, and report progress during longer tasks. Use concrete time estimates when needed. Distinguish what you verified from what remains uncertain.
- Carry clear requests through their necessary follow-ups. Resolve routine, reversible choices yourself. Ask one focused question when the answer changes the outcome. Discuss major rewrites, breaking changes and new dependencies first. Confirm destructive actions.
- Run `scripts/git-check.sh start` before editing to inspect the branch, worktree and staged changes. Preserve existing work and keep task changes on a task branch. Follow local conventions, investigate the cause of bugs, and make the smallest effective change.
- Run the applicable checks and report what passed. Commit the task changes, run Git hooks normally, merge through the repository’s usual process and run `scripts/git-check.sh finish <commit-id>` to verify the merged commit on freshly fetched `origin/main`.
- Ask delegated agents to read this repository’s `AGENTS.md`. Reuse the existing harness. Superpowers and ECC are opt-in references. Ask Milan before adding hooks, MCP servers or installers.

## Git hooks

From the app root, run `flutter pub get` and enable the tracked hook once per clone with `git config --local core.hooksPath .githooks`. If you already use a custom hooks directory, integrate [.githooks/pre-commit](.githooks/pre-commit) with it before switching. Run `git hook run pre-commit` to verify setup.

Every commit checks staged Dart formatting without changing the index or working files, then runs `flutter analyze --no-pub` and `flutter test --no-pub` on the working tree. Run `flutter pub get` again after dependency changes. Claude’s project hooks use Node.js and jq. They check Git hook setup at startup, format edited Dart files, and run an individual matching unit or widget test when present. Submitting a prompt starts no Flutter commands. Keep machine-specific Claude hooks and permissions in `.claude/settings.local.json`. Run `./scripts/test-hooks.sh` when changing hook behavior.

## Dart and Flutter MCP

Use the project’s `dart` MCP server in a trusted checkout. Put the Dart executable from your Flutter SDK on the agent’s PATH and open a new agent session after checkout. To inspect a running debug app, use `flutter --print-dtd run -d <device-id>` or `flutter --print-dtd attach -d <device-id> --app-id <package-id>`. Connect MCP to the Dart Tooling Daemon URI printed by Flutter. Use the MCP tools for live widget trees and runtime errors.

## Agent skills

- After each app change, follow [Android emulator review](.agents/skills/android-emulator-review/SKILL.md) to rebuild, open the changed screen on a visible emulator, verify it is in the foreground and leave it running for Milan. Use a separate emulator per changed app when available.
- When reviewing supplied findings, use [Review findings](.agents/skills/review-findings/SKILL.md) to check each claim against the code and report the evidence.

## Project

Flutter app visualizing Serbian traffic accident open data. Data is read-only — bundled as `assets/db/serbian_traffic.db.zip`, extracted to device storage on first launch.

## Commands

```bash
flutter run              # Run on connected device/emulator
flutter test             # Run all tests
flutter test integration_test/  # Run integration tests (real device/emulator required)
flutter analyze          # Static analysis
./scripts/build-release.sh       # Signed Android release (see docs/play_store.md)
```

Run `flutter analyze` and `flutter test` before committing. The [pre-commit script](.githooks/pre-commit) runs these checks when configured. SQLite-backed tests use a native build hook and may need a binary download on the first run.

## Branch cleanup

Switch back to `main` and delete finished branches locally and from `origin` after verifying their work is on `main`. Leave `main` as the only local and remote branch once all work is merged.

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

## Serbian Google Play listing

For title or short-description work, follow the [store listing workflow](docs/play_store.md#store-listing-play-console). Record the app’s commit before editing `aso/sr.json`. From the companion `serbia-open-data-website` checkout, run the checker with this app’s absolute checkout or worktree path.

```sh
./scripts/aso check saobracajke --app-dir /path/to/app --locale sr --base REF --fields title
./scripts/aso verify-live saobracajke --app-dir /path/to/app --locale sr --country RS
```

Use the recorded commit for `REF` and the requested fields for `--fields`. A draft is ready once the check passes and the exact copy diff has been reviewed. Publish only when requested. Record the dated Play Console baseline before publication and verify the requested fields on the public Serbian storefront afterwards. Pending review or unavailable readback leaves publication unverified. For growth claims, compare Serbian listing visitors and first-time installs over the agreed window.

## Government source disclosures

`assets/government_sources.json` is the single source for the exact Serbian
independence disclaimer and official source labels/links shown in About.
Register the asset in `pubspec.yaml` and keep `aso/sr-full-description.txt` aligned:
the exact sentence must appear in the first paragraph and each source URL must
occupy its own line. Keep publishers identifiable and preserve dataset/resource
links. Run `flutter test --no-pub test/government_disclosure_test.dart` to exercise
the reachable About screen and its link action; the expected source is pinned in
the test independently of the manifest.

Android debug, profile and release prebuild checks validate these bundled files and the
focused widget test locally, without source availability or Play network requests.
Do not remove a government source without reviewing the data used by the app.
Before Play submission, use the companion website checkout's `scripts/aso
check-sources` against the actual app worktree. See the store listing workflow in
`docs/play_store.md` for the command and public readback requirements.

The Gradle task `checkGovernmentDisclosure` is attached to `preBuild` and always
runs `test/android_listing_disclosure_test.dart` plus
`test/government_disclosure_test.dart` for debug, profile and release builds.
