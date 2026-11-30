// ABOUTME: SQLite-backed implementation of the TrafficRepository interface.
// ABOUTME: Queries the local accidents database for dashboard aggregates and filtered accident lists.
import 'package:sqflite/sqflite.dart';

import '../../core/services/database_service.dart';
import '../../domain/accident_types.dart';
import '../../domain/models/accident_map_cluster.dart';
import '../../domain/models/accident_model.dart';
import '../../domain/models/dataset_info.dart';
import '../../domain/repositories/traffic_repository.dart';

class SqliteTrafficRepository implements TrafficRepository {
  SqliteTrafficRepository({Future<Database> Function()? databaseProvider})
    : _databaseProvider = databaseProvider;
  final Future<Database> Function()? _databaseProvider;
  final DatabaseService _dbService = DatabaseService();

  Future<Database> get _db async =>
      _databaseProvider != null ? _databaseProvider() : _dbService.database;

  @override
  Future<List<String>> getDepartments() async {
    final db = await _db;
    final res = await db.query('departments', orderBy: 'name ASC');
    return res.map((e) => e['name'] as String).toList();
  }

  @override
  Future<List<int>> getAvailableYears() async {
    final db = await _db;
    final res = await db.rawQuery(
      "SELECT DISTINCT strftime('%Y', date_and_time) as year FROM accidents ORDER BY year DESC",
    );
    return res.map((e) => int.parse(e['year'] as String)).toList();
  }

  @override
  Future<DatasetInfo?> getDatasetInfo() async {
    final db = await _db;
    final metadataTables = await db.query(
      'sqlite_master',
      columns: ['name'],
      where: 'name = ?',
      whereArgs: ['dataset_meta'],
    );
    if (metadataTables.isEmpty) {
      final coverage = (await db.rawQuery('''
        SELECT date(MIN(date_and_time)) AS first_date,
               date(MAX(date_and_time)) AS latest_date,
               COUNT(*) AS row_count
        FROM accidents
      ''')).single;
      final firstDate = DateTime.tryParse(
        coverage['first_date'] as String? ?? '',
      );
      final latestDate = DateTime.tryParse(
        coverage['latest_date'] as String? ?? '',
      );
      if (firstDate == null || latestDate == null) return null;
      return DatasetInfo(
        version: 'unversioned',
        firstDate: firstDate,
        latestDate: latestDate,
        rowCount: coverage['row_count'] as int,
      );
    }
    final rows = await db.query('dataset_meta');
    final meta = <String, String>{};
    for (final row in rows) {
      final key = row['key'];
      final value = row['value'];
      if (key is String && value is String) meta[key] = value;
    }
    final version = meta['dataset_version'];
    final firstDate = DateTime.tryParse(meta['first_date'] ?? '');
    final latestDate = DateTime.tryParse(meta['latest_date'] ?? '');
    final rowCount = int.tryParse(meta['row_count'] ?? '');
    if (version == null ||
        firstDate == null ||
        latestDate == null ||
        rowCount == null) {
      return null;
    }
    return DatasetInfo(
      version: version,
      firstDate: firstDate,
      latestDate: latestDate,
      rowCount: rowCount,
    );
  }

  @override
  Future<int> getTotalAccidentsForYear(int year, {String? department}) async {
    final db = await _db;

    String whereClause = "strftime('%Y', a.date_and_time) = ?";
    final List<dynamic> args = [year.toString()];

    if (department != null && department.isNotEmpty) {
      whereClause += " AND d.name = ?";
      args.add(department);
    }

    final sql =
        '''
      SELECT COUNT(*) as cnt
      FROM accidents a
      JOIN departments d ON a.department_id = d.id
      WHERE $whereClause
    ''';

    final result = await db.rawQuery(sql, args);
    return Sqflite.firstIntValue(result) ?? 0;
  }

