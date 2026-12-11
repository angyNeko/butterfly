// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../manage/compact_wallet_qr_screen.dart';
import '../shared/ui_helpers.dart';

/// Opens the interactive Collection Receipt preview & share bottom sheet for
/// [personBalance].
///
/// Pre-selects the person's default receiving wallet (if set) while letting the
/// user override the wallet (and optionally save the new default), toggle which
/// unpaid splits to include, add a short note, and share the rendered PNG card
/// via the platform share sheet.
Future<void> showCollectionReceiptShareSheet(
  BuildContext context,
  WidgetRef ref, {
  required PersonBalance personBalance,
  OpenReceivablePosting? targetPosting,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _CollectionReceiptShareSheet(
      personUuid: personBalance.person.uuid,
      initialCurrencyCode: personBalance.currencyCode,
      targetPostingUuid: targetPosting?.postingUuid,
    ),
  );
}

class _CollectionReceiptShareSheet extends ConsumerStatefulWidget {
  final String personUuid;
  final String initialCurrencyCode;
  final String? targetPostingUuid;

  const _CollectionReceiptShareSheet({
    required this.personUuid,
    required this.initialCurrencyCode,
    this.targetPostingUuid,
  });

  @override
  ConsumerState<_CollectionReceiptShareSheet> createState() =>
      _CollectionReceiptShareSheetState();
}

