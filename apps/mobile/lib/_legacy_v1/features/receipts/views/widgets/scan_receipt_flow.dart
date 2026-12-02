// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../../../../core/utils/money_format.dart';
import '../../../finance/models/transaction_model.dart';
import '../../../notifications/controllers/notification_inbox_controller.dart';
import '../../../notifications/models/captured_notification.dart';
import '../../../settings/controllers/settings_controller.dart';
import '../../../settings/views/settings_view.dart';
import '../../controllers/receipt_detail_controller.dart';
import '../../controllers/receipts_controller.dart';
import '../../models/receipt_model.dart';
import '../../models/receipt_summary.dart';
import '../../services/ai_receipt_parser.dart';
import '../receipt_detail_view.dart';

bool _isScanningReceipt = false;

/// Shared camera/gallery receipt scan flow used by both Home and Receipts views.
Future<void> scanReceiptAndOpenDetail(
  BuildContext context,
  WidgetRef ref,
  ImageSource source, {
  FinanceTransaction? linkTransaction,
}) async {
  final apiKey = await _ensureGeminiApiKey(context, ref);
  if (apiKey == null || !context.mounted) return;

  final pickedFile = await ImagePicker().pickImage(source: source);
  if (pickedFile == null || !context.mounted) return;

  await _runScanForImagePath(
    context,
    ref,
    imagePath: pickedFile.path,
    apiKey: apiKey,
    linkTransaction: linkTransaction,
  );
}

/// Scans an image file already on disk (for example, an image shared from
/// Xiaomi Camera's Documents mode or the Android Gallery via Share).
Future<void> scanReceiptFileAndOpenDetail(
  BuildContext context,
  WidgetRef ref,
  String imagePath, {
  bool deleteSourceOnComplete = false,
  FinanceTransaction? linkTransaction,
}) async {
  try {
    final apiKey = await _ensureGeminiApiKey(context, ref);
    if (apiKey == null || !context.mounted) return;

    await _runScanForImagePath(
      context,
      ref,
      imagePath: imagePath,
      apiKey: apiKey,
      linkTransaction: linkTransaction,
    );
  } finally {
    if (deleteSourceOnComplete) {
      try {
        final tempFile = File(imagePath);
        if (await tempFile.exists()) {
          await tempFile.delete();
        }
      } catch (_) {
        // Best-effort cleanup of cached share file.
      }
    }
  }
}

/// Resends an existing saved receipt's photo to Gemini with progressive 3-model retry.
/// Returns `null` on success, or the failure message if all attempts fail.
Future<String?> resendReceiptToGemini(
  BuildContext context,
  WidgetRef ref, {
  required Receipt receipt,
}) async {
  if (_isScanningReceipt) return null;
  final apiKey = await _ensureGeminiApiKey(context, ref);
  if (apiKey == null || !context.mounted) return null;

  _isScanningReceipt = true;
  final statusNotifier = ValueNotifier<String>(
    'Attempt 1/${AiReceiptParser.receiptModels.length} • '
    '${AiReceiptParser.displayNameForModel(AiReceiptParser.receiptModels.first)}',
  );

  _showGeminiProgressDialog(
    context,
    title: 'Resending to Gemini...',
    statusNotifier: statusNotifier,
  );

  try {
    final parsed = await ref
        .read(receiptDetailControllerProvider(receipt.receiptId).notifier)
        .resendToGemini(
          receipt,
          apiKey,
          onAttempt: (attempt, total, modelId) {
            final label = AiReceiptParser.displayNameForModel(modelId);
            statusNotifier.value = attempt == 1
                ? 'Attempt $attempt/$total • $label'
                : 'Retrying ($attempt/$total) • $label';
          },
        );

    if (!context.mounted) return null;
    Navigator.pop(context); // Dismiss loading dialog

    final modelLabel = parsed.modelUsed != null
        ? ' with ${AiReceiptParser.displayNameForModel(parsed.modelUsed!)}'
        : '';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Parsed ${parsed.items.length} '
          '${parsed.items.length == 1 ? 'item' : 'items'}$modelLabel',
        ),
      ),
    );

    if (parsed.items.isNotEmpty && context.mounted) {
      final alreadyLinked = await ref.read(
        linkedTransactionForReceiptProvider(receipt.receiptId).future,
      );
      if (alreadyLinked == null && context.mounted) {
        await _reconcileReceiptWithNotification(context, ref, receipt);
      }
    }
    return null;
  } catch (e) {
    if (!context.mounted) return e.toString().replaceAll('Exception: ', '');
    Navigator.pop(context);
    final errorMsg = e.toString().replaceAll('Exception: ', '');
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Resend failed: $errorMsg')));
    return errorMsg;
  } finally {
    statusNotifier.dispose();
    _isScanningReceipt = false;
  }
}