  @override
  Future<Map<String, int>> getAccidentTypeCountsForYear(
    int year, {
    String? department,
  }) async {
    final db = await _db;

    String whereClause = "strftime('%Y', a.date_and_time) = ?";
    final List<dynamic> args = [year.toString()];

    if (department != null && department.isNotEmpty) {
      whereClause += " AND d.name = ?";
      args.add(department);
    }

    final sql =
        '''
      SELECT t.name, COUNT(*) as cnt
      FROM accidents a
      JOIN types t ON a.type_id = t.id
      JOIN departments d ON a.department_id = d.id
      WHERE $whereClause
      GROUP BY t.name
      ORDER BY cnt DESC
    ''';

    final result = await db.rawQuery(sql, args);
    final raw = Map.fromEntries(
      result.map(
        (final row) => MapEntry(row['name'] as String, row['cnt'] as int),
      ),
    );
    return AccidentTypes.normalizeCounts(raw);
  }

  @override
  Future<Map<String, int>> getTopCitiesForYear(
    int year, {
    String? department,
  }) async {
    final db = await _db;

    String whereClause = "strftime('%Y', a.date_and_time) = ?";
    final List<dynamic> args = [year.toString()];

    if (department != null && department.isNotEmpty) {
      whereClause += " AND d.name = ?";
      args.add(department);
    }

    final sql =
        '''
      SELECT s.name, COUNT(*) as cnt
      FROM accidents a
      JOIN stations s ON a.station_id = s.id
      JOIN departments d ON a.department_id = d.id
      WHERE $whereClause
      GROUP BY s.name
      ORDER BY cnt DESC
      LIMIT 10
    ''';

    final result = await db.rawQuery(sql, args);
    return Map.fromEntries(
      result.map(
        (final row) => MapEntry(row['name'] as String, row['cnt'] as int),
      ),
    );
  }

  @override
  Future<Map<String, int>> getAccidentsBySeasonForYear(
    int year, {
    String? department,
  }) async {
    final db = await _db;

    String whereClause = "strftime('%Y', a.date_and_time) = ?";
    final List<dynamic> args = [year.toString()];

    String deptJoin = '';
    if (department != null && department.isNotEmpty) {
      deptJoin = 'JOIN departments d ON a.department_id = d.id';
      whereClause += " AND d.name = ?";
      args.add(department);
    }

    final sql =
        '''
      SELECT season, COUNT(*) as cnt FROM (
        SELECT 
          CASE
            WHEN CAST(strftime('%m', a.date_and_time) AS INTEGER) BETWEEN 3 AND 5 THEN 'Proleće'
            WHEN CAST(strftime('%m', a.date_and_time) AS INTEGER) BETWEEN 6 AND 8 THEN 'Leto'
            WHEN CAST(strftime('%m', a.date_and_time) AS INTEGER) BETWEEN 9 AND 11 THEN 'Jesen'
            ELSE 'Zima'
          END AS season
        FROM accidents a
        $deptJoin
        WHERE $whereClause
      )
      GROUP BY season
    ''';

    final result = await db.rawQuery(sql, args);
    return Map.fromEntries(
      result.map(
        (final row) => MapEntry(row['season'] as String, row['cnt'] as int),
      ),
    );
  }

  @override
  Future<Map<String, int>> getAccidentsByTimeOfDayForYear(
    int year, {
    String? department,
  }) async {
    final db = await _db;

    String whereClause = "strftime('%Y', a.date_and_time) = ?";
    final List<dynamic> args = [year.toString()];

    String deptJoin = '';
    if (department != null && department.isNotEmpty) {
      deptJoin = 'JOIN departments d ON a.department_id = d.id';
      whereClause += " AND d.name = ?";
      args.add(department);
    }

    final sql =
        '''
      SELECT time_period, COUNT(*) as cnt FROM (
        SELECT 
          CASE
            WHEN CAST(strftime('%H', a.date_and_time) AS INTEGER) BETWEEN 0 AND 5 THEN 'Noć (00-06)'
            WHEN CAST(strftime('%H', a.date_and_time) AS INTEGER) BETWEEN 6 AND 11 THEN 'Jutro (06-12)'
            WHEN CAST(strftime('%H', a.date_and_time) AS INTEGER) BETWEEN 12 AND 17 THEN 'Popodne (12-18)'
            ELSE 'Veče (18-00)'
          END AS time_period
        FROM accidents a
        $deptJoin
        WHERE $whereClause
      )
      GROUP BY time_period
    ''';

    final result = await db.rawQuery(sql, args);
    return Map.fromEntries(
      result.map(
        (final row) =>
            MapEntry(row['time_period'] as String, row['cnt'] as int),
      ),
    );
  }

