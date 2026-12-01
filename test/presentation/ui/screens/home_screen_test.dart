// ABOUTME: Widget tests for the dashboard home screen and its three section widgets.
// ABOUTME: Tests loading, error, data states, filter presence, and section content rendering.
import 'dart:async';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saobracajke/core/di/repository_providers.dart';
import 'package:saobracajke/core/theme/app_theme.dart';
import 'package:saobracajke/domain/accident_types.dart';
import 'package:saobracajke/domain/models/accident_map_cluster.dart';
import 'package:saobracajke/domain/models/accident_model.dart';
import 'package:saobracajke/domain/models/dataset_info.dart';
import 'package:saobracajke/domain/repositories/traffic_repository.dart';
import 'package:saobracajke/presentation/ui/screens/home_screen.dart';
import 'package:saobracajke/presentation/ui/widgets/dashboard/section_one_header.dart';
import 'package:saobracajke/presentation/ui/widgets/delta_badge.dart';
import 'package:shared_preferences/shared_preferences.dart';

late SharedPreferences _prefs;

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    _prefs = await SharedPreferences.getInstance();
  });

  group('HomeScreen', () {
    testWidgets('shows progress indicator while loading', (
      WidgetTester tester,
    ) async {
      final repo = _SlowRepo();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            repositoryProvider.overrideWithValue(repo),
            sharedPreferencesProvider.overrideWithValue(_prefs),
          ],
          child: const MaterialApp(home: HomeScreen()),
        ),
      );

      // First frame: notifier starts async build, should show loading
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('shows error message and retry button when loading fails', (
      WidgetTester tester,
    ) async {
      final repo = _FailingRepo();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            repositoryProvider.overrideWithValue(repo),
            sharedPreferencesProvider.overrideWithValue(_prefs),
          ],
          child: const MaterialApp(home: HomeScreen()),
        ),
      );

      await _waitForSettle(tester);

      expect(find.text('Pokušaj ponovo'), findsOneWidget);
      expect(find.byIcon(Icons.error_outline), findsOneWidget);
      expect(find.text('Podatke nije moguće učitati.'), findsOneWidget);
      expect(find.textContaining('Database unavailable'), findsNothing);
    });

    testWidgets('retry button triggers reload after error', (
      WidgetTester tester,
    ) async {
      final repo = _FailingRepo();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            repositoryProvider.overrideWithValue(repo),
            sharedPreferencesProvider.overrideWithValue(_prefs),
          ],
          child: const MaterialApp(home: HomeScreen()),
        ),
      );

      await _waitForSettle(tester);
      expect(find.text('Pokušaj ponovo'), findsOneWidget);

      // Tap retry — still fails, so error should remain
      await tester.tap(find.text('Pokušaj ponovo'));
      await _waitForSettle(tester);
      expect(find.text('Pokušaj ponovo'), findsOneWidget);
    });

    testWidgets('renders all three sections with data', (
      WidgetTester tester,
    ) async {
      final repo = _FakeRepo();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            repositoryProvider.overrideWithValue(repo),
            sharedPreferencesProvider.overrideWithValue(_prefs),
          ],
          child: const MaterialApp(home: HomeScreen()),
        ),
      );

      await _waitForSettle(tester);

      expect(find.text('KLJUČNI POKAZATELJI'), findsOneWidget);
      expect(find.text('TRENDOVI'), findsOneWidget);
      expect(find.text('VREMENSKA DISTRIBUCIJA'), findsOneWidget);
    });

    testWidgets('renders app bar title', (WidgetTester tester) async {
      final repo = _FakeRepo();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            repositoryProvider.overrideWithValue(repo),
            sharedPreferencesProvider.overrideWithValue(_prefs),
          ],
          child: const MaterialApp(home: HomeScreen()),
        ),
      );

      await _waitForSettle(tester);

      expect(find.text('Pregled'), findsOneWidget);
      expect(find.text('Saobraćajne nezgode · 2023'), findsOneWidget);
      expect(find.text('1.500'), findsOneWidget);
      expect(find.textContaining('Izvor: MUP · data.gov.rs'), findsOneWidget);
    });

    testWidgets('filter dropdowns are present with data state', (
      WidgetTester tester,
    ) async {
      final repo = _FakeRepo();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            repositoryProvider.overrideWithValue(repo),
            sharedPreferencesProvider.overrideWithValue(_prefs),
          ],
          child: const MaterialApp(home: HomeScreen()),
        ),
      );

      await _waitForSettle(tester);

      // Year and department filter chips
      expect(find.byType(DropdownButton<int>), findsOneWidget);
      expect(find.byType(DropdownButton<String?>), findsOneWidget);
    });
  });

  group('SectionOneHeader via HomeScreen', () {
    testWidgets('displays total accident count', (WidgetTester tester) async {
      final repo = _FakeRepo();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            repositoryProvider.overrideWithValue(repo),
            sharedPreferencesProvider.overrideWithValue(_prefs),
          ],
          child: const MaterialApp(home: HomeScreen()),
        ),
      );

      await _waitForSettle(tester);

      // Total accidents: 1500 -> formatted as "1.500"
      expect(find.text('1.500'), findsOneWidget);
      expect(find.text('UKUPNO NESREĆA'), findsOneWidget);
    });

    testWidgets('displays year-over-year delta', (WidgetTester tester) async {
      final repo = _FakeRepo();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            repositoryProvider.overrideWithValue(repo),
            sharedPreferencesProvider.overrideWithValue(_prefs),
          ],
          child: const MaterialApp(home: HomeScreen()),
        ),
      );

      await _waitForSettle(tester);

      // Delta: 1500 - 1600 = -100
      expect(find.text('-100'), findsOneWidget);
      expect(find.text('u odnosu na prošlu godinu'), findsOneWidget);
    });

    testWidgets(
      'displays mini-stat cards for injuries, fatalities, material damage',
      (WidgetTester tester) async {
        final repo = _FakeRepo();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              repositoryProvider.overrideWithValue(repo),
              sharedPreferencesProvider.overrideWithValue(_prefs),
            ],
            child: const MaterialApp(home: HomeScreen()),
          ),
        );

        await _waitForSettle(tester);

        expect(find.text('Nezgode sa povređenima'), findsOneWidget);
        expect(find.text('Nezgode sa poginulima'), findsOneWidget);
        expect(find.text('MAT. ŠTETA'), findsOneWidget);

        // Mini-stat counts: injuries=400, fatalities=50, materialDamage=1.050
        expect(find.text('400'), findsOneWidget);
        expect(find.text('50'), findsOneWidget);
        expect(find.text('1.050'), findsOneWidget);

        // Mini-stat deltas: injuries 400-450=-50, fatalities 50-60=-10,
        // materialDamage 1050-1090=-40
        expect(find.text('-50'), findsOneWidget);
        expect(find.text('-10'), findsOneWidget);
        expect(find.text('-40'), findsOneWidget);
      },
    );
  });

  group('SectionTwoCharts via HomeScreen', () {
    testWidgets('displays monthly chart title', (WidgetTester tester) async {
      final repo = _FakeRepo();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            repositoryProvider.overrideWithValue(repo),
            sharedPreferencesProvider.overrideWithValue(_prefs),
          ],
          child: const MaterialApp(home: HomeScreen()),
        ),
      );

      await _waitForSettle(tester);

      expect(find.text('Nesreće po mesecima'), findsOneWidget);
    });

    testWidgets('displays type monthly chart title and legend labels', (
      WidgetTester tester,
    ) async {
      final repo = _FakeRepo();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            repositoryProvider.overrideWithValue(repo),
            sharedPreferencesProvider.overrideWithValue(_prefs),
          ],
          child: const MaterialApp(home: HomeScreen()),
        ),
      );

      await _waitForSettle(tester);

      expect(find.text('Nesreće po tipu po mesecima'), findsOneWidget);

      // Legend labels from typeMonthlyAccidents keys
      expect(find.text(AccidentTypes.fatalities), findsOneWidget);
      expect(find.text(AccidentTypes.injuriesDisplayLabel), findsOneWidget);
      expect(find.text('Materijalna šteta'), findsOneWidget);
    });
  });

  group('SectionThreeTemporal via HomeScreen', () {
    testWidgets('displays season chart title', (WidgetTester tester) async {
      final repo = _FakeRepo();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            repositoryProvider.overrideWithValue(repo),
            sharedPreferencesProvider.overrideWithValue(_prefs),
          ],
          child: const MaterialApp(home: HomeScreen()),
        ),
      );

      await _waitForSettle(tester);

      expect(find.text('Nesreće po godišnjim dobima'), findsOneWidget);
      final pie = tester.widget<PieChart>(find.byType(PieChart).first);
      expect(pie.data.sections.first.title, '26,7%');
    });

    testWidgets('displays weekend chart title', (WidgetTester tester) async {
      final repo = _FakeRepo();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            repositoryProvider.overrideWithValue(repo),
            sharedPreferencesProvider.overrideWithValue(_prefs),
          ],
          child: const MaterialApp(home: HomeScreen()),
        ),
      );

      await _waitForSettle(tester);

      expect(find.text('Nesreće: Radni dani i vikend'), findsOneWidget);
    });

    testWidgets('displays time of day chart title', (
      WidgetTester tester,
    ) async {
      final repo = _FakeRepo();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            repositoryProvider.overrideWithValue(repo),
            sharedPreferencesProvider.overrideWithValue(_prefs),
          ],
          child: const MaterialApp(home: HomeScreen()),
        ),
      );

      await _waitForSettle(tester);

      expect(find.text('Nesreće po delu dana'), findsOneWidget);
    });

    testWidgets('displays season legend items with counts', (
      WidgetTester tester,
    ) async {
      final repo = _FakeRepo();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            repositoryProvider.overrideWithValue(repo),
            sharedPreferencesProvider.overrideWithValue(_prefs),
          ],
          child: const MaterialApp(home: HomeScreen()),
        ),
      );

      await _waitForSettle(tester);

      expect(find.text('Proleće'), findsOneWidget);
      expect(find.text('Leto'), findsOneWidget);
      expect(find.text('Jesen'), findsOneWidget);
      expect(find.text('Zima'), findsOneWidget);

      // Season counts rendered as "$count nesreća" (only check values
      // unique to this section to avoid collisions with other sections)
      expect(find.text('450 nesreća'), findsOneWidget);
      expect(find.text('350 nesreća'), findsOneWidget);
    });

    testWidgets('displays weekend legend items with counts', (
      WidgetTester tester,
    ) async {
      final repo = _FakeRepo();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            repositoryProvider.overrideWithValue(repo),
            sharedPreferencesProvider.overrideWithValue(_prefs),
          ],
          child: const MaterialApp(home: HomeScreen()),
        ),
      );

      await _waitForSettle(tester);

      expect(find.text('Radni dan'), findsOneWidget);
      expect(find.text('Vikend'), findsOneWidget);

      // Weekend counts rendered as "$count nesreća"
      expect(find.text('1.100 nesreća'), findsOneWidget);
    });

    testWidgets('displays time of day legend items with counts', (
      WidgetTester tester,
    ) async {
      final repo = _FakeRepo();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            repositoryProvider.overrideWithValue(repo),
            sharedPreferencesProvider.overrideWithValue(_prefs),
          ],
          child: const MaterialApp(home: HomeScreen()),
        ),
      );

      await _waitForSettle(tester);

      expect(find.text('Jutro'), findsOneWidget);
      expect(find.text('Podne'), findsOneWidget);
      expect(find.text('Veče'), findsOneWidget);
      expect(find.text('Noć'), findsOneWidget);

      // Time-of-day count unique to this section
      expect(find.text('500 nesreća'), findsOneWidget);
    });
  });

  group('HomeScreen responsive dark layout', () {
    for (final size in <Size>[
      const Size(320, 740),
      const Size(392, 852),
      const Size(411, 891),
      const Size(600, 960),
      const Size(1280, 720),
    ]) {
      for (final textScale in <double>[1, 2]) {
        testWidgets(
          '${size.width.toInt()} wide at ${textScale}x text fits and aligns metrics',
          (tester) async {
            tester.view.devicePixelRatio = 1;
            tester.view.physicalSize = size;
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);
            await _prefs.setInt('dashboard_selected_year', 2026);
            await tester.pumpWidget(
              ProviderScope(
                overrides: [
                  repositoryProvider.overrideWithValue(_ResponsiveRepo()),
                  sharedPreferencesProvider.overrideWithValue(_prefs),
                ],
                child: MaterialApp(
                  theme: AppTheme.dark,
                  builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(
                      context,
                    ).copyWith(textScaler: TextScaler.linear(textScale)),
                    child: child!,
                  ),
                  home: const HomeScreen(),
                ),
              ),
            );
            await _waitForSettle(tester);

            expect(tester.takeException(), isNull);
            expect(find.text('Pregled'), findsOneWidget);
            expect(
              find.text('Saobraćajne nezgode · 2026 (do 31.10.)'),
              findsOneWidget,
            );
            expect(
              find.textContaining('Obuhvat podataka: 1.1.2015. – 31.10.2026.'),
              findsOneWidget,
            );
            expect(find.text('KLJUČNI POKAZATELJI'), findsOneWidget);
            expect(find.text('u odnosu na jan–okt 2025'), findsOneWidget);
            expect(find.text('33.415'), findsOneWidget);

            final header = tester.getRect(find.byType(SectionOneHeader));
            expect(header.left, greaterThanOrEqualTo(0));
            expect(header.right, lessThanOrEqualTo(size.width));
            expect(header.width, lessThanOrEqualTo(1000));
            expect(header.center.dx, closeTo(size.width / 2, 1));

            const labels = [
              'Nezgode sa povređenima',
              'Nezgode sa poginulima',
              'MAT. ŠTETA',
            ];
            const counts = ['12.345', '567', '20.503'];
            const icons = [
              Icons.personal_injury,
              Icons.heart_broken,
              Icons.build,
            ];
            final cards = [
              for (final label in labels) tester.getRect(_metricCard(label)),
            ];
            final stacked = cards[1].top > cards[0].bottom;
            if (size.width < 520) {
              expect(stacked, isTrue);
            } else if (textScale == 1) {
              expect(stacked, isFalse);
            }
            for (var i = 0; i < cards.length; i++) {
              final card = cards[i];
              expect(card.width, closeTo(cards.first.width, 1));
              expect(card.left, greaterThanOrEqualTo(header.left));
              expect(card.right, lessThanOrEqualTo(header.right));
              final count = tester.getRect(find.text(counts[i]));
              final label = tester.getRect(find.text(labels[i]));
              expect(card.contains(count.topLeft), isTrue);
              expect(card.contains(count.bottomRight), isTrue);
              expect(card.contains(label.topLeft), isTrue);
              expect(card.contains(label.bottomRight), isTrue);
              if (stacked) {
                expect(card.left, closeTo(header.left, 1));
                expect(card.right, closeTo(header.right, 1));
                if (i > 0) {
                  expect(card.top, greaterThan(cards[i - 1].bottom));
                }
                final icon = tester.getRect(find.byIcon(icons[i]));
                expect(label.left, greaterThan(icon.right));
                if (textScale == 1) {
                  expect(count.left, closeTo(label.left, 1));
                }
              } else {
                expect(card.height, closeTo(cards.first.height, 1));
                expect(card.top, closeTo(cards.first.top, 1));
                expect(card.bottom, closeTo(cards.first.bottom, 1));
                if (i > 0) {
                  expect(card.left, greaterThan(cards[i - 1].right));
                }
              }
            }

            for (final pie in tester.widgetList<PieChart>(
              find.byType(PieChart),
            )) {
              final viewport = tester.getSize(find.byWidget(pie));
              expect(pie.data.sections, isNotEmpty);
              for (final section in pie.data.sections) {
                expect(
                  section.radius * 2,
                  lessThanOrEqualTo(viewport.shortestSide),
                );
              }
            }
            const monthLabels = {
              'Jan',
              'Feb',
              'Mar',
              'Apr',
              'Maj',
              'Jun',
              'Jul',
              'Avg',
              'Sep',
              'Okt',
              'Nov',
              'Nov*',
              'Dec',
              'Dec*',
            };
            for (final chart in find.byType(LineChart).evaluate()) {
              final labels = find.descendant(
                of: find.byWidget(chart.widget),
                matching: find.byWidgetPredicate(
                  (widget) =>
                      widget is Text && monthLabels.contains(widget.data),
                ),
              );
              final bounds = [
                for (final label in labels.evaluate())
                  tester.getRect(find.byWidget(label.widget)),
              ]..sort((a, b) => a.left.compareTo(b.left));
              expect(bounds.length, greaterThanOrEqualTo(2));
              for (var i = 1; i < bounds.length; i++) {
                expect(
                  bounds[i].left,
                  greaterThanOrEqualTo(bounds[i - 1].right),
                );
              }
            }

            await tester.drag(
              find.byType(SingleChildScrollView).first,
              const Offset(0, -10000),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  });

  group('HomeScreen partial year coverage', () {
    testWidgets(
      'opens on the last complete year and marks the partial newest year',
      (WidgetTester tester) async {
        final repo = _PartialYearRepo();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              repositoryProvider.overrideWithValue(repo),
              sharedPreferencesProvider.overrideWithValue(_prefs),
            ],
            child: const MaterialApp(home: HomeScreen()),
          ),
        );
        await _waitForSettle(tester);

        expect(find.text('Saobraćajne nezgode · 2025'), findsOneWidget);
        expect(find.textContaining('Nema podataka'), findsNothing);

        await tester.tap(find.byType(DropdownButton<int>));
        await tester.pumpAndSettle();
        expect(find.text('delimično'), findsAtLeastNWidgets(1));

        await tester.tap(find.text('2026').last);
        await tester.pumpAndSettle();
        await _waitForSettle(tester);

        expect(
          find.text('Saobraćajne nezgode · 2026 (do 31.10.)'),
          findsOneWidget,
        );
        expect(find.text('u odnosu na jan–okt 2025'), findsOneWidget);
        expect(find.text('* Nema podataka: Nov, Dec'), findsNWidgets(2));
      },
    );

    testWidgets('hides every 2016 delta based on incomplete 2015 data', (
      tester,
    ) async {
      await _prefs.setInt('dashboard_selected_year', 2016);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            repositoryProvider.overrideWithValue(_IncompleteHistoricalRepo()),
            sharedPreferencesProvider.overrideWithValue(_prefs),
          ],
          child: const MaterialApp(home: HomeScreen()),
        ),
      );
      await _waitForSettle(tester);

      expect(find.text('Saobraćajne nezgode · 2016'), findsOneWidget);
      expect(find.text('1.200'), findsOneWidget);
      expect(find.byType(DeltaBadge), findsNothing);
      final comparisonSemantics = find.bySemanticsLabel(
        RegExp(r'trend .*last year|u odnosu na prošlu godinu'),
      );
      expect(comparisonSemantics, findsNothing);

      await tester.tap(find.byType(DropdownButton<int>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('2017').last);
      await _waitForSettle(tester);

      expect(find.byType(DeltaBadge), findsNWidgets(4));
      expect(comparisonSemantics, findsAtLeastNWidgets(1));
    });
  });
}

