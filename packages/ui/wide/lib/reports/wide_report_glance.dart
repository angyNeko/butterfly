// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';

import '../shared/wide_helpers.dart';

/// Traffic-light plain-English verdict banner for Wide report workspaces.
class WideReportVerdictBanner extends StatelessWidget {
  final ReportGlanceVerdict verdict;

  const WideReportVerdictBanner({super.key, required this.verdict});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final visual = HyperVisualTheme.of(context);
    final color = switch (verdict.status) {
      ReportHealthStatus.onTrack => const Color(0xFF10B981),
      ReportHealthStatus.watchOut => const Color(0xFFF59E0B),
      ReportHealthStatus.overBudget => const Color(0xFFEF4444),
    };
    final icon = switch (verdict.status) {
      ReportHealthStatus.onTrack => Icons.check_circle_rounded,
      ReportHealthStatus.watchOut => Icons.warning_amber_rounded,
      ReportHealthStatus.overBudget => Icons.error_rounded,
    };

    return HyperGlassCard(
      tintColor: visual.isOled ? null : color,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          CircleAvatar(
            radius: 17,
            backgroundColor: color.withValues(alpha: 0.16),
            foregroundColor: color,
            child: Icon(icon, size: 19),
          ),
          const SizedBox(width: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(99),
            ),
            child: Text(
              verdict.badge,
              style: theme.textTheme.labelSmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              '${verdict.headline} ${verdict.detail}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact period-over-period delta badge for Wide category rows.
class WideCategoryDeltaChip extends StatelessWidget {
  final ReportCategorySlice slice;
  final CurrencySpec spec;

  const WideCategoryDeltaChip({
    super.key,
    required this.slice,
    required this.spec,
  });

  @override
  Widget build(BuildContext context) {
    if (slice.previousAmountMinor <= 0 || slice.deltaMinor == 0) {
      return const SizedBox.shrink();
    }
    final isUp = slice.deltaMinor > 0;
    final color = isUp ? const Color(0xFFEF4444) : const Color(0xFF10B981);
    final arrow = isUp ? '↑' : '↓';
    final pct = slice.deltaPercent;
    final text = (pct != null && pct.abs() <= 999)
        ? '$arrow ${pct.abs().round()}%'
        : '$arrow ${wideFormatMinor(slice.deltaMinor.abs(), spec)}';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w800,
              fontSize: 10,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
      ),
    );
  }
}
