// ABOUTME: Verifies traffic queries against an in-memory SQLite database.
// ABOUTME: Covers accident filtering, row mapping, and dataset metadata.
import 'package:flutter_test/flutter_test.dart';
import 'package:saobracajke/data/repositories/traffic_repository.dart'
    as data_repo;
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
              latitude REAL NOT NULL,
              longitude REAL NOT NULL,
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

  Future<void> insertAccident(String id, String date) async {
    await db.insert('accidents', {
      'accident_id': id,
      'date_and_time': date,
      'latitude': 44.82,
      'longitude': 20.46,
      'participants': '2',
      'department_id': 1,
      'station_id': 1,
      'type_id': 1,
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

    test('getAccidents keeps the 1000-row cap', () async {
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

      expect(accidents, hasLength(1000));
    });

    test(
      'getDatasetInfo returns null when the metadata rows are absent',
      () async {
        final repo = createRepo();

        expect(await repo.getDatasetInfo(), isNull);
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
