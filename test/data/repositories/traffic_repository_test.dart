// ABOUTME: Verifies traffic queries against an in-memory SQLite database.
// ABOUTME: Covers accident filtering, row mapping, and dataset metadata.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saobracajke/core/di/repository_providers.dart';
import 'package:saobracajke/data/repositories/traffic_repository.dart'
    as data_repo;
import 'package:saobracajke/domain/accident_types.dart';
import 'package:saobracajke/domain/repositories/traffic_repository.dart';
import 'package:saobracajke/presentation/logic/dashboard_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Database db;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (database, version) async {
          await database.execute('''
            CREATE TABLE departments (
              id INTEGER PRIMARY KEY,
              name TEXT NOT NULL
            )
          ''');
          await database.execute('''
            CREATE TABLE stations (
              id INTEGER PRIMARY KEY,
              name TEXT NOT NULL
            )
          ''');
          await database.execute('''
            CREATE TABLE types (
              id INTEGER PRIMARY KEY,
              name TEXT NOT NULL
            )
          ''');
          await database.execute('''
            CREATE TABLE accidents (
              accident_id TEXT NOT NULL,
              date_and_time TEXT NOT NULL,
              latitude REAL,
              longitude REAL,
              participants TEXT,
              official_desc TEXT,
              department_id INTEGER NOT NULL,
              station_id INTEGER NOT NULL,
              type_id INTEGER NOT NULL,
              FOREIGN KEY (department_id) REFERENCES departments(id),
              FOREIGN KEY (station_id) REFERENCES stations(id),
              FOREIGN KEY (type_id) REFERENCES types(id)
            )
          ''');
          await database.execute('''
            CREATE TABLE dataset_meta (
              key TEXT PRIMARY KEY,
              value TEXT NOT NULL
            )
          ''');
          await database.insert('departments', {'id': 1, 'name': 'Belgrade'});
          await database.insert('departments', {'id': 2, 'name': 'Novi Sad'});
          await database.insert('stations', {'id': 1, 'name': 'Center'});
          await database.insert('stations', {'id': 2, 'name': 'Suburb'});
          await database.insert('types', {'id': 1, 'name': 'Sa povredjenim'});
          await database.insert('types', {'id': 2, 'name': 'Sa mat.stetom'});
          await database.insert('accidents', {
            'accident_id': 'acc-1',
            'date_and_time': '2023-05-10 12:00:00',
            'latitude': 44.82,
            'longitude': 20.46,
            'participants': '2',
            'official_desc': 'Desc',
            'department_id': 1,
            'station_id': 1,
            'type_id': 1,
          });
          await database.insert('accidents', {
            'accident_id': 'acc-2',
            'date_and_time': '2023-06-15 08:30:00',
            'latitude': 45.0,
            'longitude': 19.0,
            'participants': '1',
            'official_desc': null,
            'department_id': 2,
            'station_id': 2,
            'type_id': 2,
          });
        },
      ),
    );
  });

  tearDown(() async {
    await db.close();
  });

  data_repo.SqliteTrafficRepository createRepo() {
    return data_repo.SqliteTrafficRepository(databaseProvider: () async => db);
  }

  Future<void> insertAccident(
    String id,
    String date, {
    double? lat = 44.82,
    double? lng = 20.46,
    int departmentId = 1,
    int stationId = 1,
    int typeId = 1,
  }) async {
    await db.insert('accidents', {
      'accident_id': id,
      'date_and_time': date,
      'latitude': lat,
      'longitude': lng,
      'participants': '2',
      'department_id': departmentId,
      'station_id': stationId,
      'type_id': typeId,
    });
  }

  group('SqliteTrafficRepository (in-memory DB)', () {
    test('getDepartments returns names ordered by name', () async {
      final repo = createRepo();
      final list = await repo.getDepartments();
      expect(list, ['Belgrade', 'Novi Sad']);
    });

    test('getAvailableYears returns distinct years from accidents', () async {
      final repo = createRepo();
      final years = await repo.getAvailableYears();
      expect(years, [2023]);
    });

    test('getTotalAccidentsForYear returns count for year', () async {
      final repo = createRepo();
      final total = await repo.getTotalAccidentsForYear(2023);
      expect(total, 2);
    });

    test(
      'getTotalAccidentsForYear with department filter returns filtered count',
      () async {
        final repo = createRepo();
        final total = await repo.getTotalAccidentsForYear(
          2023,
          department: 'Belgrade',
        );
        expect(total, 1);
      },
    );

    test('getAccidentTypeCountsForYear returns type counts', () async {
      final repo = createRepo();
      final counts = await repo.getAccidentTypeCountsForYear(2023);
      expect(counts['Sa povredjenim'], 1);
      expect(counts['Sa mat.stetom'], 1);
    });

    test('getAccidents returns AccidentModels with correct mapping', () async {
      final repo = createRepo();
      final list = await repo.getAccidents(
        startDate: DateTime(2023, 1, 1),
        endDate: DateTime(2023, 12, 31, 23, 59, 59),
      );
      expect(list.length, 2);
      final first = list.firstWhere((e) => e.id == 'acc-1');
      expect(first.department, 'Belgrade');
      expect(first.station, 'Center');
      expect(first.type, 'Sa povredjenim');
      expect(first.lat, 44.82);
      expect(first.lng, 20.46);
      expect(first.participants, '2');
      expect(first.officialDesc, 'Desc');
    });

    test('getAccidents includes January 1 in the selected year', () async {
      await insertAccident('previous-year', '2022-12-31 23:59:59');
      await insertAccident('year-start', '2023-01-01 00:00:00');
      await insertAccident('year-start-day', '2023-01-01 12:30:00');
      await insertAccident('year-end', '2023-12-31 23:59:59');
      await insertAccident('next-year', '2024-01-01 00:00:00');

      final accidents = await createRepo().getAccidents(
        startDate: DateTime(2023),
        endDate: DateTime(2023, 12, 31, 23, 59, 59),
      );

      expect(
        accidents.map((accident) => accident.id),
        unorderedEquals([
          'acc-1',
          'acc-2',
          'year-start',
          'year-start-day',
          'year-end',
        ]),
      );
    });

    test(
      'getAccidents respects inclusive timestamp bounds and precision',
      () async {
        await db.delete('accidents');
        for (final separator in [' ', 'T']) {
          await insertAccident(
            'before-$separator',
            '2023-01-01${separator}12:00:00.123455',
          );
          await insertAccident(
            'start-$separator',
            '2023-01-01${separator}12:00:00.123456',
          );
          await insertAccident(
            'end-$separator',
            '2023-01-01${separator}12:00:00.123457',
          );
          await insertAccident(
            'after-$separator',
            '2023-01-01${separator}12:00:00.123458',
          );
        }

        final accidents = await createRepo().getAccidents(
          startDate: DateTime(2023, 1, 1, 12, 0, 0, 123, 456),
          endDate: DateTime(2023, 1, 1, 12, 0, 0, 123, 457),
        );

        expect(
          accidents.map((accident) => accident.id),
          unorderedEquals(['start- ', 'end- ', 'start-T', 'end-T']),
        );
      },
    );

    test(
      'map queries include over 1000 rows while getAccidents stays capped',
      () async {
        final batch = db.batch();
        for (var index = 0; index < 1001; index++) {
          batch.insert('accidents', {
            'accident_id': 'cap-$index',
            'date_and_time': '2024-01-01 00:00:00',
            'latitude': 44.82,
            'longitude': 20.46,
            'department_id': 1,
            'station_id': 1,
            'type_id': 1,
          });
        }
        await batch.commit(noResult: true);

        final accidents = await createRepo().getAccidents();
        final clusters = await createRepo().getAccidentMapClusters(
          2024,
          cellSize: 1,
        );
        final pins = await createRepo().getAccidentMapPins(
          2024,
          bounds: (south: 44.0, west: 20.0, north: 45.0, east: 21.0),
        );

        expect(accidents, hasLength(1000));
        expect(clusters.single.count, 1001);
        expect(pins, hasLength(1001));
      },
    );

    group('filtered results', () {
      const filters = (
        year: 2023,
        department: 'Belgrade',
        station: 'Center',
        month: 5,
        severity: AccidentTypes.injuries,
      );

      test(
        'share every filter with map queries and normalize type variants',
        () async {
          await db.insert('types', {'id': 3, 'name': 'SA POVREĐENIM'});
          await insertAccident(
            'variant',
            '2023-05-31T23:59:59.999999',
            typeId: 3,
          );
          await insertAccident(
            'missing-coordinates',
            '2023-05-01 00:00:00',
            lat: null,
          );
          await insertAccident('previous-month', '2023-04-30 23:59:59');
          await insertAccident('next-month', '2023-06-01 00:00:00');
          await insertAccident('other-year', '2022-05-10 12:00:00');
          await insertAccident(
            'other-department',
            '2023-05-10 12:00:00',
            departmentId: 2,
          );
          await insertAccident(
            'other-station',
            '2023-05-10 12:00:00',
            stationId: 2,
          );
          await insertAccident(
            'other-severity',
            '2023-05-10 12:00:00',
            typeId: 2,
          );
          final repo = createRepo();
          expect(await repo.getAccidentResultCount(filters), 3);
          final results = await repo.getAccidentResults(
            filters,
            offset: 0,
            limit: 20,
          );
          expect(results.map((row) => row.id), [
            'variant',
            'acc-1',
            'missing-coordinates',
          ]);
          expect(
            results.every((row) => row.type == AccidentTypes.injuries),
            isTrue,
          );
          final clusters = await repo.getAccidentMapClusters(
            2023,
            department: filters.department,
            station: filters.station,
            month: filters.month,
            severity: filters.severity,
            cellSize: 1,
          );
          final pins = await repo.getAccidentMapPins(
            2023,
            department: filters.department,
            station: filters.station,
            month: filters.month,
            severity: filters.severity,
            bounds: (south: 44.0, west: 20.0, north: 45.0, east: 21.0),
          );
          expect(clusters.single.count, 2);
          expect(pins.map((row) => row.id), ['variant', 'acc-1']);
        },
      );

      test(
        'page all rows in stable order without deduplicating external ids',
        () async {
          await db.delete('accidents');
          for (var index = 0; index < 1003; index++) {
            await db.insert('accidents', {
              'accident_id': 'shared',
              'date_and_time': '2023-05-10 12:00:00',
              'participants': '$index',
              'department_id': 1,
              'station_id': 1,
              'type_id': 1,
            });
          }
          final repo = createRepo();
          expect(await repo.getAccidentResultCount(filters), 1003);
          final first = await repo.getAccidentResults(
            filters,
            offset: 0,
            limit: 1000,
          );
          final last = await repo.getAccidentResults(
            filters,
            offset: 1000,
            limit: 1000,
          );
          expect(first, hasLength(1000));
          expect(last.map((row) => row.participants), ['1000', '1001', '1002']);
          expect(
            await repo.getAccidentResults(filters, offset: 1003, limit: 50),
            isEmpty,
          );
        },
      );

      test(
        'scope station options by year and department and sort names',
        () async {
          await insertAccident('station', '2023-05-10 12:00:00', stationId: 2);
          await db.insert('stations', {'id': 3, 'name': 'Previous'});
          await insertAccident('previous', '2022-05-10 12:00:00', stationId: 3);
          final repo = createRepo();
          expect(await repo.getAccidentStations(2023), ['Center', 'Suburb']);
          expect(await repo.getAccidentStations(2023, department: 'Novi Sad'), [
            'Suburb',
          ]);
          expect(await repo.getAccidentStations(2020), isEmpty);
        },
      );

      test('handle December boundaries and empty severity matches', () async {
        await insertAccident('december', '2023-12-31T23:59:59.999999');
        await insertAccident('next-year', '2024-01-01 00:00:00');
        final AccidentFilters december = (
          year: 2023,
          department: null,
          station: null,
          month: 12,
          severity: null,
        );
        expect(await createRepo().getAccidentResultCount(december), 1);
        expect(
          await createRepo().getAccidentResultCount((
            year: 2023,
            department: null,
            station: null,
            month: null,
            severity: AccidentTypes.fatalities,
          )),
          0,
        );
      });

      test('reject invalid month and pagination arguments', () async {
        final repo = createRepo();
        await expectLater(
          repo.getAccidentResultCount((
            year: 2023,
            department: null,
            station: null,
            month: 13,
            severity: null,
          )),
          throwsArgumentError,
        );
        await expectLater(
          repo.getAccidentResults(filters, offset: -1, limit: 20),
          throwsArgumentError,
        );
        await expectLater(
          repo.getAccidentResults(filters, offset: 0, limit: 0),
          throwsArgumentError,
        );
      });
    });

    group('map queries', () {
      const bounds = (south: 44.0, west: 20.0, north: 45.0, east: 21.0);

      test('include the whole year for space and ISO timestamps', () async {
        await db.delete('accidents');
        for (final separator in [' ', 'T']) {
          await insertAccident(
            'previous-$separator',
            '2022-12-31${separator}23:59:59',
          );
          await insertAccident(
            'start-$separator',
            '2023-01-01${separator}00:00:00',
          );
          await insertAccident(
            'end-$separator',
            '2023-12-31${separator}23:59:59.999999',
          );
          await insertAccident(
            'next-$separator',
            '2024-01-01${separator}00:00:00',
          );
        }

        final clusters = await createRepo().getAccidentMapClusters(
          2023,
          cellSize: 1,
        );
        final pins = await createRepo().getAccidentMapPins(
          2023,
          bounds: bounds,
        );

        expect(clusters.single.count, 4);
        expect(
          pins.map((pin) => pin.id),
          unorderedEquals(['start- ', 'end- ', 'start-T', 'end-T']),
        );
      });

      test(
        'weight duplicate ids and coordinates and retain each pin',
        () async {
          await db.delete('accidents');
          await insertAccident(
            'shared',
            '2023-02-01 12:00:00',
            lat: 44.1,
            lng: 20.1,
          );
          await insertAccident(
            'shared',
            '2023-02-01 12:00:00',
            lat: 44.1,
            lng: 20.1,
          );
          await insertAccident(
            'third',
            '2023-02-01 12:00:00',
            lat: 44.7,
            lng: 20.7,
          );
          await insertAccident(
            'other-cell',
            '2023-02-01 12:00:00',
            lat: 45.2,
            lng: 21.2,
          );

          final clusters = await createRepo().getAccidentMapClusters(
            2023,
            cellSize: 1,
          );
          final pins = await createRepo().getAccidentMapPins(
            2023,
            bounds: bounds,
          );

          expect(clusters, hasLength(2));
          expect(clusters.first.count, 3);
          expect(clusters.first.lat, closeTo(44.3, 0.000001));
          expect(clusters.first.lng, closeTo(20.3, 0.000001));
          expect(clusters.last.count, 1);
          expect(pins.map((pin) => pin.id), ['shared', 'shared', 'third']);
          expect(pins.first.department, 'Belgrade');
          expect(pins.first.station, 'Center');
          expect(pins.first.type, 'Sa povredjenim');
          expect(pins.first.participants, '2');
        },
      );

      test(
        'include viewport edges and scope department before aggregation',
        () async {
          await db.delete('accidents');
          await insertAccident(
            'southwest',
            '2023-06-01 00:00:00',
            lat: 44,
            lng: 20,
          );
          await insertAccident(
            'northeast',
            '2023-06-01 00:00:00',
            lat: 45,
            lng: 21,
          );
          await insertAccident(
            'outside-lat',
            '2023-06-01 00:00:00',
            lat: 43.99,
            lng: 20.5,
          );
          await insertAccident(
            'outside-lng',
            '2023-06-01 00:00:00',
            lat: 44.5,
            lng: 21.01,
          );
          await insertAccident(
            'other-department',
            '2023-06-01 00:00:00',
            departmentId: 2,
          );

          final clusters = await createRepo().getAccidentMapClusters(
            2023,
            department: 'Belgrade',
            cellSize: 10,
            bounds: bounds,
          );
          final pins = await createRepo().getAccidentMapPins(
            2023,
            department: 'Belgrade',
            bounds: bounds,
          );

          expect(clusters.single.count, 2);
          expect(pins.map((pin) => pin.id), ['southwest', 'northeast']);
          final national = await createRepo().getAccidentMapClusters(
            2023,
            department: 'Belgrade',
            cellSize: 10,
          );
          expect(
            national.fold<int>(0, (sum, cluster) => sum + cluster.count),
            4,
          );
        },
      );

      test('exclude missing, zero, and out-of-range coordinates', () async {
        await db.delete('accidents');
        final coordinates = [
          (lat: null, lng: 20.0),
          (lat: 44.0, lng: null),
          (lat: 0.0, lng: 20.0),
          (lat: 44.0, lng: 0.0),
          (lat: 86.0, lng: 20.0),
          (lat: -86.0, lng: 20.0),
          (lat: 44.0, lng: 181.0),
          (lat: 44.0, lng: -181.0),
          (lat: double.infinity, lng: 20.0),
          (lat: 44.0, lng: double.negativeInfinity),
        ];
        for (var index = 0; index < coordinates.length; index++) {
          final coordinate = coordinates[index];
          await insertAccident(
            'invalid-$index',
            '2023-01-01 00:00:00',
            lat: coordinate.lat,
            lng: coordinate.lng,
          );
        }
        await insertAccident('valid', '2023-01-01 00:00:00');

        final clusters = await createRepo().getAccidentMapClusters(
          2023,
          cellSize: 1,
        );
        final pins = await createRepo().getAccidentMapPins(
          2023,
          bounds: (south: -90.0, west: -190.0, north: 90.0, east: 190.0),
        );

        expect(clusters.single.count, 1);
        expect(pins.single.id, 'valid');
      });

      test('return empty results when no rows match', () async {
        expect(
          await createRepo().getAccidentMapClusters(2020, cellSize: 1),
          isEmpty,
        );
        expect(
          await createRepo().getAccidentMapPins(2020, bounds: bounds),
          isEmpty,
        );
      });

      test('reject nonpositive or nonfinite cell sizes', () async {
        for (final cellSize in [0.0, -1.0, double.infinity, double.nan]) {
          await expectLater(
            Future.sync(
              () =>
                  createRepo().getAccidentMapClusters(2023, cellSize: cellSize),
            ),
            throwsArgumentError,
          );
        }
      });
    });

    test(
      'getDatasetInfo returns null when the metadata rows are absent',
      () async {
        final repo = createRepo();

        expect(await repo.getDatasetInfo(), isNull);
      },
    );

    test(
      'getDatasetInfo derives coverage when the metadata table is absent',
      () async {
        await db.execute('DROP TABLE dataset_meta');
        await insertAccident('last', '2025-11-30 23:59:00');

        final info = await createRepo().getDatasetInfo();

        expect(info, isNotNull);
        expect(info!.version, 'unversioned');
        expect(info.firstDate, DateTime(2023, 5, 10));
        expect(info.latestDate, DateTime(2025, 11, 30));
        expect(info.rowCount, 3);
        expect(info.lastCompleteYear, 2024);
      },
    );

    test(
      'getDatasetInfo returns null for an empty database without metadata',
      () async {
        await db.execute('DROP TABLE dataset_meta');
        await db.delete('accidents');

        expect(await createRepo().getDatasetInfo(), isNull);
      },
    );

    test(
      'getDatasetInfo propagates accident query errors without metadata',
      () async {
        await db.execute('DROP TABLE dataset_meta');
        await db.execute('DROP TABLE accidents');

        await expectLater(
          createRepo().getDatasetInfo(),
          throwsA(isA<DatabaseException>()),
        );
      },
    );

    test(
      'dashboard uses inferred coverage for defaults and saved-year deltas',
      () async {
        await db.execute('DROP TABLE dataset_meta');
        await db.delete('accidents');
        await insertAccident('first', '2015-01-01 00:00:00');
        for (final period in [
          (date: '2024-11-30 12:00:00', count: 29363),
          (date: '2024-12-31 12:00:00', count: 2967),
          (date: '2025-11-30 12:00:00', count: 30375),
        ]) {
          await db.rawInsert(
            '''
          WITH RECURSIVE numbers(n) AS (
            SELECT 1 UNION ALL SELECT n + 1 FROM numbers WHERE n < ?
          )
          INSERT INTO accidents
            (accident_id, date_and_time, department_id, station_id, type_id)
          SELECT CAST(n AS TEXT), ?, 1, 1, 1 FROM numbers
        ''',
            [period.count, period.date],
          );
        }
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        ProviderContainer container() {
          final result = ProviderContainer(
            overrides: [
              repositoryProvider.overrideWithValue(createRepo()),
              sharedPreferencesProvider.overrideWithValue(prefs),
            ],
          );
          addTearDown(result.dispose);
          return result;
        }

        final initial = await container().read(dashboardProvider.future);
        expect(initial.selectedYear, 2024);
        expect(initial.partialYear, 2025);

        await prefs.setInt('dashboard_selected_year', 2025);
        final restored = await container().read(dashboardProvider.future);
        expect(restored.selectedYear, 2025);
        expect(restored.partialThroughMonth, 11);
        expect(restored.totalAccidents, 30375);
        expect(restored.totalAccidentsPrevYear, 29363);
        expect(restored.deltaAccidents, 1012);
        expect(restored.injuriesDelta, 1012);
      },
    );

    test('getDatasetInfo parses the dataset_meta rows', () async {
      await db.insert('dataset_meta', {
        'key': 'dataset_version',
        'value': '2026-11',
      });
      await db.insert('dataset_meta', {
        'key': 'first_date',
        'value': '2015-01-01',
      });
      await db.insert('dataset_meta', {
        'key': 'latest_date',
        'value': '2026-10-31',
      });
      await db.insert('dataset_meta', {'key': 'row_count', 'value': '378795'});
      final repo = createRepo();

      final info = await repo.getDatasetInfo();

      expect(info, isNotNull);
      expect(info!.version, '2026-11');
      expect(info.firstDate, DateTime(2015, 1, 1));
      expect(info.latestDate, DateTime(2026, 10, 31));
      expect(info.rowCount, 378795);
      expect(info.isLatestYearPartial, isTrue);
      expect(info.lastCompleteYear, 2025);
    });
  });
}
