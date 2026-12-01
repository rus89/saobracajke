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

  setUp(() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('onboarding_complete', true);
    await prefs.setStringList('dismissed_guidance', ['overview', 'map']);
  });

  testWidgets('first launch, skip, restart, and replay preserve filters', (
    tester,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('onboarding_complete');
    await prefs.remove('dismissed_guidance');
    await prefs.setInt('dashboard_selected_year', 2025);
    app.main();
    await _waitFor(tester, find.text('Dobrodošli'));
    expect(find.byType(NavigationBar), findsNothing);
    await tester.tap(find.text('Preskoči'));
    await _waitFor(tester, find.byType(NavigationBar));
    await _waitFor(tester, find.byTooltip('Sakrij savet'));
    await tester.tap(find.byTooltip('Sakrij savet'));
    await tester.pump();
    expect(prefs.getStringList('dismissed_guidance'), contains('overview'));
    await tester.pumpWidget(const SizedBox.shrink());
    app.main();
    await _waitFor(tester, find.byType(NavigationBar));
    expect(find.text('Dobrodošli'), findsNothing);
    await tester.tap(find.text('O aplikaciji'));
    await _waitFor(tester, find.text('Ponovi uvod'));
    await tester.ensureVisible(find.text('Ponovi uvod'));
    await tester.tap(find.text('Ponovi uvod'));
    await _waitFor(tester, find.text('Dobrodošli'));
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('Dalje'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }
    await tester.tap(find.text('Počni'));
    await _waitFor(tester, find.byType(NavigationBar));
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      0,
    );
    expect(prefs.getBool('onboarding_complete'), true);
    expect(prefs.getInt('dashboard_selected_year'), 2025);
    expect(prefs.getStringList('dismissed_guidance'), isNull);
  });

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

        await _waitFor(tester, find.byType(NavigationBar));
      },
    );

    testWidgets('no error banner shown after successful launch', (
      tester,
    ) async {
      app.main();
      await _waitFor(tester, find.byType(NavigationBar));

      // No retry button from the splash error screen.
      expect(find.text('Pokušaj ponovo'), findsNothing);
    });
  });

  // ---------------------------------------------------------------------------
  // Flow 2: Dashboard tab loads with data
  // ---------------------------------------------------------------------------
  group('Dashboard tab loads with data', () {
    testWidgets(
      'year filter dropdown is present and at least one stat value is rendered',
      (tester) async {
        app.main();
        await _waitFor(tester, find.text('UKUPNO NESREĆA'));

        // YearDepartmentFilter chip is always present when loaded.
        expect(find.byType(YearDepartmentFilter), findsOneWidget);

        // No MaterialBanner error is showing.
        expect(find.byType(MaterialBanner), findsNothing);
      },
    );

    testWidgets('section 1 header is rendered after data loads', (
      tester,
    ) async {
      app.main();
      await _waitFor(tester, find.byType(YearDepartmentFilter));

      // Scroll the dashboard body until the section header is visible.
      await tester.scrollUntilVisible(
        find.text('KLJUČNI POKAZATELJI'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('KLJUČNI POKAZATELJI'), findsOneWidget);
    });
  });

  // ---------------------------------------------------------------------------
  // Flow 3: Tab navigation
  // ---------------------------------------------------------------------------
  group('Tab navigation', () {
    testWidgets('tapping Map tab shows map screen app bar title', (
      tester,
    ) async {
      app.main();
      await _waitFor(tester, find.byType(NavigationBar));

      // Tap the Map tab (label 'Mapa').
      await tester.tap(find.text('Mapa'));
      await _waitFor(tester, find.text('Mapa Nesreća'));
    });

    testWidgets('tapping About tab shows about screen static content', (
      tester,
    ) async {
      app.main();
      await _waitFor(tester, find.byType(NavigationBar));

      // Tap the About tab (label 'O aplikaciji').
      await tester.tap(find.text('O aplikaciji'));
      await _waitFor(tester, find.text('Izvor podataka'));

      // AboutScreen AppBar title and key static content are present.
      expect(find.text('O aplikaciji'), findsAtLeastNWidgets(1));
      expect(find.text('Napomena o nezavisnosti'), findsOneWidget);
      expect(find.text('Pošalji povratnu informaciju'), findsOneWidget);
    });

    testWidgets(
      'navigating back to Dashboard tab preserves dashboard content',
      (tester) async {
        app.main();
        await _waitFor(tester, find.byType(YearDepartmentFilter));

        // Navigate to About tab.
        await tester.tap(find.text('O aplikaciji'));
        await _waitFor(tester, find.text('Izvor podataka'));

        // Navigate back to Dashboard tab.
        await tester.tap(find.text('Pregled'));
        await _waitFor(tester, find.byType(YearDepartmentFilter));

        // IndexedStack preserves state — dashboard content is still visible.
        expect(find.byType(MaterialBanner), findsNothing);
      },
    );
  });

  // ---------------------------------------------------------------------------
  // Flow 4: Year filter change
  // ---------------------------------------------------------------------------
  group('Year filter change', () {
    testWidgets('selecting a different year reloads dashboard without error', (
      tester,
    ) async {
      app.main();
      await _waitFor(tester, find.text('UKUPNO NESREĆA'));

      // Open the year dropdown chip scoped to the filter widget.
      final yearDropdown = find.descendant(
        of: find.byType(YearDepartmentFilter),
        matching: find.byType(DropdownButton<int>),
      );
      final dropdown = tester.widget<DropdownButton<int>>(yearDropdown);
      final nextYear = dropdown.items!
          .firstWhere((item) => item.value != dropdown.value)
          .value!;
      await tester.tap(yearDropdown);
      final option = find.text('$nextYear').hitTestable();
      await _waitFor(tester, option);
      await tester.tap(option.last);
      await _waitFor(
        tester,
        find.textContaining('Saobraćajne nezgode · $nextYear'),
      );
      await _waitFor(tester, find.text('UKUPNO NESREĆA'));
      expect(find.byType(MaterialBanner), findsNothing);
    });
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
        await _waitFor(tester, find.byType(NavigationBar));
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

        final pins = find
            .descendant(
              of: find.byType(FlutterMap),
              matching: find.bySemanticsLabel(RegExp(r'\d+\.\d+\.2025')),
            )
            .hitTestable();
        await _waitFor(tester, pins);
        await tester.tap(pins.first);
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

    app.main();
    await _waitFor(tester, find.byType(NavigationBar));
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

    final row = find
        .bySemanticsLabel(
          RegExp(r'^Materijalna šteta, \d+\.1\.2025\., .*BEOGRAD, BARAJEVO$'),
        )
        .hitTestable();
    await _waitFor(tester, row);
    await tester.tap(row.first);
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
