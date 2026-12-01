---
name: new-screen
description: Scaffold a new Flutter screen following project conventions
---

## New Screen Checklist

Given a screen name (e.g. "stats"):

1. Create `lib/presentation/ui/screens/<name>_screen.dart`
   - ABOUTME header (2 lines)
   - `StatelessWidget` or `ConsumerWidget` depending on whether Riverpod state is needed
   - Class name: `<Name>Screen` (PascalCase)
2. Create `test/presentation/ui/screens/<name>_screen_test.dart`
   - Minimal smoke test: widget renders without error
   - Wrap with `ProviderScope` if screen uses Riverpod providers
3. Add nav tab/route to `lib/presentation/ui/main_scaffold.dart`
4. Run `flutter analyze --no-pub` and `flutter test --no-pub test/presentation/ui/screens/<name>_screen_test.dart`
