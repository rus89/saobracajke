// ABOUTME: Widget tests for the year and department filter chips.
// ABOUTME: Verifies the partial-year marker and default rendering contract.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saobracajke/core/theme/app_theme.dart';
import 'package:saobracajke/presentation/ui/widgets/year_department_filter.dart';

void main() {
  Widget wrap({
    int? selectedYear = 2026,
    List<int> availableYears = const [2026, 2025, 2024],
    int? partialYear,
  }) {
    return MaterialApp(
      theme: AppTheme.dark,
      home: Scaffold(
        body: YearDepartmentFilter(
          selectedYear: selectedYear,
          availableYears: availableYears,
          selectedDept: null,
          departments: const ['BEOGRAD'],
          partialYear: partialYear,
          onYearChanged: (_) {},
          onDepartmentChanged: (_) {},
        ),
      ),
    );
  }

  testWidgets('marks the partial year in the selected chip', (tester) async {
    await tester.pumpWidget(wrap(partialYear: 2026));

    expect(find.text('2026'), findsOneWidget);
    expect(find.text('delimično'), findsOneWidget);
  });

  testWidgets('complete years carry no partial marker', (tester) async {
    await tester.pumpWidget(wrap(selectedYear: 2025));

    expect(find.text('2025'), findsOneWidget);
    expect(find.text('delimično'), findsNothing);
  });

  testWidgets('department list offers all departments plus the aggregate', (
    tester,
  ) async {
    await tester.pumpWidget(wrap());
    await tester.tap(find.byType(DropdownButton<String?>));
    await tester.pumpAndSettle();

    expect(find.text('Sve uprave'), findsWidgets);
    expect(find.text('BEOGRAD'), findsWidgets);
  });

  testWidgets('keeps both filter chips aligned when text wraps', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: SizedBox(
              width: 288,
              child: YearDepartmentFilter(
                selectedYear: 2026,
                availableYears: const [2026, 2025],
                partialYear: 2026,
                selectedDept: null,
                departments: const ['BEOGRAD'],
                onYearChanged: (_) {},
                onDepartmentChanged: (_) {},
              ),
            ),
          ),
        ),
      ),
    );

    final year = tester.getRect(find.byType(DropdownButton<int>));
    final department = tester.getRect(find.byType(DropdownButton<String?>));
    expect(year.top, department.top);
    expect(year.bottom, department.bottom);
    expect(tester.takeException(), isNull);
  });
}
