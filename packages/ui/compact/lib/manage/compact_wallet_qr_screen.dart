// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Dedicated Management page for uploading and maintaining receiving QR codes
/// and optional receiving details (account name / number) per wallet.
class CompactWalletQrScreen extends ConsumerStatefulWidget {
  const CompactWalletQrScreen({super.key});

  @override
  ConsumerState<CompactWalletQrScreen> createState() =>
      _CompactWalletQrScreenState();
}

class _CompactWalletQrScreenState extends ConsumerState<CompactWalletQrScreen> {
  String? _busyWalletUuid;

  Future<void> _pickAndSaveQr(
    LedgerAccount wallet, {
    required bool fromCamera,
  }) async {
    setState(() => _busyWalletUuid = wallet.uuid);
    try {
      final bridge = ref.read(mediaShareBridgeProvider);
      final picked = await bridge.pickQrImage(fromCamera: fromCamera);
      if (picked == null || !mounted) return;

      final cropped = await showQrCropDialog(
        context,
        rawPicked: picked,
        walletName: wallet.name,
        onDecodeQrBytes: bridge.decodeQrFromImageBytes,
        onCompressQrBytes: bridge.compressQrImageBytes,
      );
      if (cropped == null || !mounted) return;

      final emv = EmvQrPayload.tryParse(cropped.decodedPayload);
      await ref.read(accountRepositoryProvider).setQrImage(
            wallet.uuid,
            qrImageBase64: cropped.base64Data,
            qrPayload: emv?.raw,
            clearQrPayload: emv == null,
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

  Future<void> _showUploadSourceSheet(LedgerAccount wallet) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const HyperSheetHandle(),
            Text(
              'Upload QR · ${wallet.name}',
              style: Theme.of(ctx)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            ListTile(
              leading: const Icon(Icons.photo_library_rounded),
              title: const Text(
                'Choose from Gallery',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: const Text(
                'Pick a saved GCash, Maya, SeaBank, GoTyme, or InstaPay QR image',
              ),
              onTap: () => Navigator.pop(ctx, 'gallery'),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.photo_camera_rounded),
              title: const Text(
                'Take Photo',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: const Text('Capture a QR code from another screen'),
              onTap: () => Navigator.pop(ctx, 'camera'),
            ),
          ],
        ),
      ),
    );
    if (choice == 'gallery') {
      await _pickAndSaveQr(wallet, fromCamera: false);
    } else if (choice == 'camera') {
      await _pickAndSaveQr(wallet, fromCamera: true);
    }
  }