  @override
  Future<Map<String, int>> getAccidentsByWeekendForYear(
    int year, {
    String? department,
  }) async {
    final db = await _db;

    String whereClause = "strftime('%Y', a.date_and_time) = ?";
    final List<dynamic> args = [year.toString()];

    String deptJoin = '';
    if (department != null && department.isNotEmpty) {
      deptJoin = 'JOIN departments d ON a.department_id = d.id';
      whereClause += " AND d.name = ?";
      args.add(department);
    }

    final sql =
        '''
      SELECT day_type, COUNT(*) as cnt FROM (
        SELECT 
          CASE
            WHEN CAST(strftime('%w', a.date_and_time) AS INTEGER) IN (0, 6) THEN 'Vikend'
            ELSE 'Radni dan'
          END AS day_type
        FROM accidents a
        $deptJoin
        WHERE $whereClause
      )
      GROUP BY day_type
    ''';

    final result = await db.rawQuery(sql, args);
    return Map.fromEntries(
      result.map(
        (final row) => MapEntry(row['day_type'] as String, row['cnt'] as int),
      ),
    );
  }

  @override
  Future<List<AccidentModel>> getAccidents({
    DateTime? startDate,
    DateTime? endDate,
    String? department,
    String? station,
    String? keyword,
  }) async {
    String whereClause = "1=1";
    final List<dynamic> args = [];

    if (startDate != null && endDate != null) {
      final isoStart = startDate.toIso8601String();
      final isoEnd = endDate.toIso8601String();
      var storedStart = isoStart.replaceFirst('T', ' ');
      if (startDate.millisecond == 0 && startDate.microsecond == 0) {
        storedStart = storedStart.replaceFirst('.000', '');
      }
      whereClause += '''
        AND (
          (a.date_and_time BETWEEN ? AND ?
            AND substr(a.date_and_time, 11, 1) != 'T')
          OR (a.date_and_time BETWEEN ? AND ?
            AND substr(a.date_and_time, 11, 1) = 'T')
        )
      ''';
      args.addAll([
        storedStart,
        isoEnd.replaceFirst('T', ' '),
        isoStart,
        isoEnd,
      ]);
    }

    if (department != null && department.isNotEmpty) {
      whereClause += " AND d.name = ?";
      args.add(department);
    }

    if (station != null && station.isNotEmpty) {
      whereClause += " AND s.name = ?";
      args.add(station);
    }

    if (keyword != null && keyword.isNotEmpty) {
      whereClause += " AND (a.participants LIKE ? OR a.accident_id LIKE ?)";
      args.add('%$keyword%');
      args.add('%$keyword%');
    }

    return _queryAccidents(whereClause, args, limit: 1000);
  }

  Future<List<AccidentModel>> _queryAccidents(
    String whereClause,
    List<Object?> args, {
    int? limit,
    int offset = 0,
  }) async {
    final db = await _db;
    final sql =
        '''
      SELECT 
        a.accident_id, 
        a.date_and_time, 
        a.latitude, 
        a.longitude, 
        a.participants, 
        a.official_desc,
        d.name as dept_name,
        s.name as station_name,
        t.name as type_name
      FROM accidents a
      JOIN departments d ON a.department_id = d.id
      JOIN stations s ON a.station_id = s.id
      JOIN types t ON a.type_id = t.id
      WHERE $whereClause
      ORDER BY a.date_and_time DESC, a.rowid ASC
      ${limit == null ? '' : 'LIMIT $limit OFFSET $offset'}
    ''';

    final result = await db.rawQuery(sql, args);
    return result.map((final row) => AccidentModel.fromSql(row)).toList();
  }