class _CollectionReceiptShareSheetState
    extends ConsumerState<_CollectionReceiptShareSheet> {
  final GlobalKey _receiptKey = GlobalKey();
  final TextEditingController _noteCtrl = TextEditingController();

  String? _selectedWalletUuid;
  bool _walletInitialized = false;
  Set<String>? _selectedPostingUuids;
  bool _showItemSelector = false;
  bool _prefillAmountInQr = true;
  bool _sharing = false;
  bool _uploadingQr = false;
  bool _savingDefault = false;
  String? _error;

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _setAsDefaultWallet(Person person, String walletUuid) async {
    setState(() => _savingDefault = true);
    try {
      await ref.read(personRepositoryProvider).upsert(
            person.copyWith(defaultCollectionAccountUuid: walletUuid),
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Updated default wallet for ${person.name}')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Could not update default wallet: $e');
    } finally {
      if (mounted) setState(() => _savingDefault = false);
    }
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
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            emv != null
                ? 'Uploaded QR for ${wallet.name} (amount pre-fill enabled)'
                : 'Uploaded QR for ${wallet.name}',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Could not upload QR: $e');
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
      // Ensure any lazy QR image has finished loading into the widget tree and
      // is fully decoded & painted into the RepaintBoundary before snapshotting.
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
      final amountText = formatMinor(totalMinor > 0 ? totalMinor : 0, spec);
      final shareText = wallet != null
          ? 'Collection receipt for ${person.name}: $amountText via ${wallet.name}'
          : 'Collection receipt for ${person.name}: $amountText';

      await ref.read(mediaShareBridgeProvider).sharePngImage(
            pngBytes: pngBytes,
            fileName: 'collection_${slug.isEmpty ? 'receipt' : slug}_$dateStr.png',
            text: shareText,
            subject: 'Collection Receipt · ${person.name} ($amountText)',
          );
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Share failed: $e');
      }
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
      return const SizedBox(
        height: 200,
        child: Center(child: Text('Person not found.')),
      );
    }

    final currencyCode = bal?.currencyCode ?? widget.initialCurrencyCode;
    final spec = resolveCurrencySpec(currencies, currencyCode);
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

    // Initialize included postings selection once open items load.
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

    final isOverriddenFromDefault = selectedWallet != null &&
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

    final todayLabel = formatHumanDate(todayIsoDate()) == 'Today'
        ? (() {
            final now = DateTime.now();
            return '${shortMonthNames[now.month - 1]} ${now.day}, ${now.year}';
          })()
        : formatHumanDate(todayIsoDate());

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.90,
      maxChildSize: 0.96,
      minChildSize: 0.60,
      builder: (ctx, scrollCtrl) => Column(
        children: [
          const SizedBox(height: 4),
          const HyperSheetHandle(),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Share Collection Receipt',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        person.name,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Manage Wallet QRs',
                  icon: const Icon(Icons.qr_code_2_rounded),
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const CompactWalletQrScreen(),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              controller: scrollCtrl,
              padding: EdgeInsets.fromLTRB(
                18,
                4,
                18,
                MediaQuery.of(context).viewInsets.bottom + 18,
              ),
              children: [
                if (_error != null) ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.errorContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: theme.colorScheme.onErrorContainer,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],

                // Wallet selector (default + per-send override)
                Row(
                  children: [
                    const Expanded(
                      child: HyperSectionLabel('RECEIVING WALLET & QR'),
                    ),
                    if (isOverriddenFromDefault && !_savingDefault)
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        onPressed: () =>
                            _setAsDefaultWallet(person, selectedWallet.uuid),
                        icon: const Icon(Icons.star_outline_rounded, size: 16),
                        label: const Text(
                          'Set as default',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                  ],
                ),
                if (receivingWallets.isEmpty)
                  HyperGlassCard(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      'No receiving wallets found. Add one in Manage -> Wallets & Categories.',
                      style: theme.textTheme.bodySmall,
                    ),
                  )
                else
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final w in receivingWallets) ...[
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              selected: w.uuid == selectedWallet?.uuid,
                              avatar: Icon(
                                w.hasQrImage
                                    ? Icons.qr_code_2_rounded
                                    : Icons.account_balance_wallet_outlined,
                                size: 16,
                                color: w.hasQrImage
                                    ? const Color(0xFF10B981)
                                    : theme.colorScheme.onSurfaceVariant,
                              ),
                              label: Text(
                                w.uuid == person.defaultCollectionAccountUuid
                                    ? '${w.name} ★'
                                    : w.name,
                              ),
                              onSelected: (_) => setState(
                                () => _selectedWalletUuid = w.uuid,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                if (selectedWallet != null && !selectedWallet.hasQrImage) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF59E0B).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: const Color(0xFFF59E0B).withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.qr_code_2_rounded,
                          size: 18,
                          color: Color(0xFFD97706),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'No QR uploaded for ${selectedWallet.name} yet.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: _uploadingQr
                              ? null
                              : () => _quickUploadQr(selectedWallet),
                          child: Text(_uploadingQr ? 'Uploading...' : 'Upload QR'),
                        ),
                      ],
                    ),
                  ),
                ],

                if (canPrefillAmount) ...[
                  const SizedBox(height: 10),
                  HyperGlassCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 2,
                    ),
                    child: SwitchListTile.adaptive(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      secondary: const Icon(
                        Icons.qr_code_2_rounded,
                        size: 20,
                        color: Color(0xFF10B981),
                      ),
                      title: Text(
                        'Pre-fill ${formatMinor(totalDueMinor, spec)} in QR',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                        ),
                      ),
                      subtitle: Text(
                        'Dynamic QR Ph code with the exact total due',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      value: _prefillAmountInQr,
                      onChanged: (v) =>
                          setState(() => _prefillAmountInQr = v),
                    ),
                  ),
                ],

                // Optional split selection toggle
                if (openItems.length > 1) ...[
                  const SizedBox(height: 12),
                  HyperGlassCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    child: Column(
                      children: [
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.checklist_rounded, size: 18),
                          title: Text(
                            'Included Splits (${includedItems.length} of ${openItems.length})',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                            ),
                          ),
                          trailing: Icon(
                            _showItemSelector
                                ? Icons.expand_less_rounded
                                : Icons.expand_more_rounded,
                          ),
                          onTap: () => setState(
                            () => _showItemSelector = !_showItemSelector,
                          ),
                        ),
                        if (_showItemSelector) ...[
                          const Divider(height: 1),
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
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                              subtitle: Text(
                                item.entryDate,
                                style: theme.textTheme.labelSmall,
                              ),
                              secondary: Text(
                                item.isReceivable
                                    ? formatMinor(item.remainingMinor, spec)
                                    : '-${formatMinor(item.remainingMinor, spec)}',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: item.isReceivable
                                      ? null
                                      : const Color(0xFF10B981),
                                ),
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 12),
                TextField(
                  controller: _noteCtrl,
                  onChanged: (_) => setState(() {}),
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Note on Receipt (optional)',
                    hintText: 'e.g. Thanks! Send screenshot once sent.',
                    prefixIcon: Icon(Icons.edit_note_rounded),
                  ),
                ),

                const SizedBox(height: 16),
                const HyperSectionLabel('RECEIPT PREVIEW'),
                Center(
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
                        receivingProviderName: selectedWallet?.providerUuid ==
                                null
                            ? null
                            : providerById[selectedWallet!.providerUuid]?.name,
                        qrImageBase64: selectedQrImageBase64,
                        customNote: _noteCtrl.text,
                        appName: prefs.appDisplayName,
                        dynamicQrPayload: dynamicQrPayload,
                        amountPrefilledInQr: dynamicQrPayload != null,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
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
                icon: _sharing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.share_rounded),
                label: Text(
                  _sharing ? 'Preparing Receipt...' : 'Share Receipt Image',
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