/// Pumps frames until async providers settle.
/// Pumps frames until async providers settle.
Future<void> _waitForSettle(WidgetTester tester) async {
  for (var i = 0; i < 50; i++) {
    await tester.pump(const Duration(milliseconds: 50));
    await tester.runAsync(
      () => Future.delayed(const Duration(milliseconds: 20)),
    );
  }
}

/// Repo that never completes — keeps the notifier in loading state.
/// Uses Completers so no timers are left pending after test teardown.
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

/// Repo that always throws — puts the notifier in error state.
class _FailingRepo implements TrafficRepository {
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
  Future<List<String>> getDepartments() async =>
      throw Exception('Database unavailable');

  @override
  Future<List<int>> getAvailableYears() async =>
      throw Exception('Database unavailable');

  @override
  Future<int> getTotalAccidentsForYear(int year, {String? department}) async =>
      throw Exception('Database unavailable');

  @override
  Future<Map<String, int>> getAccidentTypeCountsForYear(
    int year, {
    String? department,
  }) async => throw Exception('Database unavailable');

  @override
  Future<Map<String, int>> getTopCitiesForYear(
    int year, {
    String? department,
  }) async => throw Exception('Database unavailable');

  @override
  Future<Map<String, int>> getAccidentsBySeasonForYear(
    int year, {
    String? department,
  }) async => throw Exception('Database unavailable');

