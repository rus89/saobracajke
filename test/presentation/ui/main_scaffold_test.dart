// ABOUTME: Widget tests for MainScaffold bottom navigation bar.
// ABOUTME: Verifies all three tabs are present and navigable.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saobracajke/core/di/repository_providers.dart';
import 'package:saobracajke/core/theme/app_theme.dart';
import 'package:saobracajke/domain/models/accident_map_cluster.dart';
import 'package:saobracajke/domain/models/accident_model.dart';
import 'package:saobracajke/domain/models/dataset_info.dart';
import 'package:saobracajke/domain/repositories/traffic_repository.dart';
import 'package:saobracajke/presentation/ui/main_scaffold.dart';
import 'package:saobracajke/presentation/ui/screens/map_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

late SharedPreferences _prefs;

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    _prefs = await SharedPreferences.getInstance();
  });

  group('MainScaffold', () {
    Widget buildSubject() {
      return ProviderScope(
        overrides: [
          repositoryProvider.overrideWithValue(_SlowRepo()),
          sharedPreferencesProvider.overrideWithValue(_prefs),
        ],
        child: MaterialApp(theme: AppTheme.dark, home: const MainScaffold()),
      );
    }

    for (final skip in [true, false]) {
      testWidgets(
        'About replay ${skip ? 'skip' : 'finish'} opens overview and preserves state',
        (tester) async {
          await _prefs.setBool('onboarding_complete', true);
          await _prefs.setStringList('dismissed_guidance', ['overview', 'map']);
          await _prefs.setInt('dashboard_selected_year', 2025);
          await tester.pumpWidget(buildSubject());
          await tester.pump();
          final stack = tester.element(find.byType(IndexedStack).first);
          final controller = MapScreen.testMapController;
          await tester.tap(find.text('O aplikaciji'));
          await tester.pump(const Duration(milliseconds: 400));
          final replay = find.text('Ponovi uvod');
          await tester.ensureVisible(replay);
          await tester.tap(replay);
          await tester.pump(const Duration(milliseconds: 400));
          await tester.pump(const Duration(milliseconds: 400));
          expect(find.text('Dobrodošli'), findsOneWidget);
          if (!skip) {
            for (var page = 0; page < 3; page++) {
              await tester.tap(find.text('Dalje'));
              await tester.pump();
              await tester.pump(const Duration(milliseconds: 400));
            }
          }
          await tester.tap(find.text(skip ? 'Preskoči' : 'Počni'));
          for (var frame = 0; frame < 10; frame++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          expect(tester.element(find.byType(IndexedStack).first), same(stack));
          expect(MapScreen.testMapController, same(controller));
          expect(
            tester
                .widget<NavigationBar>(find.byType(NavigationBar))
                .selectedIndex,
            0,
          );
          expect(_prefs.getBool('onboarding_complete'), true);
          expect(_prefs.getStringList('dismissed_guidance'), isNull);
          expect(_prefs.getInt('dashboard_selected_year'), 2025);
          await tester.tap(find.text('Mapa'));
          await tester.pump(const Duration(milliseconds: 400));
          await tester.pump();
          expect(
            tester
                .widget<NavigationBar>(find.byType(NavigationBar))
                .selectedIndex,
            1,
          );
          expect(find.text('Grupe, lokacije i lista'), findsOneWidget);
          await tester.tap(find.byTooltip('Sakrij savet'));
          await tester.pump(const Duration(milliseconds: 400));
          await tester.tap(find.byTooltip('Pomoć za mapu i listu'));
          await tester.pump(const Duration(milliseconds: 400));
          expect(
            find.textContaining('podloga mape zahteva internet'),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets('Android back closes replay and retains the About tab', (
      tester,
    ) async {
      await _prefs.setBool('onboarding_complete', true);
      await tester.pumpWidget(buildSubject());
      await tester.pump();
      await tester.tap(find.text('O aplikaciji'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.ensureVisible(find.text('Ponovi uvod'));
      await tester.tap(find.text('Ponovi uvod'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Dalje'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Dobrodošli'), findsNothing);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        2,
      );
      expect(_prefs.getBool('onboarding_complete'), true);
    });

    testWidgets('shows three bottom navigation tabs', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(buildSubject());
      await tester.pump();

      expect(find.text('Pregled'), findsAtLeastNWidgets(1));
      expect(find.text('Mapa'), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(NavigationDestination), findsNWidgets(3));
      expect(find.text('O aplikaciji'), findsOneWidget);
    });

    testWidgets(
      'switching Material destinations keeps the map and stack state',
      (tester) async {
        await tester.pumpWidget(buildSubject());
        await tester.pump();
        final stack = tester.element(find.byType(IndexedStack).first);
        final controller = MapScreen.testMapController;
        for (final (label, index) in [
          ('Mapa', 1),
          ('O aplikaciji', 2),
          ('Pregled', 0),
        ]) {
          await tester.tap(
            find.descendant(
              of: find.byType(NavigationBar),
              matching: find.text(label),
            ),
          );
          await tester.pump(const Duration(milliseconds: 400));
          expect(
            tester
                .widget<NavigationBar>(find.byType(NavigationBar))
                .selectedIndex,
            index,
          );
          expect(tester.element(find.byType(IndexedStack).first), same(stack));
          expect(MapScreen.testMapController, same(controller));
        }
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('Material navigation fits a narrow screen with large text', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: buildSubject(),
        ),
      );
      await tester.pump();
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('about remains accessible when dashboard data fails', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            repositoryProvider.overrideWithValue(_FailingRepo()),
            sharedPreferencesProvider.overrideWithValue(_prefs),
          ],
          child: MaterialApp(theme: AppTheme.dark, home: const MainScaffold()),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('O aplikaciji'));
      await tester.pumpAndSettle();
      expect(find.text('Serbia Open Data'), findsOneWidget);
      expect(find.text('Sve aplikacije'), findsOneWidget);
    });

    testWidgets('about tab shows about screen', (WidgetTester tester) async {
      await tester.pumpWidget(buildSubject());
      await tester.pump();

      await tester.tap(find.text('O aplikaciji'));
      await tester.pump();

      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        2,
      );
      // The about screen should show the app name
      expect(find.text('Saobracajke'), findsOneWidget);
    });
  });
}

/// Repo that never completes — keeps the notifier in loading state.
class _SlowRepo implements TrafficRepository {
  @override
  Future<List<String>> getAccidentStations(
    int year, {
    String? department,
  }) async => [];

  @override
  Future<int> getAccidentResultCount(AccidentFilters filters) async => 0;

  @override
  Future<List<AccidentModel>> getAccidentResults(
    AccidentFilters filters, {
    required int offset,
    required int limit,
  }) async => [];

  @override
  Future<List<AccidentMapCluster>> getAccidentMapClusters(
    int year, {
    String? department,
    String? station,
    int? month,
    String? severity,
    required double cellSize,
    AccidentMapBounds? bounds,
  }) => throw UnimplementedError();

  @override
  Future<List<AccidentModel>> getAccidentMapPins(
    int year, {
    String? department,
    String? station,
    int? month,
    String? severity,
    required AccidentMapBounds bounds,
  }) => throw UnimplementedError();

  @override
  Future<DatasetInfo?> getDatasetInfo() async => null;

  @override
  Future<List<String>> getDepartments() => Completer<List<String>>().future;

  @override
  Future<List<int>> getAvailableYears() => Completer<List<int>>().future;

  @override
  Future<int> getTotalAccidentsForYear(int year, {String? department}) =>
      Completer<int>().future;

  @override
  Future<Map<String, int>> getAccidentTypeCountsForYear(
    int year, {
    String? department,
  }) => Completer<Map<String, int>>().future;

  @override
  Future<Map<String, int>> getTopCitiesForYear(
    int year, {
    String? department,
  }) => Completer<Map<String, int>>().future;

  @override
  Future<Map<String, int>> getAccidentsBySeasonForYear(
    int year, {
    String? department,
  }) => Completer<Map<String, int>>().future;

  @override
  Future<Map<String, int>> getAccidentsByTimeOfDayForYear(
    int year, {
    String? department,
  }) => Completer<Map<String, int>>().future;

  @override
  Future<Map<String, int>> getAccidentsByWeekendForYear(
    int year, {
    String? department,
  }) => Completer<Map<String, int>>().future;

  @override
  Future<Map<int, int>> getAccidentsByMonthForYear(
    int year, {
    String? department,
  }) => Completer<Map<int, int>>().future;

  @override
  Future<Map<String, Map<int, int>>> getAccidentTypesByMonthForYear(
    int year, {
    String? department,
  }) => Completer<Map<String, Map<int, int>>>().future;

  @override
  Future<Map<String, int>> getAccidentsByStationForDepartment(
    int year,
    String department,
  ) => Completer<Map<String, int>>().future;

  @override
  Future<List<AccidentModel>> getAccidents({
    DateTime? startDate,
    DateTime? endDate,
    String? department,
    String? station,
    String? keyword,
  }) => Completer<List<AccidentModel>>().future;
}

class _FailingRepo extends _SlowRepo {
  @override
  Future<List<String>> getDepartments() async =>
      throw StateError('unavailable');
  @override
  Future<List<int>> getAvailableYears() async =>
      throw StateError("unavailable");
}