  Future<void> _showEditDetailsSheet(LedgerAccount wallet) async {
    final nameCtrl = TextEditingController(text: wallet.qrAccountName ?? '');
    final numberCtrl =
        TextEditingController(text: wallet.qrAccountNumber ?? '');

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          4,
          20,
          MediaQuery.of(ctx).viewInsets.bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const HyperSheetHandle(),
            Text(
              'Receiving Details · ${wallet.name}',
              style: Theme.of(ctx)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              'Optional name and mobile/account number shown below the QR on shared collection receipts.',
              style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                    color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: nameCtrl,
              textCapitalization: TextCapitalization.words,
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
            const SizedBox(height: 18),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save Details'),
            ),
          ],
        ),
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
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Updated details for ${wallet.name}')),
        );
      }
    }
    nameCtrl.dispose();
    numberCtrl.dispose();
  }

  Future<void> _confirmRemoveQr(LedgerAccount wallet) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove QR code?'),
        content: Text(
          'Remove the uploaded receiving QR image for ${wallet.name}?',
        ),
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

    await ref.read(accountRepositoryProvider).removeQrImage(wallet.uuid);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Removed QR code for ${wallet.name}')),
      );
    }
  }

  void _showFullScreenQr(LedgerAccount wallet, MemoryImage qrImage) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(20),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      wallet.name,
                      style: Theme.of(ctx)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 340),
                  child: Image(
                    image: qrImage,
                    fit: BoxFit.contain,
                    gaplessPlayback: true,
                  ),
                ),
              ),
              if ((wallet.qrAccountName ?? '').isNotEmpty ||
                  (wallet.qrAccountNumber ?? '').isNotEmpty) ...[
                const SizedBox(height: 12),
                if ((wallet.qrAccountName ?? '').isNotEmpty)
                  Text(
                    wallet.qrAccountName!,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                if ((wallet.qrAccountNumber ?? '').isNotEmpty)
                  Text(
                    wallet.qrAccountNumber!,
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
              ],
            ],
          ),
        ),
      ),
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
    final configured = wallets.where((w) => w.hasQrImage).toList();
    final unconfigured = wallets.where((w) => !w.hasQrImage).toList();

    return Scaffold(
      body: HyperAmbientCanvas(
        child: CustomScrollView(
          slivers: [
            const HyperSliverAppBar(title: 'Wallet QR Codes'),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
              sliver: SliverList.list(
                children: [
                  HyperGlassCard(
                    tintColor: const Color(0xFF10B981),
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981)
                                .withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(
                            Icons.qr_code_2_rounded,
                            color: Color(0xFF10B981),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${configured.length} of ${wallets.length} wallets have a QR',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Upload your GCash, Maya, SeaBank, GoTyme, or bank QR images here. When sharing a Collection Receipt, your friend\'s default wallet QR is attached automatically.',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (wallets.isEmpty) ...[
                    const SizedBox(height: 16),
                    HyperGlassCard(
                      padding: const EdgeInsets.all(20),
                      child: Text(
                        'No wallets found yet. Add a wallet under Wallets & Categories first.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ] else ...[
                    if (configured.isNotEmpty) ...[
                      const SizedBox(height: 18),
                      const HyperSectionLabel('READY FOR COLLECTION RECEIPTS'),
                      for (final w in configured) ...[
                        _WalletQrCard(
                          wallet: w,
                          providerName: w.providerUuid == null
                              ? null
                              : providerById[w.providerUuid]?.name,
                          busy: _busyWalletUuid == w.uuid,
                          onUpload: () => _showUploadSourceSheet(w),
                          onEditDetails: () => _showEditDetailsSheet(w),
                          onRemove: () => _confirmRemoveQr(w),
                          onTapPreview: (img) => _showFullScreenQr(w, img),
                        ),
                        const SizedBox(height: 10),
                      ],
                    ],
                    if (unconfigured.isNotEmpty) ...[
                      const SizedBox(height: 18),
                      const HyperSectionLabel('ADD QR CODE'),
                      for (final w in unconfigured) ...[
                        _WalletQrCard(
                          wallet: w,
                          providerName: w.providerUuid == null
                              ? null
                              : providerById[w.providerUuid]?.name,
                          busy: _busyWalletUuid == w.uuid,
                          onUpload: () => _showUploadSourceSheet(w),
                          onEditDetails: () => _showEditDetailsSheet(w),
                          onRemove: null,
                          onTapPreview: null,
                        ),
                        const SizedBox(height: 10),
                      ],
                    ],
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WalletQrCard extends ConsumerWidget {
  final LedgerAccount wallet;
  final String? providerName;
  final bool busy;
  final VoidCallback onUpload;
  final VoidCallback onEditDetails;
  final VoidCallback? onRemove;
  final void Function(MemoryImage qrImage)? onTapPreview;

  const _WalletQrCard({
    required this.wallet,
    required this.providerName,
    required this.busy,
    required this.onUpload,
    required this.onEditDetails,
    required this.onRemove,
    required this.onTapPreview,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final accent = colorFromHex(
      wallet.colorHex,
      fallback: const Color(0xFF2563EB),
    );
    final qrBase64 = wallet.hasQrImage
        ? ref.watch(accountQrImageProvider(wallet.uuid)).asData?.value
        : null;
    final qrImage = decodedQrMemoryImage(qrBase64);

    return HyperGlassCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: accent.withValues(alpha: 0.18),
                foregroundColor: accent,
                child: Icon(
                  qrImage != null
                      ? Icons.qr_code_2_rounded
                      : Icons.account_balance_wallet_rounded,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      wallet.name,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      [
                        ?providerName,
                        wallet.currencyCode,
                      ].join(' · '),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: (qrImage != null
                          ? const Color(0xFF10B981)
                          : theme.colorScheme.onSurfaceVariant)
                      .withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  qrImage != null
                      ? (wallet.hasEmvQrPayload
                          ? 'QR Ph · Auto-Amount'
                          : 'QR Ready')
                      : 'No QR',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: qrImage != null
                        ? const Color(0xFF10B981)
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          if (qrImage != null) ...[
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                GestureDetector(
                  onTap: () => onTapPreview?.call(qrImage),
                  child: Container(
                    width: 96,
                    height: 96,
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: theme.colorScheme.outlineVariant
                            .withValues(alpha: 0.5),
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image(
                        image: qrImage,
                        fit: BoxFit.contain,
                        gaplessPlayback: true,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if ((wallet.qrAccountName ?? '').isNotEmpty)
                        Text(
                          wallet.qrAccountName!,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      if ((wallet.qrAccountNumber ?? '').isNotEmpty)
                        Text(
                          wallet.qrAccountNumber!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      if ((wallet.qrAccountName ?? '').isEmpty &&
                          (wallet.qrAccountNumber ?? '').isEmpty)
                        Text(
                          'Tap Details to optionally show your account name or mobile number under the QR.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      const SizedBox(height: 6),
                      Text(
                        'Tap QR to enlarge',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ] else if ((wallet.qrAccountName ?? '').isNotEmpty ||
              (wallet.qrAccountNumber ?? '').isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              [
                if ((wallet.qrAccountName ?? '').isNotEmpty)
                  wallet.qrAccountName!,
                if ((wallet.qrAccountNumber ?? '').isNotEmpty)
                  wallet.qrAccountNumber!,
              ].join(' · '),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                onPressed: busy ? null : onUpload,
                icon: busy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        qrImage != null
                            ? Icons.sync_rounded
                            : Icons.upload_rounded,
                        size: 18,
                      ),
                label: Text(qrImage != null ? 'Replace QR' : 'Upload QR'),
              ),
              OutlinedButton.icon(
                onPressed: busy ? null : onEditDetails,
                icon: const Icon(Icons.badge_outlined, size: 18),
                label: const Text('Details'),
              ),
              if (onRemove != null)
                TextButton.icon(
                  onPressed: busy ? null : onRemove,
                  style: TextButton.styleFrom(
                    foregroundColor: theme.colorScheme.error,
                  ),
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: const Text('Remove'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