  @override
  Future<List<AccidentMapCluster>> getAccidentMapClusters(
    int year, {
    String? department,
    String? station,
    int? month,
    String? severity,
    required double cellSize,
    AccidentMapBounds? bounds,
  }) async {
    if (!cellSize.isFinite || cellSize <= 0) {
      throw ArgumentError.value(
        cellSize,
        'cellSize',
        'Must be finite and positive',
      );
    }
    final filter = await _mapFilter((
      year: year,
      department: department,
      station: station,
      month: month,
      severity: severity,
    ), bounds: bounds);
    final db = await _db;
    final rows = await db.rawQuery(
      '''
      SELECT
        CAST((a.latitude + 90) / ? AS INTEGER) AS latitude_cell,
        CAST((a.longitude + 180) / ? AS INTEGER) AS longitude_cell,
        AVG(a.latitude) AS latitude,
        AVG(a.longitude) AS longitude,
        COUNT(*) AS count
      FROM accidents a
      JOIN departments d ON a.department_id = d.id
      WHERE ${filter.whereClause}
      GROUP BY latitude_cell, longitude_cell
      ORDER BY latitude_cell, longitude_cell
      ''',
      [cellSize, cellSize, ...filter.args],
    );
    return rows
        .map(
          (row) => AccidentMapCluster(
            lat: (row['latitude'] as num).toDouble(),
            lng: (row['longitude'] as num).toDouble(),
            count: row['count'] as int,
          ),
        )
        .toList();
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
    final filter = await _mapFilter((
      year: year,
      department: department,
      station: station,
      month: month,
      severity: severity,
    ), bounds: bounds);
    return _queryAccidents(filter.whereClause, filter.args);
  }

  @override
  Future<List<String>> getAccidentStations(
    int year, {
    String? department,
  }) async {
    final filter = await _accidentFilter((
      year: year,
      department: department,
      station: null,
      month: null,
      severity: null,
    ));
    final db = await _db;
    final rows = await db.rawQuery('''
      SELECT DISTINCT s.name
      FROM accidents a
      JOIN stations s ON a.station_id = s.id
      JOIN departments d ON a.department_id = d.id
      WHERE ${filter.whereClause}
      ORDER BY s.name ASC
    ''', filter.args);
    return rows.map((row) => row['name'] as String).toList();
  }

  @override
  Future<int> getAccidentResultCount(AccidentFilters filters) async {
    final filter = await _accidentFilter(filters);
    final db = await _db;
    final rows = await db.rawQuery('''
      SELECT COUNT(*) FROM accidents a
      JOIN departments d ON a.department_id = d.id
      WHERE ${filter.whereClause}
    ''', filter.args);
    return Sqflite.firstIntValue(rows) ?? 0;
  }

  @override
  Future<List<AccidentModel>> getAccidentResults(
    AccidentFilters filters, {
    required int offset,
    required int limit,
  }) async {
    if (offset < 0) {
      throw ArgumentError.value(offset, 'offset', 'Must be nonnegative');
    }
    if (limit <= 0) {
      throw ArgumentError.value(limit, 'limit', 'Must be positive');
    }
    final filter = await _accidentFilter(filters);
    return _queryAccidents(
      filter.whereClause,
      filter.args,
      limit: limit,
      offset: offset,
    );
  }

  Future<({String whereClause, List<Object?> args})> _accidentFilter(
    AccidentFilters filters,
  ) async {
    final month = filters.month;
    if (month != null && (month < 1 || month > 12)) {
      throw ArgumentError.value(month, 'month', 'Must be between 1 and 12');
    }
    final start = DateTime(filters.year, month ?? 1);
    final end = month == null
        ? DateTime(filters.year + 1)
        : DateTime(filters.year, month + 1);
    String dateBound(DateTime date) =>
        '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-01';
    var whereClause = 'a.date_and_time >= ? AND a.date_and_time < ?';
    final args = <Object?>[dateBound(start), dateBound(end)];
    if (filters.department != null && filters.department!.isNotEmpty) {
      whereClause += ' AND d.name = ?';
      args.add(filters.department);
    }
    if (filters.station != null && filters.station!.isNotEmpty) {
      whereClause +=
          ' AND a.station_id IN (SELECT id FROM stations WHERE name = ?)';
      args.add(filters.station);
    }
    if (filters.severity != null && filters.severity!.isNotEmpty) {
      final db = await _db;
      final types = await db.query('types');
      final canonical = AccidentTypes.normalize(filters.severity);
      final ids = types
          .where(
            (row) =>
                AccidentTypes.normalize(row['name'] as String?) == canonical,
          )
          .map((row) => row['id'])
          .toList();
      if (ids.isEmpty) {
        whereClause += ' AND 0 = 1';
      } else {
        whereClause +=
            ' AND a.type_id IN (${List.filled(ids.length, '?').join(', ')})';
        args.addAll(ids);
      }
    }
    return (whereClause: whereClause, args: args);
  }