Future<String?> _ensureGeminiApiKey(BuildContext context, WidgetRef ref) async {
  final controller = ref.read(receiptsControllerProvider.notifier);
  final apiKey = await controller.getGeminiApiKey();

  if (apiKey.isEmpty) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'Please set your Gemini API key in Settings first',
          ),
          action: SnackBarAction(
            label: 'Settings',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const SettingsView()),
              );
            },
          ),
        ),
      );
    }
    return null;
  }
  return apiKey;
}

void _showGeminiProgressDialog(
  BuildContext context, {
  required String title,
  required ValueNotifier<String> statusNotifier,
}) {
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dialogCtx) => Dialog(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(width: 20),
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Theme.of(dialogCtx).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  ValueListenableBuilder<String>(
                    valueListenable: statusNotifier,
                    builder: (_, status, _) => Text(
                      status,
                      style: Theme.of(dialogCtx).textTheme.bodySmall?.copyWith(
                        color: Theme.of(dialogCtx).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

Future<void> _runScanForImagePath(
  BuildContext context,
  WidgetRef ref, {
  required String imagePath,
  required String apiKey,
  FinanceTransaction? linkTransaction,
}) async {
  if (_isScanningReceipt) return;
  _isScanningReceipt = true;

  final controller = ref.read(receiptsControllerProvider.notifier);
  final statusNotifier = ValueNotifier<String>(
    'Attempt 1/${AiReceiptParser.receiptModels.length} • '
    '${AiReceiptParser.displayNameForModel(AiReceiptParser.receiptModels.first)}',
  );

  _showGeminiProgressDialog(
    context,
    title: 'Reading receipt...',
    statusNotifier: statusNotifier,
  );

  try {
    final outcome = await controller.importAndParseReceipt(
      imagePath,
      apiKey,
      onAttempt: (attempt, total, modelId) {
        final label = AiReceiptParser.displayNameForModel(modelId);
        statusNotifier.value = attempt == 1
            ? 'Attempt $attempt/$total • $label'
            : 'Retrying ($attempt/$total) • $label';
      },
    );

    if (!context.mounted) return;
    Navigator.pop(context); // Dismiss loading dialog

    if (outcome.isDuplicate) {
      await _handleDuplicateOutcome(
        context,
        ref,
        outcome,
        linkTransaction: linkTransaction,
      );
      return;
    }

    await _reconcileReceiptWithNotification(
      context,
      ref,
      outcome.receipt,
      explicitTransaction: linkTransaction,
    );
    if (!context.mounted) return;

    if (outcome.parseNote != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Receipt saved without items — tap Resend to Gemini to try again.',
          ),
        ),
      );
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ReceiptDetailView(
          receipt: outcome.receipt,
          initialParseError: outcome.parseNote,
        ),
      ),
    );
  } catch (e) {
    if (!context.mounted) return;
    Navigator.pop(context);
    final errorMsg = e.toString().replaceAll('Exception: ', '');
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Scan failed: $errorMsg'),
        action: SnackBarAction(
          label: 'Retry',
          onPressed: () {
            _runScanForImagePath(
              context,
              ref,
              imagePath: imagePath,
              apiKey: apiKey,
              linkTransaction: linkTransaction,
            );
          },
        ),
      ),
    );
  } finally {
    statusNotifier.dispose();
    _isScanningReceipt = false;
  }
}

