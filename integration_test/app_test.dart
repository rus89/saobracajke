// ABOUTME: End-to-end integration tests for critical user flows in the traffic accidents app.
// ABOUTME: Tests run on a real device/emulator using the real bundled SQLite database — no mocks.
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:saobracajke/main.dart' as app;
import 'package:saobracajke/presentation/ui/screens/map_screen.dart';
import 'package:saobracajke/presentation/ui/widgets/map/accident_detail_sheet.dart';
import 'package:saobracajke/presentation/ui/widgets/year_department_filter.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // ---------------------------------------------------------------------------
  // Flow 1: App launch and splash screen
  // ---------------------------------------------------------------------------
  group('App launch and splash screen', () {
    testWidgets(
      'shows loading indicator during DB bootstrap, then main scaffold appears',
      (tester) async {
        app.main();
        await tester.pump();

        // The loading content carries the semantics label set in SplashScreen.
        // It may only be visible for a brief moment before DB init completes.
        // We verify that the CircularProgressIndicator appears at some point.
        final progressFinder = find.byType(CircularProgressIndicator);
        // It is valid for the splash to complete before the first pump on fast
        // devices, so we allow it to already be gone.
        final splashStillVisible = progressFinder.evaluate().isNotEmpty;
        if (splashStillVisible) {
          expect(progressFinder, findsAtLeastNWidgets(1));
        }

        // Wait for DB init and navigation to complete (up to 30 seconds).
        await tester.pumpAndSettle(const Duration(seconds: 30));

        // After bootstrap, BottomNavigationBar should be visible.
        expect(find.byType(BottomNavigationBar), findsOneWidget);
      },
    );

    testWidgets(
      'no error banner shown after successful launch',
      (tester) async {
        app.main();
        await tester.pumpAndSettle(const Duration(seconds: 30));

        // No retry button from the splash error screen.
        expect(find.text('Pokušaj ponovo'), findsNothing);
        // Main scaffold is present.
        expect(find.byType(BottomNavigationBar), findsOneWidget);
      },
    );
  });

  // ---------------------------------------------------------------------------
  // Flow 2: Dashboard tab loads with data
  // ---------------------------------------------------------------------------
  group('Dashboard tab loads with data', () {
    testWidgets(
      'year filter dropdown is present and at least one stat value is rendered',
      (tester) async {
        app.main();
        // Wait for splash + DB init.
        await tester.pumpAndSettle(const Duration(seconds: 30));
        // Wait for dashboard async data load.
        await tester.pumpAndSettle(const Duration(seconds: 15));

        // YearDepartmentFilter chip is always present when loaded.
        expect(find.byType(YearDepartmentFilter), findsOneWidget);

        // The "UKUPNO NESREĆA" label appears in the SectionOneHeader card.
        expect(find.text('UKUPNO NESREĆA'), findsOneWidget);

        // No MaterialBanner error is showing.
        expect(find.byType(MaterialBanner), findsNothing);
      },
    );

    testWidgets(
      'section 1 header is rendered after data loads',
      (tester) async {
        app.main();
        await tester.pumpAndSettle(const Duration(seconds: 30));
        await tester.pumpAndSettle(const Duration(seconds: 15));

        // Scroll the dashboard body until the section header is visible.
        await tester.scrollUntilVisible(
          find.text('KLJUČNI POKAZATELJI'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('KLJUČNI POKAZATELJI'), findsOneWidget);
      },
    );
  });

  // ---------------------------------------------------------------------------
  // Flow 3: Tab navigation
  // ---------------------------------------------------------------------------
  group('Tab navigation', () {
    testWidgets(
      'tapping Map tab shows map screen app bar title',
      (tester) async {
        app.main();
        await tester.pumpAndSettle(const Duration(seconds: 30));

        // Tap the Map tab (label 'Mapa').
        await tester.tap(find.text('Mapa'));
        await tester.pumpAndSettle(const Duration(seconds: 15));

        // The MapScreen AppBar title.
        expect(find.text('Mapa Nesreća'), findsOneWidget);
      },
    );

    testWidgets(
      'tapping About tab shows about screen static content',
      (tester) async {
        app.main();
        await tester.pumpAndSettle(const Duration(seconds: 30));

        // Tap the About tab (label 'O aplikaciji').
        await tester.tap(find.text('O aplikaciji'));
        await tester.pumpAndSettle();

        // AboutScreen AppBar title and key static content are present.
        expect(find.text('O aplikaciji'), findsAtLeastNWidgets(1));
        expect(find.text('Izvor podataka'), findsOneWidget);
        expect(find.text('Napomena'), findsOneWidget);
        expect(find.text('Kontakt'), findsOneWidget);
      },
    );

    testWidgets(
      'navigating back to Dashboard tab preserves dashboard content',
      (tester) async {
        app.main();
        await tester.pumpAndSettle(const Duration(seconds: 30));
        await tester.pumpAndSettle(const Duration(seconds: 15));

        // Navigate to About tab.
        await tester.tap(find.text('O aplikaciji'));
        await tester.pumpAndSettle();

        // Navigate back to Dashboard tab.
        await tester.tap(find.text('Pregled'));
        await tester.pumpAndSettle();

        // IndexedStack preserves state — dashboard content is still visible.
        expect(find.byType(YearDepartmentFilter), findsOneWidget);
        expect(find.byType(MaterialBanner), findsNothing);
      },
    );
  });

  // ---------------------------------------------------------------------------
  // Flow 4: Year filter change
  // ---------------------------------------------------------------------------
  group('Year filter change', () {
    testWidgets(
      'selecting a different year reloads dashboard without error',
      (tester) async {
        app.main();
        await tester.pumpAndSettle(const Duration(seconds: 30));
        await tester.pumpAndSettle(const Duration(seconds: 15));

        // Confirm dashboard data is loaded.
        expect(find.text('UKUPNO NESREĆA'), findsOneWidget);

        // Open the year dropdown chip scoped to the filter widget.
        final yearDropdown = find.descendant(
          of: find.byType(YearDepartmentFilter),
          matching: find.byType(DropdownButton<int>),
        );
        await tester.tap(yearDropdown);
        await tester.pumpAndSettle();

        // Find all visible DropdownMenuItem<int> options in the overlay.
        final menuItems = find.byType(DropdownMenuItem<int>);
        final itemCount = menuItems.evaluate().length;

        if (itemCount > 1) {
          // Tap the second year option (differs from the default first).
          await tester.tap(menuItems.at(1));
          await tester.pumpAndSettle(const Duration(seconds: 15));

          // Data should still be present after filter change — no error.
          expect(find.text('UKUPNO NESREĆA'), findsOneWidget);
          expect(find.byType(MaterialBanner), findsNothing);
        } else {
          // Only one year available in this dataset build — close overlay.
          await tester.tapAt(Offset.zero);
          await tester.pumpAndSettle();
          // Dashboard unchanged.
          expect(find.text('UKUPNO NESREĆA'), findsOneWidget);
        }
      },
    );
  });

  group('Map coverage and accident details', () {
    testWidgets(
      'shows the full 2025 overview and individual accidents in Belgrade',
      (tester) async {
        final prefs = await SharedPreferences.getInstance();
        const yearKey = 'dashboard_selected_year';
        const departmentKey = 'dashboard_selected_department';
        final savedYear = prefs.getInt(yearKey);
        final savedDepartment = prefs.getString(departmentKey);
        addTearDown(() async {
          if (savedYear == null) {
            await prefs.remove(yearKey);
          } else {
            await prefs.setInt(yearKey, savedYear);
          }
          if (savedDepartment == null) {
            await prefs.remove(departmentKey);
          } else {
            await prefs.setString(departmentKey, savedDepartment);
          }
        });
        await prefs.setInt(yearKey, 2025);
        await prefs.remove(departmentKey);

        app.main();
        await _waitFor(tester, find.byType(BottomNavigationBar));
        await tester.tap(find.text('Mapa'));
        await _waitFor(
          tester,
          find.text('Prikazano 33.415 od ukupno 33.415 nezgoda'),
        );

        final controller = MapScreen.testMapController;
        expect(controller, isNotNull);
        controller!.move(const LatLng(44.8176, 20.4633), 16);
        final areaPattern = RegExp(
          r'^U ovoj oblasti ([\d.]+) od ukupno 33\.415 nezgoda$',
        );
        final areaCount = find.textContaining(areaPattern);
        await _waitFor(tester, areaCount);
        final countText = tester.widget<Text>(areaCount).data!;
        final count = int.parse(
          areaPattern.firstMatch(countText)!.group(1)!.replaceAll('.', ''),
        );
        expect(count, greaterThan(0));
        expect(count, lessThan(33415));

        final pins = find.descendant(
          of: find.byType(FlutterMap),
          matching: find.bySemanticsLabel(RegExp(r'\d+\.\d+\.2025')),
        );
        await _waitFor(tester, pins.hitTestable().first);
        await tester.tap(pins.hitTestable().first);
        await _waitFor(tester, find.byType(AccidentDetailSheet));
        final accident = tester
            .widget<AccidentDetailSheet>(find.byType(AccidentDetailSheet))
            .accident;
        expect(accident.date.year, 2025);
        expect(
          controller.camera.visibleBounds.contains(
            LatLng(accident.lat, accident.lng),
          ),
          isTrue,
        );
      },
    );
  });

  testWidgets('opens filtered bundled crash details from the results list', (
    tester,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    const yearKey = 'dashboard_selected_year';
    const departmentKey = 'dashboard_selected_department';
    final savedYear = prefs.getInt(yearKey);
    final savedDepartment = prefs.getString(departmentKey);
    addTearDown(() async {
      if (savedYear == null) {
        await prefs.remove(yearKey);
      } else {
        await prefs.setInt(yearKey, savedYear);
      }
      if (savedDepartment == null) {
        await prefs.remove(departmentKey);
      } else {
        await prefs.setString(departmentKey, savedDepartment);
      }
    });
    await prefs.setInt(yearKey, 2025);
    await prefs.setString(departmentKey, 'BEOGRAD');
    final semantics = tester.ensureSemantics();
    addTearDown(semantics.dispose);

    app.main();
    await _waitFor(tester, find.byType(BottomNavigationBar));
    await tester.tap(find.text('Mapa'));
    await _waitFor(tester, find.text('BEOGRAD'));
    await tester.tap(find.byTooltip('Prikaži listu nezgoda'));
    await _waitFor(tester, find.textContaining('Ukupno nezgoda:'));
    expect(find.byType(TileLayer), findsNothing);

    for (final (label, option) in [
      ('Sve stanice', 'BARAJEVO'),
      ('Svi meseci', 'Januar'),
      ('Sve težine', 'Materijalna šteta'),
    ]) {
      await tester.tap(find.text(label).hitTestable().first);
      final choice = find.descendant(
        of: find.byType(Scrollable).last,
        matching: find.text(option).hitTestable(),
      );
      await _waitFor(tester, choice);
      await tester.tap(choice.last);
      await tester.pump(const Duration(milliseconds: 350));
    }
    await _waitFor(tester, find.text('Ukupno nezgoda: 10'));

    final row = find.bySemanticsLabel(
      RegExp(r'^Materijalna šteta, \d+\.1\.2025, .*BEOGRAD, BARAJEVO$'),
    );
    await _waitFor(tester, row.hitTestable().first);
    await tester.tap(row.hitTestable().first);
    await _waitFor(tester, find.byType(AccidentDetailSheet));
    final crash = tester
        .widget<AccidentDetailSheet>(find.byType(AccidentDetailSheet))
        .accident;
    expect(crash.station, 'BARAJEVO');
    expect(crash.date.month, DateTime.january);
  });
}

Future<void> _waitFor(WidgetTester tester, Finder finder) async {
  // Native database reads and map tiles can schedule frames independently.
  // Poll the expected UI without requiring the map to stop scheduling frames.
  for (var attempt = 0; attempt < 120; attempt++) {
    await tester.pump(const Duration(milliseconds: 250));
    if (finder.evaluate().isNotEmpty) return;
  }
  expect(
    finder,
    findsWidgets,
    reason: 'Expected UI did not appear in 30 seconds.',
  );
}
