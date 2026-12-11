// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Wide-screen Management pane for uploading and managing receiving wallet
/// QR codes and optional account name/number details.
class WideWalletQrPane extends ConsumerStatefulWidget {
  const WideWalletQrPane({super.key});

  @override
  ConsumerState<WideWalletQrPane> createState() => _WideWalletQrPaneState();
}

class _WideWalletQrPaneState extends ConsumerState<WideWalletQrPane> {
  String? _busyWalletUuid;

  Future<void> _uploadQr(LedgerAccount wallet) async {
    setState(() => _busyWalletUuid = wallet.uuid);
    try {
      final bridge = ref.read(mediaShareBridgeProvider);
      final picked = await bridge.pickQrImage();
      if (picked == null || !mounted) return;
      final cropped = await showQrCropDialog(
        context,
        rawPicked: picked,
        walletName: wallet.name,
        onDecodeQrBytes: bridge.decodeQrFromImageBytes,
      );
      if (cropped == null || !mounted) return;
      final emv = EmvQrPayload.tryParse(cropped.decodedPayload);
      await ref.read(accountRepositoryProvider).upsert(
            wallet.copyWith(
              qrImageBase64: cropped.base64Data,
              qrPayload: emv?.raw,
              clearQrPayload: emv == null,
            ),
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            emv != null
                ? 'Saved QR for ${wallet.name} (amount pre-fill enabled)'
                : 'Saved QR code for ${wallet.name}',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not upload QR: $e')),
      );
    } finally {
      if (mounted) setState(() => _busyWalletUuid = null);
    }
  }

  Future<void> _editDetails(LedgerAccount wallet) async {
    final nameCtrl = TextEditingController(text: wallet.qrAccountName ?? '');
    final numberCtrl =
        TextEditingController(text: wallet.qrAccountNumber ?? '');
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Receiving Details · ${wallet.name}'),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Account Name (optional)',
                  hintText: 'e.g. Juan Dela Cruz',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: numberCtrl,
                decoration: const InputDecoration(
                  labelText: 'Account / Mobile Number (optional)',
                  hintText: 'e.g. 0917 123 4567',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (saved == true) {
      final acctName = nameCtrl.text.trim();
      final acctNum = numberCtrl.text.trim();
      await ref.read(accountRepositoryProvider).upsert(
            wallet.copyWith(
              qrAccountName: acctName.isEmpty ? null : acctName,
              clearQrAccountName: acctName.isEmpty,
              qrAccountNumber: acctNum.isEmpty ? null : acctNum,
              clearQrAccountNumber: acctNum.isEmpty,
            ),
          );
    }
    nameCtrl.dispose();
    numberCtrl.dispose();
  }

  Future<void> _removeQr(LedgerAccount wallet) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove QR code?'),
        content: Text('Remove the uploaded QR image for ${wallet.name}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(accountRepositoryProvider).upsert(
          wallet.copyWith(clearQrImageBase64: true, clearQrPayload: true),
        );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final providers =
        ref.watch(providersListProvider).asData?.value ?? const [];
    final providerById = {for (final p in providers) p.uuid: p};

    final wallets = accounts
        .where(
          (a) => !a.isSystem && !a.archived && a.nature == AccountNature.asset,
        )
        .toList(growable: false);
    final configuredCount = wallets.where((w) => w.hasQrImage).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Wallet QR Codes',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$configuredCount of ${wallets.length} receiving wallets configured • Included automatically on shared Collection Receipts',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: wallets.isEmpty
              ? const HyperGlassCard(
                  padding: EdgeInsets.all(24),
                  child: Center(
                    child: Text(
                      'No wallets found. Add a wallet in Wallets & Categories first.',
                    ),
                  ),
                )
              : GridView.builder(
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 420,
                    mainAxisExtent: 230,
                    crossAxisSpacing: 14,
                    mainAxisSpacing: 14,
                  ),
                  itemCount: wallets.length,
                  itemBuilder: (ctx, i) {
                    final w = wallets[i];
                    final accent = colorFromHex(
                      w.colorHex,
                      fallback: const Color(0xFF2563EB),
                    );
                    final qrImage = decodedQrMemoryImage(w.qrImageBase64);
                    final busy = _busyWalletUuid == w.uuid;
                    final providerName = w.providerUuid == null
                        ? null
                        : providerById[w.providerUuid]?.name;

                    return HyperGlassCard(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 18,
                                backgroundColor: accent.withValues(alpha: 0.18),
                                foregroundColor: accent,
                                child: const Icon(
                                  Icons.qr_code_2_rounded,
                                  size: 18,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      w.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 15,
                                      ),
                                    ),
                                    Text(
                                      [
                                        ?providerName,
                                        w.currencyCode,
                                      ].join(' · '),
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                        color:
                                            theme.colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Expanded(
                            child: Row(
                              children: [
                                Container(
                                  width: 92,
                                  height: 92,
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: qrImage != null
                                        ? Colors.white
                                        : theme.colorScheme.surfaceContainerHighest
                                            .withValues(alpha: 0.45),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: qrImage != null
                                      ? Image(
                                          image: qrImage,
                                          fit: BoxFit.contain,
                                          gaplessPlayback: true,
                                        )
                                      : Icon(
                                          Icons.qr_code_2_rounded,
                                          size: 38,
                                          color: theme
                                              .colorScheme.onSurfaceVariant
                                              .withValues(alpha: 0.5),
                                        ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      if ((w.qrAccountName ?? '').isNotEmpty)
                                        Text(
                                          w.qrAccountName!,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      if ((w.qrAccountNumber ?? '').isNotEmpty)
                                        Text(
                                          w.qrAccountNumber!,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.bodySmall,
                                        ),
                                      if ((w.qrAccountName ?? '').isEmpty &&
                                          (w.qrAccountNumber ?? '').isEmpty)
                                        Text(
                                          qrImage != null
                                              ? 'QR code uploaded'
                                              : 'No QR uploaded yet',
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                            color: theme
                                                .colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              FilledButton.tonalIcon(
                                onPressed: busy ? null : () => _uploadQr(w),
                                icon: Icon(
                                  qrImage != null
                                      ? Icons.sync_rounded
                                      : Icons.upload_rounded,
                                  size: 16,
                                ),
                                label: Text(
                                  qrImage != null ? 'Replace' : 'Upload QR',
                                ),
                              ),
                              const SizedBox(width: 8),
                              OutlinedButton(
                                onPressed: busy ? null : () => _editDetails(w),
                                child: const Text('Details'),
                              ),
                              const Spacer(),
                              if (qrImage != null)
                                IconButton(
                                  tooltip: 'Remove QR',
                                  onPressed: busy ? null : () => _removeQr(w),
                                  icon: Icon(
                                    Icons.delete_outline_rounded,
                                    size: 18,
                                    color: theme.colorScheme.error,
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