  Future<({String whereClause, List<Object?> args})> _mapFilter(
    AccidentFilters filters, {
    AccidentMapBounds? bounds,
  }) async {
    final filter = await _accidentFilter(filters);
    var whereClause =
        '''
      ${filter.whereClause}
      AND a.latitude BETWEEN -85.05112878 AND 85.05112878
      AND a.longitude BETWEEN -180 AND 180
      AND a.latitude != 0 AND a.longitude != 0
    ''';
    final args = filter.args;
    if (bounds != null) {
      whereClause += '''
        AND a.latitude BETWEEN ? AND ?
        AND a.longitude BETWEEN ? AND ?
      ''';
      args.addAll([bounds.south, bounds.north, bounds.west, bounds.east]);
    }
    return (whereClause: whereClause, args: args);
  }

  @override
  Future<Map<int, int>> getAccidentsByMonthForYear(
    int year, {
    String? department,
  }) async {
    final db = await _db;

    String whereClause = "strftime('%Y', a.date_and_time) = ?";
    final List<dynamic> args = [year.toString()];

    if (department != null && department.isNotEmpty) {
      whereClause += " AND d.name = ?";
      args.add(department);
    }

    final sql =
        '''
    SELECT 
      CAST(strftime('%m', a.date_and_time) AS INTEGER) as month,
      COUNT(*) as cnt
    FROM accidents a
    JOIN departments d ON a.department_id = d.id
    WHERE $whereClause
    GROUP BY month
    ORDER BY month ASC
  ''';

    final result = await db.rawQuery(sql, args);
    final monthCounts = <int, int>{};

    // Initialize all months with 0
    for (int i = 1; i <= 12; i++) {
      monthCounts[i] = 0;
    }

    // Fill in actual values
    for (final row in result) {
      monthCounts[row['month'] as int] = row['cnt'] as int;
    }

    return monthCounts;
  }

  @override
  Future<Map<String, Map<int, int>>> getAccidentTypesByMonthForYear(
    int year, {
    String? department,
  }) async {
    final db = await _db;

    String whereClause = "strftime('%Y', a.date_and_time) = ?";
    final List<dynamic> args = [year.toString()];

    if (department != null && department.isNotEmpty) {
      whereClause += " AND d.name = ?";
      args.add(department);
    }

    final sql =
        '''
    SELECT 
      t.name,
      CAST(strftime('%m', a.date_and_time) AS INTEGER) as month,
      COUNT(*) as cnt
    FROM accidents a
    JOIN types t ON a.type_id = t.id
    JOIN departments d ON a.department_id = d.id
    WHERE $whereClause
    GROUP BY t.name, month
    ORDER BY t.name, month ASC
  ''';

    final result = await db.rawQuery(sql, args);
    final typeMonthCounts = <String, Map<int, int>>{};

    for (final row in result) {
      final rawName = row['name'] as String;
      final canonicalType = AccidentTypes.normalize(rawName);
      final month = row['month'] as int;
      final count = row['cnt'] as int;
      typeMonthCounts.putIfAbsent(
        canonicalType,
        () => {for (int i = 1; i <= 12; i++) i: 0},
      );
      typeMonthCounts[canonicalType]![month] =
          (typeMonthCounts[canonicalType]![month] ?? 0) + count;
    }

    return typeMonthCounts;
  }

  @override
  Future<Map<String, int>> getAccidentsByStationForDepartment(
    int year,
    String department,
  ) async {
    final db = await _db;

    final sql = '''
    SELECT s.name, COUNT(*) as cnt
    FROM accidents a
    JOIN stations s ON a.station_id = s.id
    JOIN departments d ON a.department_id = d.id
    WHERE strftime('%Y', a.date_and_time) = ?
      AND d.name = ?
    GROUP BY s.name
    ORDER BY cnt DESC
    LIMIT 20
  ''';

    final result = await db.rawQuery(sql, [year.toString(), department]);
    return Map.fromEntries(
      result.map(
        (final row) => MapEntry(row['name'] as String, row['cnt'] as int),
      ),
    );
  }
}
