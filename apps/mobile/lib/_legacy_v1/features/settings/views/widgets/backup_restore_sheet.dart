// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/services/data_transfer_service.dart';

/// Modal bottom sheet listing JSON backups saved in `Documents/<app>/backups/`.
/// Returns the selected [BackupFileEntry] or `null` if cancelled.
Future<BackupFileEntry?> showBackupPickerSheet(
  BuildContext context, {
  required List<BackupFileEntry> backups,
  required String folderLabel,
}) {
  return showModalBottomSheet<BackupFileEntry>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) =>
        _BackupRestoreSheet(backups: backups, folderLabel: folderLabel),
  );
}

class _BackupRestoreSheet extends StatelessWidget {
  final List<BackupFileEntry> backups;
  final String folderLabel;

  const _BackupRestoreSheet({required this.backups, required this.folderLabel});

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dateFmt = DateFormat.yMMMd().add_jm();

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.72,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: theme.colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Text(
              'Restore Backup',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Backups in $folderLabel/backups',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            const Divider(),
            if (backups.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 32),
                child: Column(
                  children: [
                    Icon(
                      Icons.cloud_off_outlined,
                      size: 48,
                      color: theme.colorScheme.outline,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'No backups found',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Create a JSON backup first, or copy a backup file into $folderLabel/backups.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: backups.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final entry = backups[index];
                    final summary = entry.summary;
                    final isValid = summary != null;

                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      enabled: isValid,
                      leading: CircleAvatar(
                        backgroundColor: isValid
                            ? theme.colorScheme.primaryContainer
                            : theme.colorScheme.errorContainer,
                        foregroundColor: isValid
                            ? theme.colorScheme.onPrimaryContainer
                            : theme.colorScheme.onErrorContainer,
                        child: Icon(
                          isValid ? Icons.restore : Icons.broken_image_outlined,
                          size: 20,
                        ),
                      ),
                      title: Text(
                        entry.fileName,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        isValid
                            ? '${dateFmt.format(summary.exportedAt ?? entry.modifiedAt)} • '
                                  '${_formatSize(entry.sizeBytes)} • v${summary.schemaVersion}\n'
                                  '${summary.hasFinanceData ? '${summary.accountsCount} wallets • ${summary.transactionsCount} entries • ${summary.receiptsCount} receipts' : '${summary.receiptsCount} receipts • ${summary.itemsCount} items • ${summary.peopleCount} people'}'
                            : 'Invalid or corrupted backup file',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: isValid
                              ? theme.colorScheme.onSurfaceVariant
                              : theme.colorScheme.error,
                        ),
                      ),
                      isThreeLine: isValid,
                      trailing: isValid
                          ? const Icon(Icons.chevron_right)
                          : null,
                      onTap: isValid
                          ? () => Navigator.pop(context, entry)
                          : null,
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
