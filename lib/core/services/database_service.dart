// ABOUTME: Singleton service that extracts the SQLite database from a bundled zip asset on first launch.
// ABOUTME: Opens the database read-only and throws DatabaseBootstrapException on failure.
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

  static const String _dbName = "serbian_traffic.db";
  static const String _zipName = "serbian_traffic.db.zip";

  static final DatabaseService _instance = DatabaseService._internal();

  Database? _database;

  //-------------------------------------------------------------------------------
  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  //-------------------------------------------------------------------------------
  Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, _dbName);

    if (await databaseExists(path)) {
      final storedVersion = await _readStoredDatasetVersion(path);
      if (shouldReplaceDatabase(
        databaseExists: true,
        storedVersion: storedVersion,
      )) {
        debugPrint(
          "♻️ Bundled data changed ('$storedVersion' → '$kAssetDataVersion'). Re-extracting...",
        );
        await _replaceDatabase(path);
      }
    }

    if (!await databaseExists(path)) {
      await _extractDatabase(path);
    } else {
      debugPrint("✅ Database already exists.");
    }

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
      return await readDatasetVersion(db);
    } catch (e, st) {
      debugPrint("⚠️ Could not read existing data version: $e");
      debugPrint("$st");
      return null;
    } finally {
      await db?.close();
    }
  }

  //-------------------------------------------------------------------------------
  Future<void> _replaceDatabase(String path) async {
    try {
      await deleteDatabase(path);
    } catch (e, st) {
      debugPrint("❌ Could not remove outdated database: $e");
      debugPrint("$st");
      throw DatabaseBootstrapException(
        'Could not replace the bundled data. Please try again.',
        e,
      );
    }
  }

  //-------------------------------------------------------------------------------
  Future<void> _extractDatabase(String path) async {
    debugPrint("⏳ Database not found. Extracting from asset...");

    try {
      final ByteData data = await rootBundle.load(
        join("assets", "db", _zipName),
      );
      final List<int> bytes = data.buffer.asUint8List();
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
