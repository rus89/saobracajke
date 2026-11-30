// ABOUTME: Data version marker and helpers for detecting a stale extracted database.
// ABOUTME: Compares the bundled asset's version with the stored dataset_meta marker.
import 'package:sqflite/sqflite.dart';

/// Version of the dataset bundled in `assets/db/serbian_traffic.db.zip`.
/// Must match the `dataset_version` row in the database's `dataset_meta` table.
const String kAssetDataVersion = '2026-11';

/// Whether an already extracted database must be replaced because its data
/// version differs from the bundled asset's version.
bool shouldReplaceDatabase({
  required bool databaseExists,
  required String? storedVersion,
}) => databaseExists && storedVersion != kAssetDataVersion;

/// Reads the dataset version stored in [db].
/// Returns null when the marker table or row is missing (older or foreign DB).
Future<String?> readDatasetVersion(Database db) async {
  try {
    final rows = await db.query(
      'dataset_meta',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: ['dataset_version'],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  } on DatabaseException catch (_) {
    return null;
  }
}
