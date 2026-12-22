// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// Plug-and-play Home widgets ready to drop into this canvas:
// import 'widgets/wide_home_widgets.dart';
//
// Available self-contained widgets:
// - WideHomeHeaderBar(onOpenTransactions: () => onNavigateIndex?.call(2))
// - WideDailySpendingHeroCard()
// - WideCategorySpendingHeroCard()
// - WideLiquidDistributionCard()
// - WideWalletsCarouselSection(onOpenFinance: () => onNavigateIndex?.call(1))
// - WideCollectRepayCarouselSection(onOpenPeople: () => onNavigateIndex?.call(3))
// - WidePendingAlertsCard()
// - WideTodayActivityCard(onViewAll: () => onNavigateIndex?.call(1))

/// Blank Wide (`>= 840dp`) Home canvas ready for custom composition using the
/// plug-and-play widgets in `home/widgets/wide_home_widgets.dart`.
class WideDashboardView extends ConsumerWidget {
  final ValueChanged<int>? onNavigateIndex;

  const WideDashboardView({super.key, this.onNavigateIndex});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return const SingleChildScrollView(
      padding: EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Drop plug-and-play Home widgets here!
        ],
      ),
    );
  }
}
