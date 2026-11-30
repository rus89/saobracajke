// ABOUTME: Metadata about the bundled accident dataset: version, coverage dates, row count.
// ABOUTME: Derives whether the newest covered year is still partial.
class DatasetInfo {
  const DatasetInfo({
    required this.version,
    required this.firstDate,
    required this.latestDate,
    required this.rowCount,
  });

  /// Stored data version marker, or `unversioned` when coverage is inferred.
  final String version;

  /// First accident date covered by the bundle.
  final DateTime firstDate;

  /// Last accident date covered by the bundle.
  final DateTime latestDate;

  /// Number of accident rows in the bundle.
  final int rowCount;

  /// Latest calendar year covered by the dataset.
  int get latestYear => latestDate.year;

  /// Whether the latest year has records for only part of the year.
  bool get isLatestYearPartial => latestDate.month < 12;

  /// Last year that has data for every month.
  int get lastCompleteYear =>
      isLatestYearPartial ? latestDate.year - 1 : latestDate.year;

  /// Last month with records in the partial year (1–12).
  int get partialThroughMonth => latestDate.month;
}
