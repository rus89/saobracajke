// ABOUTME: Dashboard section header — emerald dot + caps label + outline line.
// ABOUTME: Used above each dashboard section instead of "Sekcija N:" text.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:saobracajke/core/theme/app_spacing.dart';
import 'package:saobracajke/core/theme/app_theme.dart';

class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.xl,
        AppSpacing.lg,
        AppSpacing.md,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          const markerWidth = 3.0;
          final maxLabelWidth = math.max(
            0.0,
            constraints.maxWidth - markerWidth - AppSpacing.sm - AppSpacing.md,
          );
          return Row(
            children: [
              Container(
                constraints: const BoxConstraints.tightFor(
                  width: markerWidth,
                  height: 14,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.primary,
                  borderRadius: BorderRadius.circular(markerWidth / 2),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxLabelWidth),
                child: Text(
                  label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppTheme.textSecondary,
                    letterSpacing: 1.8,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(child: Container(height: 1, color: AppTheme.outline)),
            ],
          );
        },
      ),
    );
  }
}
