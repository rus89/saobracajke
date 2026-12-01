// ABOUTME: Dashboard section 3: temporal distribution pie charts.
// ABOUTME: Shows accidents by season, weekday vs weekend, and time of day.
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:saobracajke/core/formatting/serbian_format.dart';
import 'package:saobracajke/core/theme/app_spacing.dart';
import 'package:saobracajke/core/theme/app_theme.dart';

class SectionThreeTemporal extends StatelessWidget {
  const SectionThreeTemporal({
    super.key,
    required this.seasonCounts,
    required this.weekendCounts,
    required this.timeOfDayCounts,
  });

  final Map<String, int> seasonCounts;
  final Map<String, int> weekendCounts;
  final Map<String, int> timeOfDayCounts;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label:
          'Vremenska raspodela: godišnja doba, radni dani i vikend, doba dana',
      child: LayoutBuilder(
        builder: (context, constraints) => Column(
          children: [
            _buildSeasonChart(context, constraints.maxWidth),
            const SizedBox(height: AppSpacing.xxl),
            _buildWeekendChart(context, constraints.maxWidth),
            const SizedBox(height: AppSpacing.xxl),
            _buildTimeOfDayChart(context, constraints.maxWidth),
          ],
        ),
      ),
    );
  }

  static const _narrowBreakpoint = 500.0;

  Widget _buildSeasonChart(BuildContext context, double width) {
    final theme = Theme.of(context);
    final narrow = width < _narrowBreakpoint;
    final colors = [
      AppTheme.primary.withValues(alpha: 0.8),
      AppTheme.semanticInjuries.withValues(alpha: 0.9),
      AppTheme.semanticFatalities.withValues(alpha: 0.9),
      AppTheme.semanticMaterialDamage.withValues(alpha: 0.9),
    ];

    final total = seasonCounts.values.fold(0, (sum, val) => sum + val);
    if (total == 0) return const SizedBox.shrink();

    final sections = <PieChartSectionData>[];
    int colorIndex = 0;

    seasonCounts.forEach((season, count) {
      final percentage = formatDecimal(count / total * 100);
      sections.add(
        PieChartSectionData(
          color: colors[colorIndex % colors.length],
          value: count.toDouble(),
          title: '$percentage%',
          radius: ((width - AppSpacing.lg * 2 - 2) / 2).clamp(0, 100),
          titleStyle:
              theme.textTheme.titleSmall?.copyWith(
                color: AppTheme.scaffoldBg,
                fontWeight: FontWeight.bold,
              ) ??
              const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
        ),
      );
      colorIndex++;
    });

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: AppTheme.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Nesreće po godišnjim dobima',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.xxl),
          narrow
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: 200,
                      width: double.infinity,
                      child: PieChart(
                        PieChartData(
                          sections: sections,
                          sectionsSpace: 2,
                          centerSpaceRadius: 0,
                          borderData: FlBorderData(show: false),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    ...seasonCounts.entries.toList().asMap().entries.map((
                      entry,
                    ) {
                      final index = entry.key;
                      final season = entry.value.key;
                      final count = entry.value.value;
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            Container(
                              width: 16,
                              height: 16,
                              decoration: BoxDecoration(
                                color: colors[index % colors.length],
                                borderRadius: BorderRadius.circular(
                                  AppSpacing.radiusXs,
                                ),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    season,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    '${formatCount(count)} nesreća',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: AppTheme.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                )
              : ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 250),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: SizedBox(
                          height: 220,
                          child: PieChart(
                            PieChartData(
                              sections: sections,
                              sectionsSpace: 2,
                              centerSpaceRadius: 0,
                              borderData: FlBorderData(show: false),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: seasonCounts.entries
                              .toList()
                              .asMap()
                              .entries
                              .map((entry) {
                                final index = entry.key;
                                final season = entry.value.key;
                                final count = entry.value.value;
                                return Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 4,
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 16,
                                        height: 16,
                                        decoration: BoxDecoration(
                                          color: colors[index % colors.length],
                                          borderRadius: BorderRadius.circular(
                                            AppSpacing.radiusXs,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: AppSpacing.sm),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              season,
                                              style: theme.textTheme.bodyMedium
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                            ),
                                            Text(
                                              '${formatCount(count)} nesreća',
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                    color:
                                                        AppTheme.textSecondary,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              })
                              .toList(),
                        ),
                      ),
                    ],
                  ),
                ),
        ],
      ),
    );
  }

  Widget _buildWeekendChart(BuildContext context, double width) {
    final theme = Theme.of(context);
    final narrow = width < _narrowBreakpoint;
    final colors = [AppTheme.semanticMaterialDamage, AppTheme.primary];

    final total = weekendCounts.values.fold(0, (sum, val) => sum + val);
    if (total == 0) return const SizedBox.shrink();

    final sections = <PieChartSectionData>[];
    int colorIndex = 0;

    // Ensure consistent order: Weekday first, Weekend second
    final orderedKeys = ['Radni dan', 'Vikend'];
    for (final key in orderedKeys) {
      final count = weekendCounts[key] ?? 0;
      if (count > 0) {
        final percentage = formatDecimal(count / total * 100);
        sections.add(
          PieChartSectionData(
            color: colors[colorIndex],
            value: count.toDouble(),
            title: '$percentage%',
            radius: ((width - AppSpacing.lg * 2 - 2) / 2).clamp(0, 100),
            titleStyle:
                theme.textTheme.titleSmall?.copyWith(
                  color: theme.colorScheme.surface,
                  fontWeight: FontWeight.bold,
                ) ??
                const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
          ),
        );
      }
      colorIndex++;
    }

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: AppTheme.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Nesreće: Radni dani i vikend',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.xxl),
          narrow
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: 200,
                      width: double.infinity,
                      child: PieChart(
                        PieChartData(
                          sections: sections,
                          sectionsSpace: 2,
                          centerSpaceRadius: 0,
                          borderData: FlBorderData(show: false),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    ...orderedKeys.asMap().entries.map((entry) {
                      final index = entry.key;
                      final key = entry.value;
                      final count = weekendCounts[key] ?? 0;
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            Container(
                              width: 16,
                              height: 16,
                              decoration: BoxDecoration(
                                color: colors[index],
                                borderRadius: BorderRadius.circular(
                                  AppSpacing.radiusXs,
                                ),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    key,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    '${formatCount(count)} nesreća',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: AppTheme.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                )
              : ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 250),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: SizedBox(
                          height: 220,
                          child: PieChart(
                            PieChartData(
                              sections: sections,
                              sectionsSpace: 2,
                              centerSpaceRadius: 0,
                              borderData: FlBorderData(show: false),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: orderedKeys.asMap().entries.map((entry) {
                            final index = entry.key;
                            final key = entry.value;
                            final count = weekendCounts[key] ?? 0;
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Row(
                                children: [
                                  Container(
                                    width: 16,
                                    height: 16,
                                    decoration: BoxDecoration(
                                      color: colors[index],
                                      borderRadius: BorderRadius.circular(
                                        AppSpacing.radiusXs,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: AppSpacing.sm),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          key,
                                          style: theme.textTheme.bodyMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w600,
                                              ),
                                        ),
                                        Text(
                                          '${formatCount(count)} nesreća',
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: theme
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ],
                  ),
                ),
        ],
      ),
    );
  }

  Widget _buildTimeOfDayChart(BuildContext context, double width) {
    final theme = Theme.of(context);
    final narrow = width < _narrowBreakpoint;
    final colors = [
      AppTheme.primary,
      AppTheme.semanticInjuries,
      AppTheme.semanticFatalities,
      AppTheme.semanticMaterialDamage,
    ];

    final total = timeOfDayCounts.values.fold(0, (sum, val) => sum + val);
    if (total == 0) return const SizedBox.shrink();

    final sections = <PieChartSectionData>[];
    int colorIndex = 0;

    timeOfDayCounts.forEach((timeOfDay, count) {
      final percentage = formatDecimal(count / total * 100);
      sections.add(
        PieChartSectionData(
          color: colors[colorIndex % colors.length],
          value: count.toDouble(),
          title: '$percentage%',
          radius: ((width - AppSpacing.lg * 2 - 2) / 2).clamp(0, 100),
          titleStyle:
              theme.textTheme.titleSmall?.copyWith(
                color: AppTheme.scaffoldBg,
                fontWeight: FontWeight.bold,
              ) ??
              const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
        ),
      );
      colorIndex++;
    });

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: AppTheme.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Nesreće po delu dana', style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.xxl),
          narrow
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: 200,
                      width: double.infinity,
                      child: PieChart(
                        PieChartData(
                          sections: sections,
                          sectionsSpace: 2,
                          centerSpaceRadius: 0,
                          borderData: FlBorderData(show: false),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    ...timeOfDayCounts.entries.toList().asMap().entries.map((
                      entry,
                    ) {
                      final index = entry.key;
                      final timeOfDay = entry.value.key;
                      final count = entry.value.value;
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            Container(
                              width: 16,
                              height: 16,
                              decoration: BoxDecoration(
                                color: colors[index % colors.length],
                                borderRadius: BorderRadius.circular(
                                  AppSpacing.radiusXs,
                                ),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    timeOfDay,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    '${formatCount(count)} nesreća',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: AppTheme.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                )
              : ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 250),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: SizedBox(
                          height: 220,
                          child: PieChart(
                            PieChartData(
                              sections: sections,
                              sectionsSpace: 2,
                              centerSpaceRadius: 0,
                              borderData: FlBorderData(show: false),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: timeOfDayCounts.entries
                              .toList()
                              .asMap()
                              .entries
                              .map((entry) {
                                final index = entry.key;
                                final timeOfDay = entry.value.key;
                                final count = entry.value.value;
                                return Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 4,
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 16,
                                        height: 16,
                                        decoration: BoxDecoration(
                                          color: colors[index % colors.length],
                                          borderRadius: BorderRadius.circular(
                                            AppSpacing.radiusXs,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: AppSpacing.sm),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              timeOfDay,
                                              style: theme.textTheme.bodyMedium
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                            ),
                                            Text(
                                              '${formatCount(count)} nesreća',
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                    color:
                                                        AppTheme.textSecondary,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              })
                              .toList(),
                        ),
                      ),
                    ],
                  ),
                ),
        ],
      ),
    );
  }
}
