import 'package:flutter/material.dart';
import '../services/ota_update_service.dart';

/// Shows an update prompt for [result] (requires `result.latestRelease != null`)
/// that downloads the APK with progress and launches Android's installer.
Future<void> showUpdateDialog(BuildContext context, UpdateCheckResult result) {
  final release = result.latestRelease;
  if (release == null) return Future.value();
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => _UpdateDialog(result: result, release: release),
  );
}

class _UpdateDialog extends StatefulWidget {
  final UpdateCheckResult result;
  final ReleaseInfo release;

  const _UpdateDialog({required this.result, required this.release});

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

enum _InstallPhase { prompt, downloading, installing, error }

class _UpdateDialogState extends State<_UpdateDialog> {
  _InstallPhase _phase = _InstallPhase.prompt;
  int _receivedBytes = 0;
  int _totalBytes = -1;
  String? _error;

  String _formatMb(int bytes) => '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';

  Future<void> _startUpdate() async {
    setState(() {
      _phase = _InstallPhase.downloading;
      _receivedBytes = 0;
      _totalBytes = widget.release.apkSizeBytes ?? -1;
      _error = null;
    });

    try {
      // Check Android's "Install unknown apps" permission before downloading.
      if (!await OtaUpdateService.canInstallPackages()) {
        final granted = await OtaUpdateService.requestInstallPermission();
        if (!granted) {
          if (mounted) {
            setState(() {
              _phase = _InstallPhase.error;
              _error = 'Please allow installing updates from this app in Android settings, then try again.';
            });
          }
          return;
        }
      }

      final apkFile = await OtaUpdateService.downloadApk(
        widget.release,
        onProgress: (received, total) {
          if (!mounted) return;
          setState(() {
            _receivedBytes = received;
            if (total > 0) _totalBytes = total;
          });
        },
      );

      if (!mounted) return;
      setState(() => _phase = _InstallPhase.installing);

      await OtaUpdateService.installApk(apkFile.path);

      if (mounted) {
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _phase = _InstallPhase.error;
          _error = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final release = widget.release;
    final progress = (_totalBytes > 0) ? (_receivedBytes / _totalBytes).clamp(0.0, 1.0) : null;

    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.system_update, color: theme.colorScheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _phase == _InstallPhase.downloading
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
            if (release.apkSizeBytes != null && _phase == _InstallPhase.prompt)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  'Download size: ${_formatMb(release.apkSizeBytes!)}',
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.outline),
                ),
              ),
            if (widget.result.isDevBuild && _phase == _InstallPhase.prompt) ...[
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
            if (_phase == _InstallPhase.prompt && release.releaseNotes.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text("What's new", style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text(release.releaseNotes, style: theme.textTheme.bodySmall),
            ],
            if (_phase == _InstallPhase.downloading) ...[
              const SizedBox(height: 16),
              LinearProgressIndicator(value: progress),
              const SizedBox(height: 8),
              Text(
                _totalBytes > 0
                    ? '${_formatMb(_receivedBytes)} / ${_formatMb(_totalBytes)} '
                        '(${((progress ?? 0) * 100).toStringAsFixed(0)}%)'
                    : 'Downloaded ${_formatMb(_receivedBytes)}…',
                style: theme.textTheme.bodySmall,
              ),
            ],
            if (_phase == _InstallPhase.installing) ...[
              const SizedBox(height: 16),
              const Row(
                children: [
                  SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                  SizedBox(width: 12),
                  Expanded(child: Text('Opening Android installer…')),
                ],
              ),
            ],
            if (_phase == _InstallPhase.error && _error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        if (_phase == _InstallPhase.prompt) ...[
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Later'),
          ),
          FilledButton(
            onPressed: _startUpdate,
            child: const Text('Download & Install'),
          ),
        ] else if (_phase == _InstallPhase.error) ...[
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
          FilledButton(
            onPressed: _startUpdate,
            child: const Text('Try Again'),
          ),
        ],
      ],
    );
  }
}