Future<void> _reconcileReceiptWithNotification(
  BuildContext context,
  WidgetRef ref,
  Receipt receipt, {
  FinanceTransaction? explicitTransaction,
}) async {
  final inboxController = ref.read(
    notificationInboxControllerProvider.notifier,
  );

  if (explicitTransaction != null) {
    await inboxController.linkTransactionToReceipt(
      tx: explicitTransaction,
      receipt: receipt,
    );
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Linked receipt to "${explicitTransaction.title}" payment',
          ),
        ),
      );
    }
    return;
  }

  final matches = await inboxController.findMatchingTransactionsForReceiptModel(
    receipt,
  );
  if (matches.isEmpty || !context.mounted) return;

  final best = matches.first;
  final sourceLabel = SupportedFinanceApp.displayNameForPackage(
    best.notificationPackage,
  );

  final shouldLink = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      final theme = Theme.of(dialogContext);
      return AlertDialog(
        icon: Icon(Icons.link_rounded, color: theme.colorScheme.primary),
        title: const Text('Link to Captured Payment?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'A recent payment notification matches this receipt. Linking prevents double-counting in Finance & Wallets.',
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.6,
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    best.title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${formatMoney(best.amount, best.currency)} • $sourceLabel',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    DateFormat.MMMd().add_jm().format(best.date),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Not Now'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(dialogContext, true),
            icon: const Icon(Icons.link, size: 18),
            label: const Text('Link Payment'),
          ),
        ],
      );
    },
  );

  if (shouldLink == true) {
    await inboxController.linkTransactionToReceipt(tx: best, receipt: receipt);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Linked to "${best.title}" payment')),
      );
    }
  }
}

enum _DuplicateAction { openExisting, saveSeparate }

Future<void> _handleDuplicateOutcome(
  BuildContext context,
  WidgetRef ref,
  ReceiptScanOutcome outcome, {
  FinanceTransaction? linkTransaction,
}) async {
  final existing = outcome.duplicateOf!;
  final defaultCurrency = ref.read(currencyProvider);
  final cur = (existing.currency?.isNotEmpty == true)
      ? existing.currency!
      : defaultCurrency;

  // Exact same image file: block immediately and open the existing receipt.
  if (outcome.duplicateReason == ReceiptDuplicateReason.sameImage ||
      outcome.pendingScan == null) {
    if (linkTransaction != null) {
      await ref
          .read(notificationInboxControllerProvider.notifier)
          .linkTransactionToReceipt(tx: linkTransaction, receipt: existing);
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '"${existing.store}" is already in your receipts — opening existing.',
        ),
      ),
    );
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ReceiptDetailView(receipt: existing),
      ),
    );
    return;
  }

  final reasonText = switch (outcome.duplicateReason!) {
    ReceiptDuplicateReason.sameReceiptNumber =>
      'A receipt with the same receipt number (${existing.receiptNumber}) is already saved.',
    ReceiptDuplicateReason.sameStoreDateTotal =>
      'A receipt with the same store, date, and total is already saved.',
    ReceiptDuplicateReason.sameImage =>
      'This exact receipt photo is already saved.',
  };

  final totalLabel =
      outcome.existingDuplicateTotal != null &&
          outcome.existingDuplicateTotal! > 0
      ? ' • ${formatMoney(outcome.existingDuplicateTotal!, cur)}'
      : '';

  final choice = await showDialog<_DuplicateAction>(
    context: context,
    builder: (dialogContext) {
      final theme = Theme.of(dialogContext);
      return AlertDialog(
        icon: Icon(
          Icons.content_copy_outlined,
          color: theme.colorScheme.primary,
        ),
        title: const Text('Receipt Already Exists'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(reasonText),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.6,
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    existing.store,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${DateFormat.yMMMd().format(existing.date)}$totalLabel',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () =>
                Navigator.pop(dialogContext, _DuplicateAction.saveSeparate),
            child: const Text('Save Anyway'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, _DuplicateAction.openExisting),
            child: const Text('Open Existing'),
          ),
        ],
      );
    },
  );

  if (!context.mounted) return;

  if (choice == _DuplicateAction.saveSeparate) {
    final saved = await ref
        .read(receiptsControllerProvider.notifier)
        .commitPendingScan(outcome.pendingScan!);
    if (!context.mounted) return;
    await _reconcileReceiptWithNotification(
      context,
      ref,
      saved,
      explicitTransaction: linkTransaction,
    );
    if (!context.mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ReceiptDetailView(receipt: saved),
      ),
    );
  } else if (choice == _DuplicateAction.openExisting) {
    if (linkTransaction != null) {
      await ref
          .read(notificationInboxControllerProvider.notifier)
          .linkTransactionToReceipt(tx: linkTransaction, receipt: existing);
    }
    if (!context.mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ReceiptDetailView(receipt: existing),
      ),
    );
  }
}
