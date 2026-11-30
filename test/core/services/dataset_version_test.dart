// ABOUTME: Unit tests for dataset version detection and database replacement decisions.
// ABOUTME: Verifies the bundled version constant compares against the extracted database marker.
import 'package:flutter_test/flutter_test.dart';
import 'package:saobracajke/core/services/dataset_version.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<Database> _openDatabase({required bool withMetaTable}) {
  return databaseFactoryFfi.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      version: 1,
      onCreate: (database, version) async {
        if (withMetaTable) {
          await database.execute(
            'CREATE TABLE dataset_meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
          );
        }
      },
    ),
  );
}

void main() {
  setUpAll(sqfliteFfiInit);

  group('readDatasetVersion', () {
    late Database db;

    tearDown(() async => db.close());

    test('returns null when the version row is missing', () async {
      db = await _openDatabase(withMetaTable: true);

      expect(await readDatasetVersion(db), isNull);
    });

    test('returns the stored dataset version', () async {
      db = await _openDatabase(withMetaTable: true);
      await db.insert('dataset_meta', {
        'key': 'dataset_version',
        'value': '2026-11',
      });

      expect(await readDatasetVersion(db), '2026-11');
    });

    test('returns null when the meta table does not exist', () async {
      db = await _openDatabase(withMetaTable: false);

      expect(await readDatasetVersion(db), isNull);
    });
  });

  group('shouldReplaceDatabase', () {
    test('does not replace when the database does not exist yet', () {
      expect(
        shouldReplaceDatabase(databaseExists: false, storedVersion: null),
        isFalse,
      );
    });

    test('keeps a database whose version matches the bundled asset', () {
      expect(
        shouldReplaceDatabase(
          databaseExists: true,
          storedVersion: kAssetDataVersion,
        ),
        isFalse,
      );
    });

    test('replaces a database built from an older asset', () {
      expect(
        shouldReplaceDatabase(databaseExists: true, storedVersion: '2025-11'),
        isTrue,
      );
    });

    test('replaces a database with no recognizable version marker', () {
      expect(
        shouldReplaceDatabase(databaseExists: true, storedVersion: null),
        isTrue,
      );
    });
  });
}
