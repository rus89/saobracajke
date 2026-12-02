# Android Google Play Store — release checklist

Use this when preparing an app update for the Play Store.

## Version

- Version is defined in `pubspec.yaml`: `version: 1.0.0+1` (versionName `1.0.0`, versionCode `1`). Bump before each store update (e.g. `1.0.1+2`).
- Android reads versionCode and versionName from Flutter; no separate edit in `build.gradle.kts` is needed.

Commit the version bump with the Serbian release notes at `fastlane/metadata/android/sr/changelogs/<versionCode>.txt`. From the project root, set `release_version` to the intended version and replace `HEAD` with the release commit if needed. The check reads both files from the same commit that receives the tag.

```bash
release_version=1.2.3+8
release_commit=$(git rev-parse --verify 'HEAD^{commit}') &&
  ruby scripts/check-release.rb "$release_version" "$release_commit" &&
  git tag "v$release_version" "$release_commit"
```

## Signing

- `android/key.properties` contains `keyAlias` and `storeFile` (no passwords). File is gitignored.
- Upload-keystore password lives in macOS Keychain under service `saobracajke-upload-keystore`, account `$USER`. Store it once with:
  ```bash
  security add-generic-password -a "$USER" -s "saobracajke-upload-keystore" -w <password> -U
  ```
