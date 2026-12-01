// ABOUTME: Checks monthly chart coverage and distinguishes missing data from zero crashes.
// ABOUTME: Verifies month positions and availability labels across display sizes.
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saobracajke/core/theme/app_theme.dart';
import 'package:saobracajke/presentation/ui/widgets/dashboard/section_two_charts.dart';

void main() {
  Future<void> showCharts(
    WidgetTester tester, {
    Set<int>? availableMonths,
    double width = 1280,
    double textScale = 1,
  }) async {
    tester.view.physicalSize = Size(width, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
          child: Scaffold(
            body: SingleChildScrollView(
              child: SectionTwoCharts(
                monthlyAccidents: const {1: 1234, 10: 3},
                typeMonthlyAccidents: const {
                  'Sa povređenim licima': {1: 1234, 10: 3},
                },
                stationAccidents: const {},
                availableMonths: availableMonths,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'both charts omit uncovered months but preserve available zeros',
    (tester) async {
      await showCharts(
        tester,
        availableMonths: {for (var m = 1; m <= 10; m++) m},
      );

      final charts = tester
          .widgetList<LineChart>(find.byType(LineChart))
          .toList();
      expect(charts, hasLength(2));
      for (final chart in charts) {
        expect(chart.data.minX, 1);
        expect(chart.data.maxX, 12);
        final line = chart.data.lineBarsData.first;
        final tooltip = chart.data.lineTouchData.touchTooltipData
            .getTooltipItems([LineBarSpot(line, 0, line.spots.first)]);
        expect(tooltip.first!.text, '1.234');
        for (final line in chart.data.lineBarsData) {
          expect(
            line.spots.map((spot) => spot.x),
            List.generate(10, (i) => i + 1),
          );
          expect(line.spots.singleWhere((spot) => spot.x == 2).y, 0);
        }
      }
      expect(find.text('* Nema podataka: Nov, Dec'), findsNWidgets(2));
      expect(find.text('Nov*'), findsNWidgets(2));
      expect(find.text('Dec*'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('full or unknown coverage retains all months without warning', (
    tester,
  ) async {
    for (final coverage in [
      null,
      {for (var m = 1; m <= 12; m++) m},
    ]) {
      await showCharts(tester, availableMonths: coverage);
      for (final chart in tester.widgetList<LineChart>(
        find.byType(LineChart),
      )) {
        expect(chart.data.lineBarsData.single.spots, hasLength(12));
      }
      expect(find.textContaining('Nema podataka'), findsNothing);
    }
  });

  testWidgets(
    'availability stays readable at 320 pixels and double text size',
    (tester) async {
      await showCharts(
        tester,
        availableMonths: {for (var m = 1; m <= 10; m++) m},
        width: 320,
        textScale: 2,
      );
      expect(find.text('* Nema podataka: Nov, Dec'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    },
  );
}