  @override
  Future<Map<String, int>> getAccidentsByTimeOfDayForYear(
    int year, {
    String? department,
  }) async => throw Exception('Database unavailable');

  @override
  Future<Map<String, int>> getAccidentsByWeekendForYear(
    int year, {
    String? department,
  }) async => throw Exception('Database unavailable');

  @override
  Future<Map<int, int>> getAccidentsByMonthForYear(
    int year, {
    String? department,
  }) async => throw Exception('Database unavailable');

  @override
  Future<Map<String, Map<int, int>>> getAccidentTypesByMonthForYear(
    int year, {
    String? department,
  }) async => throw Exception('Database unavailable');

  @override
  Future<Map<String, int>> getAccidentsByStationForDepartment(
    int year,
    String department,
  ) async => throw Exception('Database unavailable');

  @override
  Future<List<AccidentModel>> getAccidents({
    DateTime? startDate,
    DateTime? endDate,
    String? department,
    String? station,
    String? keyword,
  }) async => throw Exception('Database unavailable');
}

/// Repo returning realistic sample data for all dashboard queries.
class _FakeRepo implements TrafficRepository {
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
  Future<List<String>> getDepartments() async => ['PU Beograd', 'PU Novi Sad'];

  @override
  Future<List<int>> getAvailableYears() async => [2023, 2022];

