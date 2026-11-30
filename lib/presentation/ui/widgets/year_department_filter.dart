// ABOUTME: Reusable filter widget with year and police department dropdown selectors.
// ABOUTME: Chip-style presentation on both home screen and map overlay.
import 'package:flutter/material.dart';
import 'package:saobracajke/core/theme/app_spacing.dart';
import 'package:saobracajke/core/theme/app_theme.dart';

class YearDepartmentFilter extends StatelessWidget {
  const YearDepartmentFilter({
    super.key,
    required this.selectedYear,
    required this.availableYears,
    this.partialYear,
    required this.selectedDept,
    required this.departments,
    required this.onYearChanged,
    required this.onDepartmentChanged,
  });

  final int? selectedYear;
  final List<int> availableYears;

  /// Newest year with data for only part of the year, marked in the picker.
  final int? partialYear;
  final String? selectedDept;
  final List<String> departments;
  final ValueChanged<int?>? onYearChanged;
  final ValueChanged<String?>? onDepartmentChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      localeForSubtree: const Locale('sr', 'RS'),
      label: 'Filteri po godini i policijskoj upravi',
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _Chip<int>(
                value: selectedYear,
                items: availableYears
                    .map(
                      (y) => DropdownMenuItem(
                        value: y,
                        child: _YearLabel(year: y, isPartial: y == partialYear),
                      ),
                    )
                    .toList(),
                hint: 'Godina',
                onChanged: onYearChanged,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: _Chip<String?>(
                value: selectedDept,
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Sve uprave'),
                  ),
                  ...departments.map(
                    (d) => DropdownMenuItem<String?>(value: d, child: Text(d)),
                  ),
                ],
                hint: 'Uprava',
                onChanged: onDepartmentChanged,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Chip<T> extends StatelessWidget {
  const _Chip({
    required this.value,
    required this.items,
    required this.hint,
    required this.onChanged,
  });

  final T? value;
  final List<DropdownMenuItem<T>> items;
  final String hint;
  final ValueChanged<T?>? onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSpacing.minTouchTarget),
      child: Container(
        decoration: BoxDecoration(
          color: AppTheme.surface,
          border: Border.all(color: AppTheme.outline),
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<T>(
            isExpanded: true,
            itemHeight: null,
            value: value,
            hint: Text(
              hint,
              style: theme.textTheme.labelLarge?.copyWith(
                color: AppTheme.primary,
                letterSpacing: 0.5,
              ),
            ),
            dropdownColor: AppTheme.surfaceElevated,
            icon: const Icon(
              Icons.keyboard_arrow_down_rounded,
              color: AppTheme.textMuted,
            ),
            style: theme.textTheme.labelLarge?.copyWith(
              color: AppTheme.primary,
              letterSpacing: 0.5,
            ),
            items: items,
            onChanged: onChanged,
          ),
        ),
      ),
    );
  }
}

class _YearLabel extends StatelessWidget {
  const _YearLabel({required this.year, required this.isPartial});

  final int year;
  final bool isPartial;

  @override
  Widget build(BuildContext context) {
    if (!isPartial) return Text(year.toString());
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(year.toString()),
        Text(
          'delimično',
          maxLines: 1,
          style: theme.textTheme.labelSmall?.copyWith(
            color: AppTheme.textMuted,
            fontSize: 9,
            height: 1.1,
          ),
        ),
      ],
    );
  }
}
