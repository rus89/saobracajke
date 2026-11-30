// ABOUTME: Abstract contract for traffic accident data access.
// ABOUTME: Defines queries for aggregates (by year, type, season, etc.) and filtered accident lists.
import '../models/accident_map_cluster.dart';
import '../models/accident_model.dart';
import '../models/dataset_info.dart';

typedef AccidentFilters = ({
  int year,
  String? department,
  String? station,
  int? month,
  String? severity,
});

/// Contract for traffic/accident data access.
/// Presentation and business logic depend on this interface;
/// the concrete implementation lives in the data layer.
abstract class TrafficRepository {
  Future<List<String>> getDepartments();

  Future<List<int>> getAvailableYears();

  /// Dataset coverage from metadata or accident dates, or null when unavailable.
  Future<DatasetInfo?> getDatasetInfo();

  Future<int> getTotalAccidentsForYear(int year, {String? department});

  Future<Map<String, int>> getAccidentTypeCountsForYear(
    int year, {
    String? department,
  });

  Future<Map<String, int>> getTopCitiesForYear(int year, {String? department});

  Future<Map<String, int>> getAccidentsBySeasonForYear(
    int year, {
    String? department,
  });

  Future<Map<String, int>> getAccidentsByTimeOfDayForYear(
    int year, {
    String? department,
  });

  Future<Map<String, int>> getAccidentsByWeekendForYear(
    int year, {
    String? department,
  });

  Future<List<AccidentModel>> getAccidents({
    DateTime? startDate,
    DateTime? endDate,
    String? department,
    String? station,
    String? keyword,
  });

  Future<List<String>> getAccidentStations(int year, {String? department});

  Future<int> getAccidentResultCount(AccidentFilters filters);

  Future<List<AccidentModel>> getAccidentResults(
    AccidentFilters filters, {
    required int offset,
    required int limit,
  });

  Future<List<AccidentMapCluster>> getAccidentMapClusters(
    int year, {
    String? department,
    String? station,
    int? month,
    String? severity,
    required double cellSize,
    AccidentMapBounds? bounds,
  });

  Future<List<AccidentModel>> getAccidentMapPins(
    int year, {
    String? department,
    String? station,
    int? month,
    String? severity,
    required AccidentMapBounds bounds,
  });

  Future<Map<int, int>> getAccidentsByMonthForYear(
    int year, {
    String? department,
  });

  Future<Map<String, Map<int, int>>> getAccidentTypesByMonthForYear(
    int year, {
    String? department,
  });

  Future<Map<String, int>> getAccidentsByStationForDepartment(
    int year,
    String department,
  );
}
