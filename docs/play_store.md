# Android Google Play Store — release checklist

Use this when preparing an app update for the Play Store.

## Version

- Version is defined in `pubspec.yaml`: `version: 1.0.0+1` (versionName `1.0.0`, versionCode `1`). Bump before each store update (e.g. `1.0.1+2`).
- Android reads versionCode and versionName from Flutter; no separate edit in `build.gradle.kts` is needed.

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

This runs `flutter build appbundle --release --obfuscate --split-debug-info=build/debug-info/`. Output: `build/app/outputs/bundle/release/app-release.aab`. Keep `build/debug-info/` locally for crash symbolication (gitignored under `/build/`).

## Publish from the CLI

With Homebrew Ruby 3.4, run from this project's root:

```bash
export PATH="$(brew --prefix ruby@3.4)/bin:$PATH"
bundle install
export GOOGLE_APPLICATION_CREDENTIALS="$HOME/.config/gcloud-udahni/application_default_credentials.json"
bundle exec fastlane android production_status
```

The shared `fastlane-publisher` Google Play service account uses app-level access and short-lived credentials. Keep the credential file in the local Cloud CLI profile.

For the next release, bump the app version and add Serbian notes to `fastlane/metadata/android/sr/changelogs/<versionCode>.txt`. After the release checks pass, build, sign, and submit to Production:

```bash
bundle exec fastlane android production
```

Use `production_status` to follow the release through review and publication.

## Release config (already set)

- `compileSdk` is 36 (required by some plugins; backward compatible).
- `targetSdk` is 36 (Android 16) to meet [Google Play target API requirements](https://developer.android.com/google/play/requirements/target-sdk).
- `minSdk` follows Flutter default (21).

## Store listing (Play Console)

Done in Google Play Console, not in the repo:

- Short and full description, screenshots, feature graphic, app icon (icon is in the app as `@mipmap/launcher_icon`).
- Content rating and target audience.
- [Serbia Open Data privacy policy](https://rus89.github.io/serbia-open-data-website/privacy.html).

## Data asset

The accident dataset is bundled in `assets/db/serbian_traffic.db.zip` and carries a version marker (`dataset_meta.dataset_version`). Bootstrap compares the installed marker with `kAssetDataVersion` in `lib/core/services/dataset_version.dart`.

- Rebuild and verify the asset with `scripts/data/` before bumping the app version (see `docs/data-update.md`).
- Bootstrap checks the staged database's version, SQLite integrity, and queryable accident data before installing it.
- If an update fails, the app can continue with a usable installed dataset and retry at the next launch. If no usable dataset exists, the splash screen offers a retry.
- A data refresh is therefore always an app release; there is no in-app download.

## Before uploading

- Run `flutter analyze` and `flutter test`.
- Install and test a release build locally: `flutter run --release` or install the AAB on a device via internal testing.
