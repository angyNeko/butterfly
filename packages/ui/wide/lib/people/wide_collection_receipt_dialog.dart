// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../shared/wide_helpers.dart';

/// Centered Wide-screen dialog for previewing, overriding the receiving wallet
/// QR, toggling included unpaid splits, and exporting/sharing the Collection
/// Receipt PNG image.
Future<void> showWideCollectionReceiptDialog(
  BuildContext context,
  WidgetRef ref, {
  required PersonBalance personBalance,
  OpenReceivablePosting? targetPosting,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => Dialog(
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820, maxHeight: 760),
        child: _WideCollectionReceiptDialog(
          personUuid: personBalance.person.uuid,
          initialCurrencyCode: personBalance.currencyCode,
          targetPostingUuid: targetPosting?.postingUuid,
        ),
      ),
    ),
  );
}

class _WideCollectionReceiptDialog extends ConsumerStatefulWidget {
  final String personUuid;
  final String initialCurrencyCode;
  final String? targetPostingUuid;

  const _WideCollectionReceiptDialog({
    required this.personUuid,
    required this.initialCurrencyCode,
    this.targetPostingUuid,
  });

  @override
  ConsumerState<_WideCollectionReceiptDialog> createState() =>
      _WideCollectionReceiptDialogState();
}

