// ABOUTME: Dashboard section 2: monthly accident line charts and top police stations bar chart.
// ABOUTME: Includes total monthly trend, per-type monthly breakdown, and station ranking.
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:saobracajke/core/formatting/serbian_format.dart';
import 'package:saobracajke/core/theme/app_spacing.dart';
import 'package:saobracajke/core/theme/app_theme.dart';
import 'package:saobracajke/domain/accident_types.dart';

const List<String> _monthAbbreviations = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'Maj',
  'Jun',
  'Jul',
  'Avg',
  'Sep',
  'Okt',
  'Nov',
  'Dec',
];

class SectionTwoCharts extends StatelessWidget {
  const SectionTwoCharts({
    super.key,
    required this.monthlyAccidents,
    required this.typeMonthlyAccidents,
    required this.stationAccidents,
    this.availableMonths,
  });

  final Map<int, int> monthlyAccidents;
  final Map<String, Map<int, int>> typeMonthlyAccidents;
  final Map<String, int> stationAccidents;
  final Set<int>? availableMonths;

  bool _isMonthAvailable(int month) => availableMonths?.contains(month) ?? true;

  Widget _buildAvailabilityNote(BuildContext context) {
    final unavailableMonths = [
      for (var month = 1; month <= 12; month++)
        if (!_isMonthAvailable(month)) _monthAbbreviations[month - 1],
    ];
    if (unavailableMonths.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Text(
        '* Nema podataka: ${unavailableMonths.join(', ')}',
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: AppTheme.textMuted),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label:
          'Grafikoni: nezgode po mesecima i vrsti, vodeće policijske stanice',
      child: LayoutBuilder(
        builder: (context, constraints) => Column(
          children: [
            _buildMonthlyChart(context, constraints.maxWidth),
            const SizedBox(height: AppSpacing.xxl),
            _buildTypeMonthlyChart(context, constraints.maxWidth),
            const SizedBox(height: AppSpacing.xxl),
            if (stationAccidents.isNotEmpty)
              _buildStationChart(context, constraints.maxWidth),
          ],
        ),
      ),
    );
  }

