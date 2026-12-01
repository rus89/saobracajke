// ABOUTME: Dashboard home screen showing key accident metrics, trend charts, and temporal distribution.
// ABOUTME: Reads DashboardState via Riverpod and renders three chart sections with year/department filters.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:saobracajke/core/formatting/serbian_format.dart';
import 'package:saobracajke/core/theme/app_spacing.dart';
import 'package:saobracajke/core/theme/app_theme.dart';
import 'package:saobracajke/presentation/logic/dashboard_provider.dart';
import 'package:saobracajke/presentation/ui/widgets/dashboard/section_one_header.dart';
import 'package:saobracajke/presentation/ui/widgets/dashboard/section_three_charts.dart';
import 'package:saobracajke/presentation/ui/widgets/dashboard/section_two_charts.dart';
import 'package:saobracajke/presentation/ui/widgets/screen_guidance.dart';
import 'package:saobracajke/presentation/ui/widgets/section_header.dart';
import 'package:saobracajke/presentation/ui/widgets/year_department_filter.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  static const _maxContentWidth = 1000.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncState = ref.watch(dashboardProvider);
    final theme = Theme.of(context);
    final textScaler = MediaQuery.textScalerOf(context);
    final titleSize = theme.appBarTheme.titleTextStyle?.fontSize ?? 22;
    final subtitleSize = theme.textTheme.bodySmall?.fontSize ?? 12;
    final extraToolbarHeight = math.max(
      0.0,
      textScaler.scale(titleSize) +
          textScaler.scale(subtitleSize) -
          titleSize -
          subtitleSize,
    );

    final notifier = ref.read(dashboardProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: kToolbarHeight + extraToolbarHeight,
        actions: const [GuidanceButton(topic: GuidanceTopic.overview)],
        title: asyncState.maybeWhen(
          data: (state) {
            final theme = Theme.of(context);
            final year = state.selectedYear;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Pregled', style: theme.appBarTheme.titleTextStyle),
                if (year != null)
                  Text(
                    _dashboardSubtitle(state, year),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppTheme.textSecondary,
                    ),
                  ),
              ],
            );
          },
          orElse: () => const Text('Pregled'),
        ),
      ),
      body: SafeArea(
        child: asyncState.when(
          loading: () => Semantics(
            label: 'Učitavanje pregleda podataka',
            child: Center(
              child: CircularProgressIndicator(
                color: theme.colorScheme.primary,
              ),
            ),
          ),
          error: (error, _) => Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                MaterialBanner(
                  content: const Text('Podatke nije moguće učitati.'),
                  backgroundColor: theme.colorScheme.errorContainer,
                  leading: Icon(
                    Icons.error_outline,
                    color: theme.colorScheme.onErrorContainer,
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => notifier.retry(),
                      child: Text(
                        'Pokušaj ponovo',
                        style: TextStyle(
                          color: theme.colorScheme.onErrorContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          data: (state) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (asyncState.isLoading) const LinearProgressIndicator(),
              Expanded(
                child: SingleChildScrollView(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: _maxContentWidth,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const ScreenGuidance(topic: GuidanceTopic.overview),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(
                              AppSpacing.lg,
                              AppSpacing.md,
                              AppSpacing.lg,
                              AppSpacing.sm,
                            ),
                            child: YearDepartmentFilter(
                              selectedYear: state.selectedYear,
                              availableYears: state.availableYears,
                              partialYear: state.partialYear,
                              selectedDept: state.selectedDept,
                              departments: state.departments,
                              onYearChanged: (year) {
                                if (year != null) {
                                  ref
                                      .read(dashboardProvider.notifier)
                                      .setYear(year);
                                }
                              },
                              onDepartmentChanged: (dept) {
                                ref
                                    .read(dashboardProvider.notifier)
                                    .setDepartment(dept);
                              },
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.lg,
                            ),
                            child: Text(
                              state.datasetInfo == null
                                  ? 'Izvor: MUP · data.gov.rs · Obuhvat podataka nije dostupan.'
                                  : 'Izvor: MUP · data.gov.rs\nObuhvat podataka: ${formatDate(state.datasetInfo!.firstDate)} – ${formatDate(state.datasetInfo!.latestDate)}',
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                          const SectionHeader(label: 'KLJUČNI POKAZATELJI'),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(
                              AppSpacing.lg,
                              AppSpacing.sm,
                              AppSpacing.lg,
                              AppSpacing.lg,
                            ),
                            child: SectionOneHeader(
                              totalAccidents: state.totalAccidents,
                              delta: state.deltaAccidents,
                              fatalities: state.fatalitiesCount,
                              fatalitiesDelta: state.fatalitiesDelta,
                              injuries: state.injuriesCount,
                              injuriesDelta: state.injuriesDelta,
                              materialDamageAccidents:
                                  state.materialDamageCount,
                              materialDamageAccidentsDelta:
                                  state.materialDamageDelta,
                              showComparison: state.hasComparablePreviousYear,
                              comparisonNote: _comparisonNote(state),
                            ),
                          ),
                          const SectionHeader(label: 'TRENDOVI'),
                          Padding(
                            padding: const EdgeInsets.all(AppSpacing.lg),
                            child: SectionTwoCharts(
                              monthlyAccidents: state.monthlyAccidents,
                              typeMonthlyAccidents: state.typeMonthlyAccidents,
                              stationAccidents: state.stationAccidents,
                              availableMonths: state.availableChartMonths,
                            ),
                          ),
                          const SectionHeader(label: 'VREMENSKA DISTRIBUCIJA'),
                          Padding(
                            padding: const EdgeInsets.all(AppSpacing.lg),
                            child: SectionThreeTemporal(
                              seasonCounts: state.seasonCounts,
                              weekendCounts: state.weekendCounts,
                              timeOfDayCounts: state.timeOfDayCounts,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xl),
                          const SizedBox(height: AppSpacing.xl),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

const List<String> _monthAbbreviations = [
  'jan',
  'feb',
  'mar',
  'apr',
  'maj',
  'jun',
  'jul',
  'avg',
  'sep',
  'okt',
  'nov',
  'dec',
];

/// App-bar subtitle, naming the coverage cut-off when the year is partial.
String _dashboardSubtitle(DashboardState state, int year) {
  final latestDate = state.datasetInfo?.latestDate;
  if (state.isSelectedYearPartial && latestDate != null) {
    return 'Saobraćajne nezgode · $year (do ${latestDate.day}.${latestDate.month}.)';
  }
  return 'Saobraćajne nezgode · $year';
}

/// Period the deltas compare against when the selected year is partial.
String? _comparisonNote(DashboardState state) {
  final throughMonth = state.partialThroughMonth;
  final year = state.selectedYear;
  if (throughMonth == null || year == null) return null;
  return 'jan–${_monthAbbreviations[throughMonth - 1]} ${year - 1}';
}