class _WideCollectionReceiptDialogState
    extends ConsumerState<_WideCollectionReceiptDialog> {
  final GlobalKey _receiptKey = GlobalKey();
  final TextEditingController _noteCtrl = TextEditingController();

  String? _selectedWalletUuid;
  bool _walletInitialized = false;
  Set<String>? _selectedPostingUuids;
  bool _prefillAmountInQr = true;
  bool _sharing = false;
  bool _uploadingQr = false;
  String? _error;

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _setDefaultWallet(Person person, String walletUuid) async {
    await ref.read(personRepositoryProvider).upsert(
          person.copyWith(defaultCollectionAccountUuid: walletUuid),
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Updated default wallet for ${person.name}')),
    );
  }

  Future<void> _quickUploadQr(LedgerAccount wallet) async {
    setState(() {
      _uploadingQr = true;
      _error = null;
    });
    try {
      final bridge = ref.read(mediaShareBridgeProvider);
      final picked = await bridge.pickQrImage();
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
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not upload QR: $e');
    } finally {
      if (mounted) setState(() => _uploadingQr = false);
    }
  }

  Future<void> _shareReceipt({
    required Person person,
    required int totalMinor,
    required CurrencySpec spec,
    required LedgerAccount? wallet,
    required String? qrImageBase64,
  }) async {
    setState(() {
      _sharing = true;
      _error = null;
    });
    try {
      var resolvedQr = qrImageBase64;
      if (resolvedQr == null && wallet != null && wallet.hasQrImage) {
        resolvedQr = await ref.read(accountQrImageProvider(wallet.uuid).future);
        if (resolvedQr != null && mounted) {
          // Allow Riverpod's watched provider update to rebuild the card first.
          await WidgetsBinding.instance.endOfFrame;
        }
      }
      final qrImage = decodedQrMemoryImage(resolvedQr);
      if (qrImage != null && mounted) {
        await precacheImage(qrImage, context);
      }
      await WidgetsBinding.instance.endOfFrame;
      final pngBytes = await captureBoundaryToPng(_receiptKey, pixelRatio: 3.0);
      final slug = person.name
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
          .replaceAll(RegExp(r'^_+|_+$'), '');
      final dateStr = todayIsoDate();
      final amountText = wideFormatMinor(totalMinor > 0 ? totalMinor : 0, spec);
      await ref.read(mediaShareBridgeProvider).sharePngImage(
            pngBytes: pngBytes,
            fileName: 'collection_${slug.isEmpty ? 'receipt' : slug}_$dateStr.png',
            text: wallet != null
                ? 'Collection receipt for ${person.name}: $amountText via ${wallet.name}'
                : 'Collection receipt for ${person.name}: $amountText',
            subject: 'Collection Receipt · ${person.name} ($amountText)',
          );
    } catch (e) {
      if (mounted) setState(() => _error = 'Export/share failed: $e');
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final people = ref.watch(peopleProvider).asData?.value ?? const [];
    final person =
        people.where((p) => p.uuid == widget.personUuid).firstOrNull;
    final balances = ref.watch(peopleBalancesProvider).asData?.value ?? const [];
    final bal =
        balances.where((b) => b.person.uuid == widget.personUuid).firstOrNull;
    final openItems =
        ref.watch(openReceivablesProvider(widget.personUuid)).asData?.value ??
            const [];
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final providers =
        ref.watch(providersListProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();

    if (person == null) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: Text('Person not found.')),
      );
    }

    final spec = wideResolveCurrency(
      currencies,
      bal?.currencyCode ?? widget.initialCurrencyCode,
    );
    final providerById = {for (final p in providers) p.uuid: p};
    final receivingWallets = accounts
        .where(
          (a) => !a.isSystem && !a.archived && a.nature == AccountNature.asset,
        )
        .toList(growable: false);

    if (!_walletInitialized && receivingWallets.isNotEmpty) {
      _walletInitialized = true;
      _selectedWalletUuid =
          resolveInitialCollectionWallet(person, receivingWallets)?.uuid;
    }
    final selectedWallet = _selectedWalletUuid == null
        ? null
        : receivingWallets
            .where((w) => w.uuid == _selectedWalletUuid)
            .firstOrNull;

    if (_selectedPostingUuids == null && openItems.isNotEmpty) {
      if (widget.targetPostingUuid != null &&
          openItems.any((o) => o.postingUuid == widget.targetPostingUuid)) {
        _selectedPostingUuids = {widget.targetPostingUuid!};
      } else {
        _selectedPostingUuids = openItems.map((o) => o.postingUuid).toSet();
      }
    }
    final activeSelection = _selectedPostingUuids ?? const <String>{};
    final includedItems = openItems
        .where((o) => activeSelection.contains(o.postingUuid))
        .toList(growable: false);
    final receiptLines = includedItems
        .map((o) => CollectionReceiptLine.fromOpenPosting(o, spec))
        .toList(growable: false);
    final totalDueMinor = includedItems.isNotEmpty
        ? receiptLines.fold<int>(0, (s, l) => s + l.signedAmountMinor)
        : (bal?.netMinor ?? 0);

    final now = DateTime.now();
    final todayLabel =
        '${wideShortMonths[now.month - 1]} ${now.day}, ${now.year}';
    final isOverridden = selectedWallet != null &&
        selectedWallet.uuid != person.defaultCollectionAccountUuid;
    final selectedQrImageBase64 =
        selectedWallet != null && selectedWallet.hasQrImage
            ? ref.watch(accountQrImageProvider(selectedWallet.uuid)).asData?.value
            : null;
    final emvQr = selectedWallet?.parsedEmvQr;
    final canPrefillAmount =
        emvQr != null && totalDueMinor > 0 && emvQr.supportsCurrency(spec.code);
    String? dynamicQrPayload;
    if (canPrefillAmount && _prefillAmountInQr) {
      try {
        dynamicQrPayload = emvQr.withAmount(
          totalDueMinor,
          minorUnitFactor: spec.minorUnitFactor,
        );
      } catch (_) {
        dynamicQrPayload = null;
      }
    }

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Share Collection Receipt · ${person.name}',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const Divider(),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Left Controls
                Expanded(
                  flex: 5,
                  child: ListView(
                    padding: const EdgeInsets.only(right: 16, top: 8),
                    children: [
                      if (_error != null) ...[
                        Text(
                          _error!,
                          style: TextStyle(
                            color: theme.colorScheme.error,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      const HyperSectionLabel('RECEIVING WALLET'),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final w in receivingWallets)
                            ChoiceChip(
                              selected: w.uuid == selectedWallet?.uuid,
                              avatar: Icon(
                                w.hasQrImage
                                    ? Icons.qr_code_2_rounded
                                    : Icons.account_balance_wallet_outlined,
                                size: 16,
                                color: w.hasQrImage
                                    ? const Color(0xFF10B981)
                                    : null,
                              ),
                              label: Text(
                                w.uuid == person.defaultCollectionAccountUuid
                                    ? '${w.name} ★'
                                    : w.name,
                              ),
                              onSelected: (_) =>
                                  setState(() => _selectedWalletUuid = w.uuid),
                            ),
                        ],
                      ),
                      if (isOverridden) ...[
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: () =>
                                _setDefaultWallet(person, selectedWallet.uuid),
                            icon: const Icon(
                              Icons.star_outline_rounded,
                              size: 16,
                            ),
                            label: Text(
                              'Set ${selectedWallet.name} as ${person.name}\'s default',
                            ),
                          ),
                        ),
                      ],
                      if (selectedWallet != null &&
                          !selectedWallet.hasQrImage) ...[
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: _uploadingQr
                              ? null
                              : () => _quickUploadQr(selectedWallet),
                          icon: const Icon(Icons.upload_rounded, size: 16),
                          label: Text(
                            _uploadingQr
                                ? 'Uploading...'
                                : 'Upload QR for ${selectedWallet.name}',
                          ),
                        ),
                      ],
                      if (canPrefillAmount) ...[
                        const SizedBox(height: 10),
                        SwitchListTile.adaptive(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            'Pre-fill ${wideFormatMinor(totalDueMinor, spec)} in QR',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                            ),
                          ),
                          subtitle: const Text(
                            'Dynamic QR Ph code with the exact total due',
                          ),
                          value: _prefillAmountInQr,
                          onChanged: (v) =>
                              setState(() => _prefillAmountInQr = v),
                        ),
                      ],
                      const SizedBox(height: 16),
                      TextField(
                        controller: _noteCtrl,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          labelText: 'Note on Receipt (optional)',
                          hintText: 'e.g. Thanks! Send screenshot once paid.',
                        ),
                      ),
                      if (openItems.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        HyperSectionLabel(
                          'INCLUDED SPLITS (${includedItems.length}/${openItems.length})',
                        ),
                        for (final item in openItems)
                          CheckboxListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            value: activeSelection.contains(item.postingUuid),
                            onChanged: (checked) {
                              final next = Set<String>.of(activeSelection);
                              if (checked == true) {
                                next.add(item.postingUuid);
                              } else {
                                next.remove(item.postingUuid);
                              }
                              setState(() => _selectedPostingUuids = next);
                            },
                            title: Text(
                              item.merchantName ??
                                  item.memo ??
                                  (item.isReceivable
                                      ? 'Shared Split'
                                      : 'Offset'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(item.entryDate),
                            secondary: Text(
                              item.isReceivable
                                  ? wideFormatMinor(item.remainingMinor, spec)
                                  : '-${wideFormatMinor(item.remainingMinor, spec)}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
                const VerticalDivider(width: 1),
                // Right Live Preview
                Expanded(
                  flex: 6,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: RepaintBoundary(
                          key: _receiptKey,
                          child: CollectionReceiptCard(
                            personName: person.name,
                            lines: receiptLines,
                            totalDueMinor: totalDueMinor,
                            currencySpec: spec,
                            dateLabel: todayLabel,
                            receivingWallet: selectedWallet,
                            receivingProviderName:
                                selectedWallet?.providerUuid == null
                                    ? null
                                    : providerById[selectedWallet!.providerUuid]
                                        ?.name,
                            qrImageBase64: selectedQrImageBase64,
                            customNote: _noteCtrl.text,
                            appName: prefs.appDisplayName,
                            dynamicQrPayload: dynamicQrPayload,
                            amountPrefilledInQr: dynamicQrPayload != null,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Close'),
              ),
              const SizedBox(width: 10),
              FilledButton.icon(
                onPressed: (_sharing ||
                        (openItems.isNotEmpty && includedItems.isEmpty))
                    ? null
                    : () => _shareReceipt(
                          person: person,
                          totalMinor: totalDueMinor,
                          spec: spec,
                          wallet: selectedWallet,
                          qrImageBase64: selectedQrImageBase64,
                        ),
                icon: const Icon(Icons.share_rounded, size: 18),
                label: Text(
                  _sharing ? 'Exporting...' : 'Share / Save PNG',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
