// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:butterfly_core/core.dart';
import 'package:flutter/material.dart';

/// Verifies that at least one on-device AI Core profile or configured cloud AI
/// provider is ready to scan before launching the camera/gallery picker.
///
/// Shows an actionable [SnackBar] and returns `false` when scanning is not yet
/// configured.
Future<bool> ensureScannerReady(
  BuildContext context,
  OcrBridge ocr,
) async {
  final status = await ocr.checkEngineStatus();
  if (status.canScan) return true;
  if (!context.mounted) return false;
  final hint = status.aiCore == AiCoreAvailability.downloadable
      ? 'Download On-Device AI Core or add an API key in Manage → Settings → AI Engine & Scanner.'
      : 'Enable On-Device AI Core or add an API key in Manage → Settings → AI Engine & Scanner.';
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(hint)));
  return false;
}

/// Strips Dart exception type prefixes for cleaner user-facing scanner errors.
String formatScannerError(Object error) => error
    .toString()
    .replaceFirst('Exception: ', '')
    .replaceFirst('Bad state: ', '')
    .trim();

/// Displays a live non-dismissible scanning status dialog while [task] runs,
/// updating the status message on every `onProgress` callback and closing
/// automatically when [task] finishes, cancels, or throws.
Future<T?> runWithScannerStatusDialog<T>(
  BuildContext context, {
  required String title,
  required String initialStatus,
  required Future<T?> Function(void Function(String status) onProgress) task,
}) async {
  final progress = ValueNotifier<String>(initialStatus);
  var dialogOpen = true;
  var disposed = false;

  unawaited(
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        return PopScope(
          canPop: false,
          child: AlertDialog(
            title: Row(
              children: [
                const Icon(
                  Icons.document_scanner_rounded,
                  size: 20,
                  color: Color(0xFF8B5CF6),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            content: ValueListenableBuilder<String>(
              valueListenable: progress,
              builder: (_, msg, _) => Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      msg,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ).whenComplete(() => dialogOpen = false),
  );

  try {
    return await task((status) {
      if (!disposed) {
        progress.value = status;
      }
    });
  } finally {
    if (dialogOpen && context.mounted) {
      dialogOpen = false;
      Navigator.of(context, rootNavigator: true).pop();
    }
    disposed = true;
    progress.dispose();
  }
}
