---
name: gen-test
description: Generate a test file for a given lib/ source file following project conventions
---

Given a source file path (e.g. `lib/data/repositories/traffic_repository.dart`):

1. Determine test type from the path:
   - `lib/data/` → repository test: use `sqflite_common_ffi` with `databaseFactoryFfi` and an in-memory DB
   - `lib/domain/` → unit test: pure Dart, no Flutter framework
   - `lib/presentation/logic/` → provider test: use `ProviderContainer` from `flutter_riverpod`
   - `lib/presentation/ui/` → widget test: use `WidgetTester`, wrap with `ProviderScope`

2. Read the source file to understand its public API before writing the test

3. Create `test/<mirrored-path>_test.dart` with:
   - ABOUTME: 2-line header
   - Correct imports for the detected test type
   - A `main()` containing at minimum one smoke test that exercises the public API
   - For repository tests: set up the DB schema to match `assets/db/` expectations; never mock the database
   - For widget tests: verify the widget renders without throwing

4. Run `flutter test --no-pub <test-file>` and confirm it passes before reporting done
