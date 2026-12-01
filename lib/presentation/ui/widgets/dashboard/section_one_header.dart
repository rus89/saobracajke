// ABOUTME: Dashboard section 1 body: hero KPI card plus mini stats for injuries/fatalities/material damage.
// ABOUTME: Arranges metrics to fit the available width and text size.
import 'package:flutter/material.dart';
import 'package:saobracajke/core/formatting/serbian_format.dart';
import 'package:saobracajke/core/theme/app_spacing.dart';
import 'package:saobracajke/core/theme/app_theme.dart';
import 'package:saobracajke/presentation/ui/widgets/delta_badge.dart';

const _injuriesLabel = 'Nezgode sa povređenima';
const _fatalitiesLabel = 'Nezgode sa poginulima';

class SectionOneHeader extends StatelessWidget {
  const SectionOneHeader({
    super.key,
    required this.totalAccidents,
    required this.delta,
    required this.fatalities,
    required this.fatalitiesDelta,
    required this.injuries,
    required this.injuriesDelta,
    required this.materialDamageAccidents,
    required this.materialDamageAccidentsDelta,
    required this.showComparison,
    this.comparisonNote,
  });

  final int totalAccidents;
  final int delta;
  final int fatalities;
  final int fatalitiesDelta;
  final int injuries;
  final int injuriesDelta;
  final int materialDamageAccidents;
  final int materialDamageAccidentsDelta;
  final bool showComparison;

  /// Period the deltas compare against, e.g. "jan-okt 2025" for a partial
  /// year. Null means the previous full calendar year.
  final String? comparisonNote;

  @override
  Widget build(BuildContext context) {
    final comparisonLabel = comparisonNote ?? 'prošlu godinu';
    final heroTrailing = comparisonNote == null
        ? 'u odnosu na prošlu godinu'
        : 'u odnosu na $comparisonNote';
    return Semantics(
      label:
          'Ukupno nezgoda: ${formatCount(totalAccidents)}. $_injuriesLabel: ${formatCount(injuries)}. '
          '$_fatalitiesLabel: ${formatCount(fatalities)}. Materijalna šteta: ${formatCount(materialDamageAccidents)}.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _HeroCard(
            total: totalAccidents,
            delta: showComparison ? delta : null,
            comparisonLabel: comparisonLabel,
            comparisonTrailing: heroTrailing,
          ),
          const SizedBox(height: AppSpacing.sm),
          _MiniGrid(
            injuries: injuries,
            injuriesDelta: showComparison ? injuriesDelta : null,
            fatalities: fatalities,
            fatalitiesDelta: showComparison ? fatalitiesDelta : null,
            materialDamage: materialDamageAccidents,
            materialDamageDelta: showComparison
                ? materialDamageAccidentsDelta
                : null,
            comparisonLabel: comparisonLabel,
          ),
        ],
      ),
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.total,
    required this.delta,
    required this.comparisonLabel,
    required this.comparisonTrailing,
  });

  final int total;
  final int? delta;
  final String comparisonLabel;
  final String comparisonTrailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppTheme.surface,
        border: Border.all(color: AppTheme.outline),
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 3,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [AppTheme.primary, AppTheme.primaryDark],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.lg,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('UKUPNO NESREĆA', style: theme.textTheme.labelSmall),
                const SizedBox(height: AppSpacing.xs),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    formatCount(total),
                    style: theme.textTheme.displayLarge,
                  ),
                ),
                if (delta case final change?) ...[
                  const SizedBox(height: AppSpacing.sm),
                  DeltaBadge(
                    delta: change,
                    trailing: comparisonTrailing,
                    comparisonLabel: comparisonLabel,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniGrid extends StatelessWidget {
  const _MiniGrid({
    required this.injuries,
    required this.injuriesDelta,
    required this.fatalities,
    required this.fatalitiesDelta,
    required this.materialDamage,
    required this.materialDamageDelta,
    required this.comparisonLabel,
  });

  final int injuries;
  final int? injuriesDelta;
  final int fatalities;
  final int? fatalitiesDelta;
  final int materialDamage;
  final int? materialDamageDelta;
  final String comparisonLabel;

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return LayoutBuilder(
      builder: (context, constraints) {
        final minColumnWidth = 2 * AppSpacing.lg + 136 * textScale;
        final showColumns =
            constraints.maxWidth >= 3 * minColumnWidth + 2 * AppSpacing.md;
        final compact =
            !showColumns && constraints.maxWidth >= 90 + 170 * textScale;
        final cards = [
          _MiniStat(
            label: _injuriesLabel,
            count: injuries,
            delta: injuriesDelta,
            color: AppTheme.semanticInjuries,
            icon: Icons.personal_injury,
            comparisonLabel: comparisonLabel,
            compact: compact,
          ),
          _MiniStat(
            label: _fatalitiesLabel,
            count: fatalities,
            delta: fatalitiesDelta,
            color: AppTheme.semanticFatalities,
            icon: Icons.heart_broken,
            comparisonLabel: comparisonLabel,
            compact: compact,
          ),
          _MiniStat(
            label: 'MAT. ŠTETA',
            count: materialDamage,
            delta: materialDamageDelta,
            color: AppTheme.semanticMaterialDamage,
            icon: Icons.build,
            comparisonLabel: comparisonLabel,
            compact: compact,
          ),
        ];
        if (!showColumns) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < cards.length; i++) ...[
                if (i > 0) const SizedBox(height: AppSpacing.sm),
                cards[i],
              ],
            ],
          );
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < cards.length; i++) ...[
                if (i > 0) const SizedBox(width: AppSpacing.md),
                Expanded(child: cards[i]),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.label,
    required this.count,
    required this.delta,
    required this.color,
    required this.icon,
    required this.comparisonLabel,
    required this.compact,
  });

  final String label;
  final int count;
  final int? delta;
  final Color color;
  final IconData icon;
  final String comparisonLabel;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final change = delta;
    final badge = change == null
        ? null
        : DeltaBadge(delta: change, comparisonLabel: comparisonLabel);
    final categoryIcon = Container(
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
      ),
      child: Icon(icon, size: 16, color: color),
    );
    final labelText = Text(label, style: theme.textTheme.labelSmall);
    final countText = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(
        formatCount(count),
        style: theme.textTheme.headlineMedium?.copyWith(
          fontSize: compact ? 22 : 26,
          fontWeight: FontWeight.w700,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        border: Border.all(color: AppTheme.outline),
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      ),
      child: compact
          ? Row(
              children: [
                categoryIcon,
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [labelText, countText],
                  ),
                ),
                if (badge != null) ...[
                  const SizedBox(width: AppSpacing.sm),
                  badge,
                ],
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    categoryIcon,
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(child: labelText),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                countText,
                if (badge != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  badge,
                ],
              ],
            ),
    );
  }
}
