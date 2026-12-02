// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import '../controllers/update_controller.dart';
import '../services/ota_update_service.dart';

/// Shows an update prompt for [result] (requires `result.latestRelease != null`).
Future<void> showUpdateDialog(BuildContext context, UpdateCheckResult result) {
  final release = result.latestRelease;
  if (release == null) return Future.value();
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => _UpdateDialogView(result: result, release: release),
  );
}

class _UpdateDialogView extends StatefulWidget {
  final UpdateCheckResult result;
  final ReleaseInfo release;

  const _UpdateDialogView({required this.result, required this.release});

  @override
  State<_UpdateDialogView> createState() => _UpdateDialogViewState();
}

class _UpdateDialogViewState extends State<_UpdateDialogView> {
  late final UpdateController _controller;

  @override
  void initState() {
    super.initState();
    _controller = UpdateController(widget.release);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String _formatMb(int bytes) =>
      '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';

  Future<void> _onInstallPressed() async {
    final launched = await _controller.startUpdate();
    if (launched && mounted) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final release = widget.release;

    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final state = _controller.state;
        final phase = state.phase;

        return AlertDialog(
          title: Row(
            children: [
              Icon(Icons.system_update, color: theme.colorScheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  phase == UpdateInstallPhase.downloading
                      ? 'Downloading Update'
                      : 'Update Available',
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'v${widget.result.currentVersion} → ${release.tagName}',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.primary,
                  ),
                ),
                if (release.apkSizeBytes != null &&
                    phase == UpdateInstallPhase.prompt)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      'Download size: ${_formatMb(release.apkSizeBytes!)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.outline,
                      ),
                    ),
                  ),
                if (widget.result.isDevBuild &&
                    phase == UpdateInstallPhase.prompt) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.amber.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.amber.shade700),
                    ),
                    child: Text(
                      'You are running the (Dev) build. Installing this release APK will install '
                      'or update the separate release app, not overwrite the dev build.',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ],
                if (phase == UpdateInstallPhase.prompt &&
                    release.releaseNotes.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    "What's new",
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(release.releaseNotes, style: theme.textTheme.bodySmall),
                ],
                if (phase == UpdateInstallPhase.downloading) ...[
                  const SizedBox(height: 16),
                  LinearProgressIndicator(value: state.progress),
                  const SizedBox(height: 8),
                  Text(
                    state.totalBytes > 0
                        ? '${_formatMb(state.receivedBytes)} / ${_formatMb(state.totalBytes)} '
                              '(${((state.progress ?? 0) * 100).toStringAsFixed(0)}%)'
                        : 'Downloaded ${_formatMb(state.receivedBytes)}…',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
                if (phase == UpdateInstallPhase.installing) ...[
                  const SizedBox(height: 16),
                  const Row(
                    children: [
                      SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      SizedBox(width: 12),
                      Expanded(child: Text('Opening Android installer…')),
                    ],
                  ),
                ],
                if (phase == UpdateInstallPhase.error &&
                    state.error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    state.error!,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            if (phase == UpdateInstallPhase.prompt) ...[
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Later'),
              ),
              FilledButton(
                onPressed: _onInstallPressed,
                child: const Text('Download & Install'),
              ),
            ] else if (phase == UpdateInstallPhase.error) ...[
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Close'),
              ),
              FilledButton(
                onPressed: _onInstallPressed,
                child: const Text('Try Again'),
              ),
            ],
          ],
        );
      },
    );
  }
}
