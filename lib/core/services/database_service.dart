// ABOUTME: Installs and validates the bundled SQLite dataset before opening it read-only.
// ABOUTME: Keeps the installed dataset available when an update fails.
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import 'dataset_version.dart';

//-------------------------------------------------------------------------------
/// Thrown when database extraction or opening fails during bootstrap.
/// Callers can show a user-visible message and offer retry.
class DatabaseBootstrapException implements Exception {
  DatabaseBootstrapException(this.message, [this.cause]);

  final String message;
  final Object? cause;

  @override
  String toString() => cause != null ? '$message: $cause' : message;
}

//-------------------------------------------------------------------------------
class DatabaseService {
  factory DatabaseService() => _instance;

  DatabaseService._internal();

  @visibleForTesting
  DatabaseService.forTesting() : this._internal();

  static const String _dbName = "serbian_traffic.db";
  static const String _zipName = "serbian_traffic.db.zip";

  static final DatabaseService _instance = DatabaseService._internal();

  Future<Database>? _initialization;

  //-------------------------------------------------------------------------------
  Future<Database> get database => _initialization ??= _initDatabase().onError((
    Object error,
    StackTrace stackTrace,
  ) {
    _initialization = null;
    Error.throwWithStackTrace(error, stackTrace);
  });

  //-------------------------------------------------------------------------------
  Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, _dbName);

    final hasInstalledDatabase = await databaseExists(path);
    if (hasInstalledDatabase) {
      final storedVersion = await _readStoredDatasetVersion(path);
      if (!shouldReplaceDatabase(
        databaseExists: true,
        storedVersion: storedVersion,
      )) {
        return _openDatabase(path);
      }
    }

    try {
      await _installBundledDatabase(path);
    } catch (e, st) {
      debugPrint('❌ Bundled database installation failed: $e\n$st');
      if (hasInstalledDatabase) {
        try {
          final database = await _openValidatedDatabase(path);
          debugPrint('⚠️ Using the installed dataset after the update failed.');
          return database;
        } catch (fallbackError, fallbackStack) {
          debugPrint(
            '❌ Installed database is unusable: $fallbackError\n$fallbackStack',
          );
        }
      }
      if (e is DatabaseBootstrapException) rethrow;
      throw DatabaseBootstrapException(
        'Could not prepare database. Please try again.',
        e,
      );
    }
    return _openDatabase(path);
  }

  //-------------------------------------------------------------------------------
  Future<Database> _openDatabase(String path) async {
    try {
      return await openDatabase(path, readOnly: true);
    } catch (e, st) {
      debugPrint("❌ Database open failed: $e");
      debugPrint("$st");
      throw DatabaseBootstrapException(
        'Could not open database. Please try again.',
        e,
      );
    }
  }

  //-------------------------------------------------------------------------------
  Future<String?> _readStoredDatasetVersion(String path) async {
    Database? db;
    try {
      db = await openDatabase(path, readOnly: true);
      final version = await readDatasetVersion(db);
      if (version == kAssetDataVersion) {
        // A partial final page can still leave the version marker readable.
        final pages = await db.rawQuery('PRAGMA page_size');
        final pageSize = pages.single.values.single as int;
        final length = await File(path).length();
        if (length % pageSize != 0) return null;
      }
      return version;
    } catch (e, st) {
      debugPrint("⚠️ Could not read existing data version: $e");
      debugPrint("$st");
      return null;
    } finally {
      await db?.close();
    }
  }

  //-------------------------------------------------------------------------------
  Future<void> _installBundledDatabase(String path) async {
    final staged = File('$path.pending');
    try {
      await staged.parent.create(recursive: true);
      await _extractDatabase(staged.path);
      final database = await _openValidatedDatabase(
        staged.path,
        expectedVersion: kAssetDataVersion,
      );
      await database.close();
      // A same-directory rename replaces the live file in one operation.
      await staged.rename(path);
    } finally {
      try {
        if (await staged.exists()) await staged.delete();
      } on FileSystemException catch (e) {
        debugPrint('⚠️ Could not remove the staged database: $e');
      }
    }
  }

  //-------------------------------------------------------------------------------
  Future<Database> _openValidatedDatabase(
    String path, {
    String? expectedVersion,
  }) async {
    final database = await openDatabase(path, readOnly: true);
    try {
      if (expectedVersion != null &&
          await readDatasetVersion(database) != expectedVersion) {
        throw const FormatException(
          'Dataset version does not match the bundle.',
        );
      }
      final integrity = await database.rawQuery('PRAGMA integrity_check(1)');
      if (integrity.length != 1 || integrity.single.values.single != 'ok') {
        throw FormatException('Dataset integrity check failed: $integrity');
      }
      final accidents = await database.rawQuery('''
        SELECT a.accident_id, a.date_and_time, a.latitude, a.longitude,
               a.participants, a.official_desc, d.name AS department,
               s.name AS station, t.name AS type
        FROM accidents a
        JOIN departments d ON d.id = a.department_id
        JOIN stations s ON s.id = a.station_id
        JOIN types t ON t.id = a.type_id
        LIMIT 1
      ''');
      if (accidents.isEmpty) {
        throw const FormatException('Dataset has no usable accident records.');
      }
      return database;
    } catch (_) {
      await database.close();
      rethrow;
    }
  }

  //-------------------------------------------------------------------------------
  Future<void> _extractDatabase(String path) async {
    debugPrint("⏳ Extracting the bundled dataset...");

    try {
      final ByteData data = await rootBundle.load(
        join("assets", "db", _zipName),
      );
      final List<int> bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      final Archive archive = ZipDecoder().decodeBytes(bytes);

      bool extracted = false;
      for (final file in archive) {
        // Defense-in-depth: reject any entry with path separators before
        // matching — prevents path traversal if the asset is ever replaced
        // with untrusted content.
        if (file.name.contains('/') || file.name.contains('\\')) continue;
        if (file.name != _dbName) continue;
        final data = file.content as List<int>;
        await File(path).writeAsBytes(data, flush: true);
        extracted = true;
        debugPrint("✅ Database extracted to: $path");
        break;
      }

      if (!extracted || !await databaseExists(path)) {
        throw DatabaseBootstrapException(
          'Database asset is missing or invalid (no "$_dbName" in archive)',
        );
      }
    } catch (e, st) {
      debugPrint("❌ Database extraction failed: $e");
      debugPrint("$st");
      if (e is DatabaseBootstrapException) rethrow;
      throw DatabaseBootstrapException(
        'Could not prepare database. Please try again.',
        e,
      );
    }
  }
}