  @override
  Future<int> getTotalAccidentsForYear(int year, {String? department}) async {
    if (year == 2023) return 1500;
    return 1600; // prev year for delta calculation
  }

  @override
  Future<Map<String, int>> getAccidentTypeCountsForYear(
    int year, {
    String? department,
  }) async {
    if (year == 2023) {
      return {
        AccidentTypes.fatalities: 50,
        AccidentTypes.injuries: 400,
        AccidentTypes.materialDamage: 1050,
      };
    }
    return {
      AccidentTypes.fatalities: 60,
      AccidentTypes.injuries: 450,
      AccidentTypes.materialDamage: 1090,
    };
  }

  @override
  Future<Map<String, int>> getTopCitiesForYear(
    int year, {
    String? department,
  }) async => {'Beograd': 500, 'Novi Sad': 200};

  @override
  Future<Map<String, int>> getAccidentsBySeasonForYear(
    int year, {
    String? department,
  }) async => {'Proleće': 400, 'Leto': 450, 'Jesen': 350, 'Zima': 300};

  @override
  Future<Map<String, int>> getAccidentsByTimeOfDayForYear(
    int year, {
    String? department,
  }) async => {'Jutro': 300, 'Podne': 500, 'Veče': 400, 'Noć': 300};

  @override
  Future<Map<String, int>> getAccidentsByWeekendForYear(
    int year, {
    String? department,
  }) async => {'Radni dan': 1100, 'Vikend': 400};

