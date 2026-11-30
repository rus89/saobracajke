// ABOUTME: Exercises bundled database installation and upgrade recovery with real SQLite files.
// ABOUTME: Verifies invalid replacements preserve readable data and bootstrap can retry safely.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:saobracajke/core/services/database_service.dart';
import 'package:saobracajke/core/services/dataset_version.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<void> _createDatabase(
  String path, {
  String? version,
  String accidentId = 'installed-record',
  bool includeStations = true,
}) async {
  final database = await databaseFactory.openDatabase(path);
  try {
    await database.execute('''
      CREATE TABLE accidents (
        id INTEGER PRIMARY KEY, accident_id TEXT, department_id INTEGER,
        station_id INTEGER, type_id INTEGER, date_and_time TEXT,
        longitude REAL, latitude REAL, participants TEXT, official_desc TEXT,
        year INTEGER
      )
    ''');
    for (final table in ['departments', 'stations', 'types']) {
      if (table == 'stations' && !includeStations) continue;
      await database.execute(
        'CREATE TABLE $table (id INTEGER PRIMARY KEY, name TEXT UNIQUE)',
      );
      await database.insert(table, {'id': 1, 'name': 'Example'});
    }
    await database.insert('accidents', {
      'id': 1,
      'accident_id': accidentId,
      'department_id': 1,
      'station_id': 1,
      'type_id': 1,
      'date_and_time': '2025-01-01 12:00:00',
      'longitude': 20.46,
      'latitude': 44.82,
      'year': 2025,
    });
    if (version != null) {
      await database.execute(
        'CREATE TABLE dataset_meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
      );
      for (final entry in {
        'dataset_version': version,
        'first_date': '2025-01-01',
        'latest_date': '2025-01-01',
        'row_count': '1',
      }.entries) {
        await database.insert('dataset_meta', {
          'key': entry.key,
          'value': entry.value,
        });
      }
    }
  } finally {
    await database.close();
  }
}

