// ABOUTME: Unit tests for DatasetInfo coverage calculations.
// ABOUTME: Verifies partial latest year detection and last complete year derivation.
import 'package:flutter_test/flutter_test.dart';
import 'package:saobracajke/domain/models/dataset_info.dart';

void main() {
  group('DatasetInfo', () {
    test('latest year is partial when the newest record predates December', () {
      final info = DatasetInfo(
        version: '2026-11',
        firstDate: DateTime(2015, 1, 1),
        latestDate: DateTime(2026, 10, 31),
        rowCount: 378795,
      );

      expect(info.isLatestYearPartial, isTrue);
      expect(info.latestYear, 2026);
      expect(info.lastCompleteYear, 2025);
      expect(info.partialThroughMonth, 10);
    });

    test('latest year is complete when the newest record is in December', () {
      final info = DatasetInfo(
        version: '2026-12',
        firstDate: DateTime(2015, 1, 1),
        latestDate: DateTime(2026, 12, 31),
        rowCount: 380000,
      );

      expect(info.isLatestYearPartial, isFalse);
      expect(info.lastCompleteYear, 2026);
    });
  });
}