  @override
  Future<Map<int, int>> getAccidentsByMonthForYear(
    int year, {
    String? department,
  }) async => {
    1: 120,
    2: 110,
    3: 130,
    4: 125,
    5: 140,
    6: 150,
    7: 135,
    8: 130,
    9: 120,
    10: 115,
    11: 110,
    12: 115,
  };

  @override
  Future<Map<String, Map<int, int>>> getAccidentTypesByMonthForYear(
    int year, {
    String? department,
  }) async => {
    AccidentTypes.fatalities: {
      1: 4,
      2: 3,
      3: 5,
      4: 4,
      5: 5,
      6: 6,
      7: 5,
      8: 4,
      9: 3,
      10: 4,
      11: 3,
      12: 4,
    },
    AccidentTypes.injuries: {
      1: 30,
      2: 28,
      3: 35,
      4: 33,
      5: 38,
      6: 40,
      7: 36,
      8: 34,
      9: 30,
      10: 32,
      11: 30,
      12: 34,
    },
    AccidentTypes.materialDamage: {
      1: 86,
      2: 79,
      3: 90,
      4: 88,
      5: 97,
      6: 104,
      7: 94,
      8: 92,
      9: 87,
      10: 79,
      11: 77,
      12: 77,
    },
  };

  @override
  Future<Map<String, int>> getAccidentsByStationForDepartment(
    int year,
    String department,
  ) async => {};