- `build.gradle.kts` reads `RELEASE_STORE_PASSWORD` and `RELEASE_KEY_PASSWORD` from the environment first, falling back to `key.properties` values if set. `scripts/build-release.sh` is the supported entry point — it pulls the password from Keychain and exports those env vars.
- Android release APK and AAB builds require the upload keystore file, key alias, and both passwords. Configure signing before packaging a release.
- Create an upload keystore if needed: [Flutter signing docs](https://docs.flutter.dev/deployment/android#signing-the-app).
- App is enrolled in Google Play App Signing — if the upload key is ever compromised, request a reset via Play Console.

## Build

From project root:

```bash
./scripts/build-release.sh
```

The signed build runs a Git branch audit before reading signing credentials. It
reports merged and inactive branches using local history and needs Python 3.9+
for the audit. Build and upload can continue if the audit reports a finding or
cannot run.

This runs `flutter build appbundle --release --obfuscate --split-debug-info=build/debug-info/`. Output: `build/app/outputs/bundle/release/app-release.aab`. Keep `build/debug-info/` locally for crash symbolication (gitignored under `/build/`).

Run `./scripts/check-android.sh` to verify the disclosure task and upload-signing guard locally. It uses Flutter, the Android SDK, Git, and `jq` to run Gradle prebuild checks in a temporary copy of your current files without upload signing credentials.

## Publish from the CLI

With Homebrew Ruby 3.4, run from this project's root:

```bash
export PATH="$(brew --prefix ruby@3.4)/bin:$PATH"
bundle install
export GOOGLE_APPLICATION_CREDENTIALS="$HOME/.config/gcloud-udahni/application_default_credentials.json"
bundle exec fastlane android production_status
```

The shared `fastlane-publisher` Google Play service account uses app-level access and short-lived credentials. Keep the credential file in the local Cloud CLI profile.

After the release checks pass and the intended release tag exists, check out that exact tagged commit. Use the Production lane with an explicit version to build, sign, and submit the update for a full rollout:

```bash
bundle exec fastlane android production version:1.2.3+8
```

The lane requires `refs/tags/v1.2.3+8` to resolve to the current checkout, with the matching committed version and nonempty Serbian changelog. Tracked changes and nonignored untracked files stop the lane before building. Ignored signing configuration and build outputs are allowed. The lane records the starting commit and checks the tag, checkout, and clean source again after the build, before uploading to Play. If either verification fails, the lane stops.

Use `production_status` to follow the release through review and publication.

## Release config (already set)

- `compileSdk` is 36 (required by some plugins; backward compatible).
- `targetSdk` is 36 (Android 16) to meet [Google Play target API requirements](https://developer.android.com/google/play/requirements/target-sdk).
- `minSdk` follows Flutter default (21).

## Store listing (Play Console)

The expected Serbian title and short description live in `aso/sr.json`; the full
description lives in `aso/sr-full-description.txt`. Keep
these fields aligned with the approved copy for the task. Use the shared checker
from the companion `serbia-open-data-website` checkout. Replace `REF` with the
app repository commit recorded before editing the listing.

```sh
./scripts/aso check saobracajke --locale sr --base REF --fields title
./scripts/aso verify-live saobracajke --locale sr --country RS
```

For a title-only task, `check` validates the copy and rejects changes to the
short description. Include each approved field in `--fields` when the task also
changes it. Review the exact before/after diff. A draft task finishes after this
check passes and the copy is reviewed. A publishing task finishes after
`verify-live` confirms the approved fields on the live Serbian storefront.
Pending review, mismatches, and unavailable observations require follow-up.

Record the pre-change date, Serbian listing visitors by traffic source, and
first-time acquisitions from Play Console before publishing. Download growth
requires a later comparison over a defined period with seasonality considered.

Submit listing changes in Play Console, or publish them from the CLI. The
production Fastlane lane uploads the app bundle together with the Serbian
listing metadata, icon, and the store screenshots that
`scripts/sync-play-metadata.sh` synced from `aso/` and
`assets/screenshots/store/`. Both upload lanes are gated on the companion
checker, so export `ASO_TOOL` to the companion `serbia-open-data-website`
checkout's `scripts/aso` before running them; the metadata-only `listing`
lane uploads the listing without an AAB. Feature graphic, content rating,
privacy policy URL, and target audience are maintained in Console. The app
icon is included in the app as `@mipmap/launcher_icon`. Use the published
[Serbia Open Data privacy policy](https://rus89.github.io/serbia-open-data-website/privacy.html).

## Data asset

The accident dataset is bundled in `assets/db/serbian_traffic.db.zip` and carries a version marker (`dataset_meta.dataset_version`). Bootstrap compares the installed marker with `kAssetDataVersion` in `lib/core/services/dataset_version.dart`.

- Rebuild and verify the asset with `scripts/data/` before bumping the app version (see `docs/data-update.md`).
- Bootstrap checks the staged database's version, SQLite integrity, and queryable accident data before installing it.
- If an update fails, the app can continue with a usable installed dataset and retry at the next launch. If no usable dataset exists, the splash screen offers a retry.
- A data refresh is therefore always an app release; there is no in-app download.

## Before uploading

- Run `flutter analyze` and `flutter test`.
- Check the release guards with `bash test/check-release-test.sh` and `bundle exec ruby test/production-lane-test.rb`. The Fastlane test uses temporary Git repositories and replaces signing and upload actions.
- Install and test a release build locally: `flutter run --release` or install the AAB on a device via internal testing.

## Release-tag automation

Pushing a `v*` tag runs `.github/workflows/release.yml`: Flutter analyze, the
full test suite (which includes the government disclosure test), and the App
Store Compliance Guard vendored at `tool/compliance/`. A BLOCKED verdict fails
the run — fix the findings (or override deliberately with
`APP_STORE_GUARD_OK=1`) before submitting. `tool/aso/` holds the vendored
`facundoolano/aso` library for optional visibility scoring via
`scripts/aso-score.sh` (network tool, not in CI).

## Government data disclosure checks

The full description draft is grounded in the app's existing About copy and
implemented map/statistics features. The initial disclosure baseline is
`fe25447ff4b62a96f142aad82191ba92229f347a`. The official MUP dataset information
page is reviewed against the bundled data pipeline, rather than using the portal
homepage. `assets/government_sources.json` supplies About's exact disclaimer and
source action. The first listing paragraph includes the same disclaimer; source
URLs appear on individual lines.

Android prebuild validation (`checkGovernmentDisclosure`, attached to `preBuild`) runs locally for debug, profile and release and checks the
bundled source manifest, listing, asset registration, and reachable About widget
regression without querying government sites or Play. Before submitting to Play,
run from the companion `serbia-open-data-website` checkout:

```sh
./scripts/aso check saobracajke --app-dir /path/to/app --locale sr --base REF --fields full_description
./scripts/aso check-sources saobracajke --app-dir /path/to/app
./scripts/aso verify-live saobracajke --app-dir /path/to/app --locale sr --country RS --fields full_description
```

Use the recorded pre-edit commit for `REF`; inspect the exact diff. The source
check verifies current availability; separately verify that the page documents
the data used by the app. Run it again before each Play submission. A future
source or dataset change also requires reviewing About and the listing.

This file is a local draft until publication is explicitly authorized. Source
checks and a local Android build do not establish public Play compliance. After
an authorized publication, a public full-description match from `verify-live`
is required; pending review or unavailable readback leaves publication unverified.