  Widget _buildMonthlyChart(BuildContext context, double width) {
    final theme = Theme.of(context);
    final narrow = width < 400;
    final chartHeight = narrow ? 220.0 : 300.0;
    final chartWidth = _monthlyChartWidth(
      context,
      width,
      monthlyAccidents.values,
    );
    final spots = <FlSpot>[];
    for (int i = 1; i <= 12; i++) {
      if (_isMonthAvailable(i)) {
        spots.add(FlSpot(i.toDouble(), (monthlyAccidents[i] ?? 0).toDouble()));
      }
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
          Text('Nesreće po mesecima', style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.lg),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: chartWidth - AppSpacing.lg * 2 - 2,
              height: chartHeight,
              child: LineChart(
                LineChartData(
                  minX: 1,
                  maxX: 12,
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    getDrawingHorizontalLine: (_) => const FlLine(
                      color: AppTheme.outlineVariant,
                      strokeWidth: 1,
                    ),
                  ),
                  titlesData: _monthlyTitles(
                    context,
                    chartWidth,
                    monthlyAccidents.values,
                  ),
                  borderData: FlBorderData(
                    show: true,
                    border: Border.all(color: AppTheme.outlineVariant),
                  ),
                  lineTouchData: LineTouchData(
                    touchTooltipData: LineTouchTooltipData(
                      getTooltipItems: (spots) => spots
                          .map(
                            (spot) => LineTooltipItem(
                              formatCount(spot.y.toInt()),
                              TextStyle(
                                color: spot.bar.color ?? AppTheme.primary,
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ),
                  lineBarsData: [
                    LineChartBarData(
                      spots: spots,
                      isCurved: true,
                      color: theme.colorScheme.primary,
                      barWidth: 3,
                      dotData: FlDotData(
                        show: true,
                        getDotPainter: (spot, percent, barData, index) {
                          return FlDotCirclePainter(
                            radius: 4,
                            color: theme.colorScheme.primary,
                            strokeWidth: 2,
                            strokeColor: AppTheme.surface,
                          );
                        },
                      ),
                      belowBarData: BarAreaData(
                        show: true,
                        color: theme.colorScheme.primary.withValues(alpha: 0.1),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          _buildAvailabilityNote(context),
        ],
      ),
    );
  }

  Widget _buildTypeMonthlyChart(BuildContext context, double width) {
    final theme = Theme.of(context);
    final narrow = width < 400;
    final chartHeight = narrow ? 220.0 : 300.0;
    final chartWidth = _monthlyChartWidth(
      context,
      width,
      typeMonthlyAccidents.values.expand((months) => months.values),
    );
    final colors = [
      AppTheme.semanticFatalities,
      AppTheme.semanticInjuries,
      AppTheme.semanticMaterialDamage,
    ];

    int colorIndex = 0;
    final lines = <LineChartBarData>[];

    typeMonthlyAccidents.forEach((typeName, monthData) {
      final spots = <FlSpot>[];
      for (int i = 1; i <= 12; i++) {
        if (_isMonthAvailable(i)) {
          spots.add(FlSpot(i.toDouble(), (monthData[i] ?? 0).toDouble()));
        }
      }
      final color = colors[colorIndex % colors.length];
      lines.add(
        LineChartBarData(
          spots: spots,
          isCurved: true,
          color: color,
          barWidth: 3,
          dotData: FlDotData(
            show: true,
            getDotPainter: (spot, percent, barData, index) {
              return FlDotCirclePainter(
                radius: 3,
                color: color,
                strokeWidth: 1,
                strokeColor: AppTheme.surface,
              );
            },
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
            'Nesreće po tipu po mesecima',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.lg),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: chartWidth - AppSpacing.lg * 2 - 2,
              height: chartHeight,
              child: LineChart(
                LineChartData(
                  minX: 1,
                  maxX: 12,
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    getDrawingHorizontalLine: (_) => const FlLine(
                      color: AppTheme.outlineVariant,
                      strokeWidth: 1,
                    ),
                  ),
                  titlesData: _monthlyTitles(
                    context,
                    chartWidth,
                    typeMonthlyAccidents.values.expand(
                      (months) => months.values,
                    ),
                  ),
                  borderData: FlBorderData(
                    show: true,
                    border: Border.all(color: AppTheme.outlineVariant),
                  ),
                  lineTouchData: LineTouchData(
                    touchTooltipData: LineTouchTooltipData(
                      getTooltipItems: (spots) => spots
                          .map(
                            (spot) => LineTooltipItem(
                              formatCount(spot.y.toInt()),
                              TextStyle(
                                color: spot.bar.color ?? AppTheme.primary,
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ),
                  lineBarsData: lines,
                ),
              ),
            ),
          ),
          _buildAvailabilityNote(context),
          const SizedBox(height: AppSpacing.lg),
          Wrap(
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.sm,
            children: typeMonthlyAccidents.keys.toList().asMap().entries.map((
              entry,
            ) {
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: colors[entry.key % colors.length],
                      borderRadius: BorderRadius.circular(AppSpacing.radiusXs),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Flexible(
                    child: Text(
                      AccidentTypes.displayLabel(
                        AccidentTypes.normalize(entry.value),
                      ),
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                ],
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildStationChart(BuildContext context, double width) {
    final theme = Theme.of(context);
    final narrow = width < 400;
    final bottomReserved = 160.0;
    final chartHeight = (narrow ? 240.0 : 300.0) + bottomReserved;
    final barWidth = narrow ? 12.0 : 20.0;
    final sortedStations = stationAccidents.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final topStations = sortedStations.take(10).toList();
    final leftReserved = _countAxisWidth(context, stationAccidents.values);
    final labelHeight = _axisLabelSize(context, 'Ag').height;
    final minWidth =
        topStations.length * (labelHeight + AppSpacing.md) + leftReserved;
    final chartWidth = (width - AppSpacing.lg * 2 - 2).clamp(
      minWidth,
      double.infinity,
    );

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
            'Top 10 policijskih stanica po broju nesreća',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.lg),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: chartWidth,
              height: chartHeight,
              child: BarChart(
                BarChartData(
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    getDrawingHorizontalLine: (_) => const FlLine(
                      color: AppTheme.outlineVariant,
                      strokeWidth: 1,
                    ),
                  ),
                  titlesData: FlTitlesData(
                    rightTitles: AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    topTitles: AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: bottomReserved,
                        getTitlesWidget: (value, meta) {
                          final index = value.toInt();
                          if (index >= 0 && index < topStations.length) {
                            return Padding(
                              padding: const EdgeInsets.only(top: 8.0),
                              child: Tooltip(
                                message: topStations[index].key,
                                child: RotatedBox(
                                  quarterTurns: -1,
                                  child: SizedBox(
                                    width: bottomReserved - 8,
                                    child: Text(
                                      topStations[index].key,
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(color: AppTheme.textMuted),
                                      overflow: TextOverflow.ellipsis,
                                      maxLines: 1,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }
                          return const SizedBox.shrink();
                        },
                      ),
                    ),
                    leftTitles: AxisTitles(
                      sideTitles: _countTitles(context, leftReserved),
                    ),
                  ),
                  borderData: FlBorderData(
                    show: true,
                    border: Border.all(color: AppTheme.outlineVariant),
                  ),
                  barTouchData: BarTouchData(
                    touchTooltipData: BarTouchTooltipData(
                      getTooltipItem: (group, groupIndex, rod, rodIndex) =>
                          BarTooltipItem(
                            formatCount(rod.toY.toInt()),
                            const TextStyle(color: AppTheme.primary),
                          ),
                    ),
                  ),
                  barGroups: topStations.asMap().entries.map((entry) {
                    return BarChartGroupData(
                      x: entry.key,
                      barRods: [
                        BarChartRodData(
                          toY: entry.value.value.toDouble(),
                          color: AppTheme.primary,
                          width: barWidth,
                          borderRadius: const BorderRadius.only(
                            topLeft: Radius.circular(AppSpacing.radiusSm),
                            topRight: Radius.circular(AppSpacing.radiusSm),
                          ),
                        ),
                      ],
                    );
                  }).toList(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Size _axisLabelSize(BuildContext context, String text) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: Theme.of(context).textTheme.labelSmall),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final size = painter.size;
    painter.dispose();
    return size;
  }

  double _countAxisWidth(BuildContext context, Iterable<int> counts) {
    final maximum = counts.fold(0, (max, count) => count > max ? count : max);
    final label = formatCount(
      (maximum * 1.25).ceil(),
    ).replaceAll(RegExp('[0-9]'), '9');
    return _axisLabelSize(context, label).width + AppSpacing.sm;
  }

  SideTitles _countTitles(BuildContext context, double reservedSize) {
    final style = Theme.of(
      context,
    ).textTheme.labelSmall?.copyWith(color: AppTheme.textMuted);
    final labelHeight = _axisLabelSize(context, 'Ag').height;
    return SideTitles(
      showTitles: true,
      minIncluded: false,
      maxIncluded: false,
      reservedSize: reservedSize,
      getTitlesWidget: (value, meta) {
        final range = meta.max - meta.min;
        final tickSpacing = range > 0
            ? meta.appliedInterval * meta.parentAxisSize / range
            : meta.parentAxisSize;
        final interval =
            ((labelHeight + AppSpacing.sm) /
                    tickSpacing.clamp(1, double.infinity))
                .ceil()
                .clamp(1, 1000);
        if ((value / meta.appliedInterval).round() % interval != 0) {
          return const SizedBox.shrink();
        }
        return Text(formatCount(value.toInt()), style: style);
      },
    );
  }

  double _monthlyChartWidth(
    BuildContext context,
    double width,
    Iterable<int> counts,
  ) {
    final endpointWidth =
        _axisLabelSize(context, 'Jan').width +
        _axisLabelSize(context, _isMonthAvailable(12) ? 'Dec' : 'Dec*').width;
    final minimum =
        endpointWidth +
        AppSpacing.sm +
        _countAxisWidth(context, counts) +
        AppSpacing.lg * 2 +
        2;
    return width.clamp(minimum, double.infinity);
  }

  FlTitlesData _monthlyTitles(
    BuildContext context,
    double width,
    Iterable<int> counts,
  ) {
    final style = Theme.of(
      context,
    ).textTheme.labelSmall?.copyWith(color: AppTheme.textMuted);
    final leftReserved = _countAxisWidth(context, counts);
    final labelWidth = _monthAbbreviations
        .asMap()
        .entries
        .map(
          (entry) => _axisLabelSize(
            context,
            '${entry.value}${_isMonthAvailable(entry.key + 1) ? '' : '*'}',
          ).width,
        )
        .reduce((a, b) => a > b ? a : b);
    final plotWidth = width - AppSpacing.lg * 2 - 2 - leftReserved;
    final interval =
        ((labelWidth * 1.5 + AppSpacing.sm) *
                11 /
                plotWidth.clamp(1, double.infinity))
            .ceil()
            .clamp(1, 12);
    return FlTitlesData(
      rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
      topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
      bottomTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          interval: 1,
          reservedSize: _axisLabelSize(context, 'Ag').height + AppSpacing.lg,
          getTitlesWidget: (value, meta) {
            final month = value.round();
            if (value != month.toDouble() ||
                month < 1 ||
                month > 12 ||
                (month != 12 &&
                    ((month - 1) % interval != 0 || month > 12 - interval))) {
              return const SizedBox.shrink();
            }
            return SideTitleWidget(
              meta: meta,
              fitInside: SideTitleFitInsideData.fromTitleMeta(
                meta,
                distanceFromEdge: 0,
              ),
              child: Text(
                '${_monthAbbreviations[month - 1]}${_isMonthAvailable(month) ? '' : '*'}',
                style: style,
              ),
            );
          },
        ),
      ),
      leftTitles: AxisTitles(sideTitles: _countTitles(context, leftReserved)),
    );
  }
}
