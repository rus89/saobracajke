// ABOUTME: Serbian Latin number, date, and time presentation for public data.
// ABOUTME: Keeps dashboard, chart, map, and dataset labels consistent.
import 'package:intl/intl.dart';

final _countFormat = NumberFormat.decimalPattern('sr_Latn');
final _decimalFormat = NumberFormat('0.0', 'sr_Latn');

String formatCount(num value) => _countFormat.format(value);
String formatDecimal(num value) => _decimalFormat.format(value);
String formatDate(DateTime date) => '${date.day}.${date.month}.${date.year}.';
String formatTime(DateTime date) =>
    '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
