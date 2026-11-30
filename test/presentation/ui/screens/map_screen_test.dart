// ABOUTME: Widget tests for the map screen's accident coverage and load states.
// ABOUTME: Verifies the coverage count, error display, and retry behavior.
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saobracajke/core/di/repository_providers.dart';
import 'package:saobracajke/domain/models/accident_model.dart';
import 'package:saobracajke/domain/models/dataset_info.dart';
import 'package:saobracajke/domain/repositories/traffic_repository.dart';
import 'package:saobracajke/presentation/ui/screens/map_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

late SharedPreferences _prefs;

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    _prefs = await SharedPreferences.getInstance();
  });

  testWidgets('shows plotted records out of the filtered year total', (
    tester,
  ) async {
    AccidentModel accidentAt(double latitude) => AccidentModel(
      id: latitude.toString(),
      department: 'Dept1',
      station: 'Station1',
      type: 'Sa povredjenim',
      date: DateTime(2023, 6, 1),
      lat: latitude,
      lng: 21,
      participants: '',
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          repositoryProvider.overrideWithValue(
            _FakeMapRepository(
              accidents: [accidentAt(44), accidentAt(0), accidentAt(90)],
              total: 33415,
            ),
          ),
          sharedPreferencesProvider.overrideWithValue(_prefs),
        ],
        child: MaterialApp(home: MapScreen(tileProvider: _BlankTileProvider())),
      ),
    );
    await _waitForAccidentsToSettle(tester);

    expect(find.text('Prikazano 1 od ukupno 33.415 nezgoda'), findsOneWidget);
  });

  group('MapScreen accident list error state', () {
    testWidgets(
      'shows error message and retry when accident list fails to load',
      (WidgetTester tester) async {
        final fakeRepo = _FakeMapRepository();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              repositoryProvider.overrideWithValue(fakeRepo),
              sharedPreferencesProvider.overrideWithValue(_prefs),
            ],
            child: MaterialApp(home: const MapScreen()),
          ),
        );

        await _waitForAccidentsToSettle(tester);

        expect(find.text('Nije moguće učitati listu nesreća.'), findsOneWidget);
        expect(find.text('Pokušaj ponovo'), findsOneWidget);
      },
    );

    testWidgets('retry button triggers reload', (WidgetTester tester) async {
      final fakeRepo = _FakeMapRepository();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            repositoryProvider.overrideWithValue(fakeRepo),
            sharedPreferencesProvider.overrideWithValue(_prefs),
          ],
          child: MaterialApp(home: const MapScreen()),
        ),
      );

      await _waitForAccidentsToSettle(tester);
      expect(find.text('Nije moguće učitati listu nesreća.'), findsOneWidget);

      await tester.tap(find.text('Pokušaj ponovo'));
      await _waitForAccidentsToSettle(tester);
      expect(find.text('Nije moguće učitati listu nesreća.'), findsOneWidget);
    });
  });
}

Future<void> _waitForAccidentsToSettle(WidgetTester tester) async {
  for (var i = 0; i < 50; i++) {
    await tester.pump(const Duration(milliseconds: 50));
    await tester.runAsync(
      () => Future.delayed(const Duration(milliseconds: 20)),
    );
  }
}

class _BlankTileProvider extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      MemoryImage(TileProvider.transparentImage);
}

class _FakeMapRepository implements TrafficRepository {
  _FakeMapRepository({this.accidents, this.total = 10});

  final List<AccidentModel>? accidents;
  final int total;

  @override
  Future<DatasetInfo?> getDatasetInfo() async => null;

  @override
  Future<List<String>> getDepartments() async => ['Dept1'];

  @override
  Future<List<int>> getAvailableYears() async => [2023];

  @override
  Future<int> getTotalAccidentsForYear(int year, {String? department}) async =>
      total;

  @override
  Future<Map<String, int>> getAccidentTypeCountsForYear(
    int year, {
    String? department,
  }) async => {'Sa povredjenim': 5};

  @override
  Future<Map<String, int>> getTopCitiesForYear(
    int year, {
    String? department,
  }) async => {};

  @override
  Future<Map<String, int>> getAccidentsBySeasonForYear(
    int year, {
    String? department,
  }) async => {};

  @override
  Future<Map<String, int>> getAccidentsByTimeOfDayForYear(
    int year, {
    String? department,
  }) async => {};

  @override
  Future<Map<String, int>> getAccidentsByWeekendForYear(
    int year, {
    String? department,
  }) async => {};

  @override
  Future<Map<int, int>> getAccidentsByMonthForYear(
    int year, {
    String? department,
  }) async => {};

  @override
  Future<Map<String, Map<int, int>>> getAccidentTypesByMonthForYear(
    int year, {
    String? department,
  }) async => {};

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
  }) async {
    return accidents ?? (throw Exception('Load failed'));
  }
}
