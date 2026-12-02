---
name: release
description: Follow the current Saobracajke release checklist.
---

Read and follow [`docs/play_store.md`](../../../docs/play_store.md) for release versioning, signing, building, publishing, and verification. Commit the version bump and Serbian changelog before verifying and tagging that commit. Use `./scripts/build-release.sh` for local signed Android builds. Publish through `bundle exec fastlane android production version:<versionName>+<versionCode>` only from the clean matching tagged checkout, following the checklist’s preflight and public verification requirements.