  @override
  Future<List<AccidentModel>> getAccidents({
    DateTime? startDate,
    DateTime? endDate,
    String? department,
    String? station,
    String? keyword,
  }) async => [];
}

/// Repo exposing a dataset whose newest year (2026) is partial.
class _PartialYearRepo extends _FakeRepo {
  @override
  Future<List<int>> getAvailableYears() async => [2026, 2025];

  @override
  Future<DatasetInfo?> getDatasetInfo() async => DatasetInfo(
    version: '2026-11',
    firstDate: DateTime(2015, 1, 1),
    latestDate: DateTime(2026, 10, 31),
    rowCount: 378795,
  );

  @override
  Future<int> getTotalAccidentsForYear(int year, {String? department}) async {
    return year == 2026 ? 1000 : 1200;
  }
}

class _IncompleteHistoricalRepo extends _PartialYearRepo {
  @override
  Future<List<int>> getAvailableYears() async => [2026, 2025, 2017, 2016, 2015];
}

Finder _metricCard(String label) => find
    .ancestor(
      of: find.text(label),
      matching: find.byWidgetPredicate((widget) {
        if (widget is! Container) return false;
        final decoration = widget.decoration;
        return decoration is BoxDecoration &&
            decoration.color == AppTheme.surface &&
            decoration.border != null;
      }),
    )
    .first;

/// Uses a partial year with realistic counts wide enough to exercise card layout.
class _ResponsiveRepo extends _PartialYearRepo {
  @override
  Future<int> getTotalAccidentsForYear(int year, {String? department}) async =>
      year == 2026 ? 33415 : 34720;

  @override
  Future<Map<String, int>> getAccidentTypeCountsForYear(
    int year, {
    String? department,
  }) async => {
    AccidentTypes.injuries: 12345,
    AccidentTypes.fatalities: 567,
    AccidentTypes.materialDamage: 20503,
  };
}
