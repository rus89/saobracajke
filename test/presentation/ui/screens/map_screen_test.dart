// ABOUTME: Widget tests for the map screen's accident coverage and load states.
// ABOUTME: Verifies the coverage count, error display, and retry behavior.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:saobracajke/core/di/repository_providers.dart';
import 'package:saobracajke/domain/models/accident_map_cluster.dart';
import 'package:saobracajke/domain/models/accident_model.dart';
import 'package:saobracajke/domain/models/dataset_info.dart';
import 'package:saobracajke/domain/repositories/traffic_repository.dart';
import 'package:saobracajke/presentation/logic/dashboard_provider.dart';
import 'package:saobracajke/presentation/ui/screens/map_screen.dart';
import 'package:saobracajke/presentation/ui/widgets/map/accident_results_list.dart';
import 'package:shared_preferences/shared_preferences.dart';

late SharedPreferences _prefs;

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'dismissed_guidance': ['map'],
    });
    _prefs = await SharedPreferences.getInstance();
  });

  testWidgets('retains loaded pages and scroll when returning from the map', (
    tester,
  ) async {
    final repo = _PagedMapRepository();
    await _pumpMap(tester, repo);
    expect(repo.offsets, isEmpty);
    await tester.tap(find.byTooltip('Prikaži listu nezgoda'));
    await _waitForAccidentsToSettle(tester);
    final scrollable = find.descendant(
      of: find.byType(AccidentResultsList),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.text('Učitaj još'),
      500,
      scrollable: scrollable,
    );
    await tester.tap(find.text('Učitaj još'));
    await _waitForAccidentsToSettle(tester);
    await tester.scrollUntilVisible(
      find.text('Dept1 · Station 20'),
      300,
      scrollable: scrollable,
    );
    final position = tester.state<ScrollableState>(scrollable).position.pixels;
    expect(position, greaterThan(0));
    expect(repo.offsets, [0, 20]);
    await tester.tap(find.byTooltip('Prikaži mapu'));
    await _waitForAccidentsToSettle(tester);
    await tester.tap(find.byTooltip('Prikaži listu nezgoda'));
    await _waitForAccidentsToSettle(tester);
    expect(repo.offsets, [0, 20]);
    expect(tester.state<ScrollableState>(scrollable).position.pixels, position);
    expect(find.text('Dept1 · Station 20'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('resets hidden results lazily when local filters change', (
    tester,
  ) async {
    final repo = _PagedMapRepository();
    await _pumpMap(tester, repo);
    await tester.tap(find.byTooltip('Prikaži listu nezgoda'));
    await _waitForAccidentsToSettle(tester);
    final scrollable = find.descendant(
      of: find.byType(AccidentResultsList),
      matching: find.byType(Scrollable),
    );
    await tester.drag(scrollable, const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(
      tester.state<ScrollableState>(scrollable).position.pixels,
      greaterThan(0),
    );
    await tester.tap(find.byTooltip('Prikaži mapu'));
    await _waitForAccidentsToSettle(tester);
    await tester.tap(find.text('Svi meseci'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Jun').last);
    await _waitForAccidentsToSettle(tester);
    expect(repo.offsets, [0]);
    await tester.tap(find.byTooltip('Prikaži listu nezgoda'));
    await _waitForAccidentsToSettle(tester);
    expect(repo.offsets, [0, 0]);
    expect(repo.resultRequests.last.month, 6);
    expect(tester.state<ScrollableState>(scrollable).position.pixels, 0);
  });

  testWidgets('clears hidden results during asynchronous year changes', (
    tester,
  ) async {
    final repo = _PagedMapRepository();
    await _pumpMap(tester, repo);
    await tester.tap(find.byTooltip('Prikaži listu nezgoda'));
    await _waitForAccidentsToSettle(tester);
    await tester.tap(find.byTooltip('Prikaži mapu'));
    await _waitForAccidentsToSettle(tester);
    repo.pendingDashboardTotal = Completer<int>();
    await tester.tap(find.text('2023'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2022').last);
    await tester.pump();
    expect(find.byType(AccidentResultsList, skipOffstage: false), findsNothing);
    await tester.tap(find.byTooltip('Prikaži listu nezgoda'));
    await tester.pump();
    expect(repo.offsets, [0]);
    repo.pendingDashboardTotal!.complete(21);
    await _waitForAccidentsToSettle(tester);
    expect(repo.offsets, [0, 0]);
    expect(repo.resultRequests.last.year, 2022);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'offers inline filters and an offline list without losing the map camera',
    (tester) async {
      final repo = _FakeMapRepository(clusters: []);
      await _pumpMap(tester, repo);
      expect(find.text('Stanica'), findsOneWidget);
      expect(find.text('Mesec'), findsOneWidget);
      expect(find.text('Težina'), findsOneWidget);
      final controller = MapScreen.testMapController!;
      controller.move(const LatLng(44, 21), 11);
      await _waitForAccidentsToSettle(tester);
      await tester.tap(find.byTooltip('Prikaži listu nezgoda'));
      await _waitForAccidentsToSettle(tester);
      expect(find.byType(TileLayer), findsNothing);
      await tester.tap(find.byTooltip('Prikaži mapu'));
      await _waitForAccidentsToSettle(tester);
      expect(controller.camera.center, const LatLng(44, 21));
      expect(controller.camera.zoom, 11);
    },
  );

  testWidgets(
    'combined filters reach map and offline results independently of viewport',
    (tester) async {
      final repo = _FakeMapRepository(
        clusters: [AccidentMapCluster(lat: 44, lng: 21, count: 1)],
      );
      await _pumpMap(tester, repo);
      await tester.tap(find.text('Sve stanice'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Station1').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Svi meseci'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Jun').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sve težine'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sa povređenim').last);
      await _waitForAccidentsToSettle(tester);
      final query = repo.clusterRequests.last;
      expect(query.station, 'Station1');
      expect(query.month, 6);
      expect(query.severity, 'Sa povredjenim');
      expect(find.text('Prikazano 1 od ukupno 2 nezgoda'), findsOneWidget);
      MapScreen.testMapController!.move(const LatLng(45, 22), 11);
      await _waitForAccidentsToSettle(tester);
      await tester.tap(find.byTooltip('Prikaži listu nezgoda'));
      await _waitForAccidentsToSettle(tester);
      expect(repo.resultRequests.last, (
        year: 2023,
        department: null,
        station: 'Station1',
        month: 6,
        severity: 'Sa povredjenim',
      ));
      final container = ProviderScope.containerOf(
        tester.element(find.byType(MapScreen)),
      );
      await container.read(dashboardProvider.notifier).setDepartment('Dept2');
      await _waitForAccidentsToSettle(tester);
      expect(repo.resultRequests.last.station, isNull);
      expect(repo.resultRequests.last.department, 'Dept2');
      expect(repo.resultRequests.last.month, 6);
    },
  );

  testWidgets('uses keyless OpenStreetMap tiles and visible attribution', (
    tester,
  ) async {
    await _pumpMap(tester, _FakeMapRepository(clusters: []));

    final tiles = tester.widget<TileLayer>(find.byType(TileLayer));
    expect(tiles.urlTemplate, 'https://tile.openstreetmap.org/{z}/{x}/{y}.png');
    expect(find.text('OpenStreetMap contributors'), findsOneWidget);
  });

  testWidgets('does not mount basemap tiles while the map tab is hidden', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          repositoryProvider.overrideWithValue(
            _FakeMapRepository(clusters: []),
          ),
          sharedPreferencesProvider.overrideWithValue(_prefs),
        ],
        child: MaterialApp(
          home: MapScreen(
            showBasemap: false,
            tileProvider: _BlankTileProvider(),
          ),
        ),
      ),
    );
    await _waitForAccidentsToSettle(tester);

    expect(find.byType(FlutterMap), findsOneWidget);
    expect(find.byType(TileLayer), findsNothing);
  });

  testWidgets('shows plotted records out of the filtered year total', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          repositoryProvider.overrideWithValue(
            _FakeMapRepository(
              clusters: [AccidentMapCluster(lat: 44, lng: 21, count: 1)],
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

  testWidgets(
    'overview represents more than 1000 records and cluster tap zooms',
    (tester) async {
      final repo = _FakeMapRepository(
        clusters: [AccidentMapCluster(lat: 44.0165, lng: 21.0059, count: 3501)],
        total: 33415,
      );
      await _pumpMap(tester, repo);
      expect(
        find.text('Prikazano 3.501 od ukupno 33.415 nezgoda'),
        findsOneWidget,
      );
      expect(repo.clusterRequests.last.bounds, isNull);

      await tester.tap(find.bySemanticsLabel('3.501 nezgoda'));
      await _waitForAccidentsToSettle(tester);
      expect(MapScreen.testMapController!.camera.zoom, greaterThanOrEqualTo(9));
      expect(repo.clusterRequests.last.bounds, isNotNull);
      expect(
        find.text('U ovoj oblasti 3.501 od ukupno 33.415 nezgoda'),
        findsOneWidget,
      );
    },
  );

  testWidgets('year and department changes update map queries', (tester) async {
    final repo = _FakeMapRepository(clusters: []);
    await _pumpMap(tester, repo);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(MapScreen)),
    );
    await container.read(dashboardProvider.notifier).setYear(2022);
    await _waitForAccidentsToSettle(tester);
    await container.read(dashboardProvider.notifier).setDepartment('Dept2');
    await _waitForAccidentsToSettle(tester);

    expect(repo.clusterRequests.last.year, 2022);
    expect(repo.clusterRequests.last.department, 'Dept2');
    expect(repo.clusterRequests.last.bounds, isNull);
  });

  testWidgets('rapid viewport changes debounce to the latest bounds', (
    tester,
  ) async {
    final repo = _FakeMapRepository(clusters: []);
    await _pumpMap(tester, repo);
    final controller = MapScreen.testMapController!;
    repo.clusterRequests.clear();
    controller.move(const LatLng(44, 20), 10);
    await tester.pump(const Duration(milliseconds: 80));
    controller.move(const LatLng(45, 22), 11);
    await tester.pump(const Duration(milliseconds: 100));
    expect(repo.clusterRequests, isEmpty);
    await _waitForAccidentsToSettle(tester);

    expect(repo.clusterRequests, hasLength(1));
    final bounds = repo.clusterRequests.single.bounds!;
    expect(bounds.west, closeTo(controller.camera.visibleBounds.west, 0.00001));
    expect(
      bounds.north,
      closeTo(controller.camera.visibleBounds.north, 0.00001),
    );
  });

  testWidgets('rotation refreshes area bounds without changing center', (
    tester,
  ) async {
    final repo = _FakeMapRepository(clusters: []);
    await _pumpMap(tester, repo);
    final controller = MapScreen.testMapController!;
    controller.move(const LatLng(44, 21), 10);
    await _waitForAccidentsToSettle(tester);
    repo.clusterRequests.clear();
    controller.rotate(45);
    await _waitForAccidentsToSettle(tester);

    expect(repo.clusterRequests, hasLength(1));
    expect(controller.camera.center, const LatLng(44, 21));
    expect(
      repo.clusterRequests.single.bounds!.north,
      closeTo(controller.camera.visibleBounds.north, 0.00001),
    );
  });

  testWidgets('late viewport responses cannot replace the latest area', (
    tester,
  ) async {
    final first = Completer<List<AccidentMapCluster>>();
    final second = Completer<List<AccidentMapCluster>>();
    var areaRequests = 0;
    final repo = _FakeMapRepository(
      clusters: [],
      total: 100,
      loadClusters: (bounds) {
        if (bounds == null) return Future.value([]);
        return areaRequests++ == 0 ? first.future : second.future;
      },
    );
    await _pumpMap(tester, repo);
    final controller = MapScreen.testMapController!;
    controller.move(const LatLng(44, 20), 10);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(find.byType(FlutterMap), findsOneWidget);
    controller.move(const LatLng(45, 22), 11);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(areaRequests, 2);
    second.complete([AccidentMapCluster(lat: 45, lng: 22, count: 22)]);
    await _waitForAccidentsToSettle(tester);
    expect(
      find.text('U ovoj oblasti 22 od ukupno 100 nezgoda'),
      findsOneWidget,
    );
    first.complete([AccidentMapCluster(lat: 44, lng: 20, count: 11)]);
    await _waitForAccidentsToSettle(tester);

    expect(
      find.text('U ovoj oblasti 22 od ukupno 100 nezgoda'),
      findsOneWidget,
    );
    expect(identical(MapScreen.testMapController, controller), isTrue);
    expect(controller.camera.center, const LatLng(45, 22));
  });

  testWidgets('close zoom requests bounded pins and opens accident details', (
    tester,
  ) async {
    final repo = _FakeMapRepository(
      clusters: [],
      accidents: [_accident('one')],
    );
    await _pumpMap(tester, repo);
    MapScreen.testMapController!.move(const LatLng(44, 21), 15);
    await _waitForAccidentsToSettle(tester);
    expect(repo.pinRequests, hasLength(1));
    final bounds = repo.pinRequests.single;
    expect(bounds.south, lessThan(44));
    expect(bounds.north, greaterThan(44));

    await tester.tap(find.bySemanticsLabel('Sa povređenim, Dept1, 1.6.2023.'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Participants one'), findsOneWidget);
  });

  testWidgets(
    'coincident records can each be selected from the location chooser',
    (tester) async {
      final repo = _FakeMapRepository(
        clusters: [],
        accidents: [_accident('one'), _accident('two')],
      );
      await _pumpMap(tester, repo);
      MapScreen.testMapController!.move(const LatLng(44, 21), 16);
      await _waitForAccidentsToSettle(tester);
      await tester.tap(find.bySemanticsLabel('2 nezgoda na ovoj lokaciji'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.textContaining('Nezgoda one'), findsOneWidget);
      expect(find.textContaining('Nezgoda two'), findsOneWidget);
      expect(find.text('1.6.2023. · Sa povređenim'), findsNWidgets(2));
      await tester.tap(find.textContaining('Nezgoda two'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Participants two'), findsOneWidget);
    },
  );

  testWidgets('nearby distinct pins open the detail nearest the tap', (
    tester,
  ) async {
    final repo = _FakeMapRepository(
      clusters: [],
      accidents: [_accident('one'), _accident('two', lat: 44.00001)],
    );
    await _pumpMap(tester, repo);
    MapScreen.testMapController!.move(const LatLng(44, 21), 18);
    await _waitForAccidentsToSettle(tester);

    final pins = find.bySemanticsLabel('Sa povređenim, Dept1, 1.6.2023.');
    expect(pins, findsNWidgets(2));
    final firstCenter = tester.getCenter(pins.first);
    final secondCenter = tester.getCenter(pins.last);
    expect((firstCenter - secondCenter).distance, inExclusiveRange(2, 3));

    await tester.tapAt(firstCenter);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Participants one'), findsOneWidget);
    expect(find.text('Participants two'), findsNothing);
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
            child: MaterialApp(
              home: MapScreen(tileProvider: _BlankTileProvider()),
            ),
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
          child: MaterialApp(
            home: MapScreen(tileProvider: _BlankTileProvider()),
          ),
        ),
      );

      await _waitForAccidentsToSettle(tester);
      expect(find.text('Nije moguće učitati listu nesreća.'), findsOneWidget);

      final attempts = fakeRepo.clusterRequests.length;
      await tester.tap(find.text('Pokušaj ponovo'));
      await _waitForAccidentsToSettle(tester);
      expect(find.text('Nije moguće učitati listu nesreća.'), findsOneWidget);
      expect(fakeRepo.clusterRequests.length, greaterThan(attempts));
    });
  });
}

AccidentModel _accident(String id, {double lat = 44}) => AccidentModel(
  id: id,
  department: 'Dept1',
  station: 'Station1',
  type: 'Sa povredjenim',
  date: DateTime(2023, 6, 1),
  lat: lat,
  lng: 21,
  participants: 'Participants $id',
);

Future<void> _pumpMap(WidgetTester tester, _FakeMapRepository repo) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        repositoryProvider.overrideWithValue(repo),
        sharedPreferencesProvider.overrideWithValue(_prefs),
      ],
      child: MaterialApp(home: MapScreen(tileProvider: _BlankTileProvider())),
    ),
  );
  await _waitForAccidentsToSettle(tester);
}

Future<void> _waitForAccidentsToSettle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

class _BlankTileProvider extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      MemoryImage(TileProvider.transparentImage);
}

class _FakeMapRepository implements TrafficRepository {
  _FakeMapRepository({
    this.accidents,
    this.clusters,
    this.loadClusters,
    this.total = 10,
  });

  final List<AccidentMapCluster>? clusters;
  final Future<List<AccidentMapCluster>> Function(AccidentMapBounds?)?
  loadClusters;
  final clusterRequests =
      <
        ({
          int year,
          String? department,
          String? station,
          int? month,
          String? severity,
          AccidentMapBounds? bounds,
        })
      >[];
  final resultRequests = <AccidentFilters>[];
  final pinRequests = <AccidentMapBounds>[];

  @override
  Future<List<AccidentMapCluster>> getAccidentMapClusters(
    int year, {
    String? department,
    String? station,
    int? month,
    String? severity,
    required double cellSize,
    AccidentMapBounds? bounds,
  }) {
    clusterRequests.add((
      year: year,
      department: department,
      station: station,
      month: month,
      severity: severity,
      bounds: bounds,
    ));
    return loadClusters?.call(bounds) ??
        (clusters != null
            ? Future.value(clusters)
            : Future.error(Exception('Load failed')));
  }

  @override
  Future<List<AccidentModel>> getAccidentMapPins(
    int year, {
    String? department,
    String? station,
    int? month,
    String? severity,
    required AccidentMapBounds bounds,
  }) async {
    pinRequests.add(bounds);
    return accidents ?? [];
  }

  final List<AccidentModel>? accidents;
  final int total;

  @override
  Future<List<String>> getAccidentStations(
    int year, {
    String? department,
  }) async => department == 'Dept2' ? ['Station2'] : ['Station1'];

  @override
  Future<int> getAccidentResultCount(AccidentFilters filters) async =>
      filters.station != null ||
          filters.month != null ||
          filters.severity != null
      ? 2
      : total;

  @override
  Future<List<AccidentModel>> getAccidentResults(
    AccidentFilters filters, {
    required int offset,
    required int limit,
  }) async {
    resultRequests.add(filters);
    return offset == 0 ? accidents ?? [] : [];
  }

  @override
  Future<DatasetInfo?> getDatasetInfo() async => null;

  @override
  Future<List<String>> getDepartments() async => ['Dept1', 'Dept2'];

  @override
  Future<List<int>> getAvailableYears() async => [2023, 2022];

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
    return accidents ??
        (clusters != null ? [] : throw Exception('Load failed'));
  }
}

class _PagedMapRepository extends _FakeMapRepository {
  _PagedMapRepository() : super(clusters: [], total: 21);

  final offsets = <int>[];
  Completer<int>? pendingDashboardTotal;

  @override
  Future<int> getTotalAccidentsForYear(int year, {String? department}) =>
      pendingDashboardTotal?.future ?? Future.value(total);

  @override
  Future<List<AccidentModel>> getAccidentResults(
    AccidentFilters filters, {
    required int offset,
    required int limit,
  }) async {
    resultRequests.add(filters);
    offsets.add(offset);
    return List.generate((21 - offset).clamp(0, limit), (index) {
      final number = offset + index;
      return AccidentModel(
        id: '$number',
        department: 'Dept1',
        station: 'Station $number',
        type: 'Sa povredjenim',
        date: DateTime(filters.year, 6, 1),
        lat: 44,
        lng: 21,
        participants: 'Participants $number',
      );
    });
  }
}