Uint8List _archive(List<int> databaseBytes) {
  final archive = Archive()
    ..addFile(
      ArchiveFile('serbian_traffic.db', databaseBytes.length, databaseBytes),
    );
  return ZipEncoder().encodeBytes(archive);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory directory;
  late String path;
  late Uint8List asset;
  late DatabaseService service;
  late int assetLoads;
  Completer<void>? assetGate;
  Completer<void>? assetLoadStarted;
  Database? opened;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('database-bootstrap-');
    await databaseFactory.setDatabasesPath(directory.path);
    path = join(directory.path, 'serbian_traffic.db');
    asset = Uint8List.fromList([1, 2, 3]);
    assetLoads = 0;
    assetGate = null;
    assetLoadStarted = null;
    service = DatabaseService.forTesting();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler('flutter/assets', (_) async {
          assetLoads++;
          assetLoadStarted?.complete();
          await assetGate?.future;
          return ByteData.sublistView(asset);
        });
  });

  tearDown(() async {
    await opened?.close();
    opened = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler('flutter/assets', null);
    await directory.delete(recursive: true);
  });

  Future<void> prepareAsset({
    String version = kAssetDataVersion,
    bool includeStations = true,
  }) async {
    final candidatePath = join(directory.path, 'candidate.db');
    await _createDatabase(
      candidatePath,
      version: version,
      accidentId: 'bundled-record',
      includeStations: includeStations,
    );
    asset = _archive(await File(candidatePath).readAsBytes());
  }

  Future<void> expectInstalledDataPreserved(List<int> originalBytes) async {
    opened = await service.database;
    expect(await File(path).readAsBytes(), originalBytes);
    expect(await opened!.query('accidents', columns: ['accident_id']), [
      {'accident_id': 'installed-record'},
    ]);
    expect(await File('$path.pending').exists(), isFalse);
  }

  test('failed extraction keeps the installed database readable', () async {
    await _createDatabase(path);
    final originalBytes = await File(path).readAsBytes();

    await expectInstalledDataPreserved(originalBytes);
  });

  test(
    'validated data replaces installed data after an interrupted stage',
    () async {
      await _createDatabase(path);
      await File('$path.pending').writeAsBytes([1, 2, 3], flush: true);
      await prepareAsset();

      opened = await service.database;

      expect(await readDatasetVersion(opened!), kAssetDataVersion);
      expect(await opened!.query('accidents', columns: ['accident_id']), [
        {'accident_id': 'bundled-record'},
      ]);
      expect(await File('$path.pending').exists(), isFalse);
    },
  );

  test('a mismatched candidate version preserves the installed data', () async {
    await _createDatabase(path, version: '2025-11');
    final originalBytes = await File(path).readAsBytes();
    await prepareAsset(version: 'wrong-version');

    await expectInstalledDataPreserved(originalBytes);
  });

  test('a corrupt SQLite candidate preserves the installed data', () async {
    await _createDatabase(path);
    final originalBytes = await File(path).readAsBytes();
    await prepareAsset();
    final candidatePath = join(directory.path, 'candidate.db');
    final candidate = await databaseFactory.openDatabase(
      candidatePath,
      options: OpenDatabaseOptions(readOnly: true),
    );
    final pageSizes = await candidate.rawQuery('PRAGMA page_size');
    final pageSize = pageSizes.single.values.single as int;
    final accidentsPages = await candidate.rawQuery(
      "SELECT rootpage FROM sqlite_master WHERE name = 'accidents'",
    );
    final accidentsPage = accidentsPages.single['rootpage'] as int;
    await candidate.close();
    final bytes = await File(candidatePath).readAsBytes();
    bytes[(accidentsPage - 1) * pageSize] = 0;
    asset = _archive(bytes);

    await expectInstalledDataPreserved(originalBytes);
  });

  test(
    'a candidate with the right version and missing table preserves data',
    () async {
      await _createDatabase(path);
      final originalBytes = await File(path).readAsBytes();
      await prepareAsset(includeStations: false);

      await expectInstalledDataPreserved(originalBytes);
    },
  );

  test('a failed fresh install leaves no database and can retry', () async {
    await expectLater(
      service.database,
      throwsA(isA<DatabaseBootstrapException>()),
    );
    expect(await File(path).exists(), isFalse);
    expect(await File('$path.pending').exists(), isFalse);
    await prepareAsset();

    opened = await service.database;

    expect(await readDatasetVersion(opened!), kAssetDataVersion);
    expect(assetLoads, 2);
  });

  test('unusable installed data does not become a fallback', () async {
    await File(path).writeAsBytes([1, 2, 3], flush: true);

    await expectLater(
      service.database,
      throwsA(isA<DatabaseBootstrapException>()),
    );
    expect(await File(path).readAsBytes(), [1, 2, 3]);
  });

  test('matching installed data opens without extracting the asset', () async {
    await _createDatabase(path, version: kAssetDataVersion);

    opened = await service.database;

    expect(await readDatasetVersion(opened!), kAssetDataVersion);
    expect(assetLoads, 0);
  });

  test(
    'a partial installed page is replaced despite its matching marker',
    () async {
      await _createDatabase(path, version: kAssetDataVersion);
      final installed = await databaseFactory.openDatabase(path);
      await installed.execute(
        'CREATE INDEX idx_date ON accidents(date_and_time)',
      );
      await installed.close();
      final bytes = await File(path).readAsBytes();
      await File(
        path,
      ).writeAsBytes(bytes.sublist(0, bytes.length - 1), flush: true);
      final partial = await databaseFactory.openDatabase(
        path,
        options: OpenDatabaseOptions(readOnly: true),
      );
      try {
        expect(await readDatasetVersion(partial), kAssetDataVersion);
      } finally {
        await partial.close();
      }
      await prepareAsset();

      opened = await service.database;

      expect(await opened!.query('accidents', columns: ['accident_id']), [
        {'accident_id': 'bundled-record'},
      ]);
      expect(assetLoads, 1);
    },
  );

  test('concurrent callers share one installation and database', () async {
    await prepareAsset();
    assetGate = Completer<void>();
    assetLoadStarted = Completer<void>();
    final first = service.database;
    final second = service.database;
    await assetLoadStarted!.future;
    assetGate!.complete();

    final databases = await Future.wait([first, second]);
    opened = databases.first;

    expect(databases.last, same(opened));
    expect(assetLoads, 1);
    expect(await readDatasetVersion(opened!), kAssetDataVersion);
  });
}
