// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/hyper_glass.dart';
import '../../controllers/notification_inbox_controller.dart';
import '../notification_inbox_view.dart';

/// Compact HyperOS 4 Soft Light Glass banner displayed on Home & Finance
/// whenever captured payment notifications are waiting in the Pending Inbox.
class PendingNotificationsBanner extends ConsumerWidget {
  const PendingNotificationsBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pending =
        ref.watch(notificationInboxControllerProvider).asData?.value ??
        const [];
    if (pending.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final count = pending.length;
    final latest = pending.first;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: HyperGlassCard(
        borderRadius: 20,
        tintColor: theme.colorScheme.primary,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const NotificationInboxView()),
          );
        },
        child: Row(
          children: [
            Badge(
              label: Text(count > 99 ? '99+' : '$count'),
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: theme.colorScheme.primary.withValues(alpha: 0.16),
                ),
                child: Icon(
                  Icons.notifications_active_rounded,
                  size: 19,
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$count captured ${count == 1 ? "payment" : "payments"} to review',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    'Latest: ${latest.title} (${latest.currency}${latest.amount.toStringAsFixed(2)})',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: theme.colorScheme.primary,
            ),
          ],
        ),
      ),
    );
  }
}
