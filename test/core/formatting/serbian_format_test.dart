// ABOUTME: Checks Serbian Latin presentation independent of the host locale.
// ABOUTME: Covers grouped counts, decimal percentages, dates, and times.
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:saobracajke/core/formatting/serbian_format.dart';

void main() {
  test('uses Serbian number separators even with an English host locale', () {
    Intl.withLocale('en_US', () {
      expect(formatCount(12345), '12.345');
      expect(formatCount(-1234), '-1.234');
      expect(formatDecimal(25.5), '25,5');
      expect(formatDecimal(0), '0,0');
    });
  });

  test('formats Serbian dates and 24-hour times', () {
    final date = DateTime(2026, 1, 9, 9, 5);
    expect(formatDate(date), '9.1.2026.');
    expect(formatTime(date), '09:05');
  });
}
