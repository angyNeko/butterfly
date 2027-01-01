// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ledger/pay_credit_card_sheet.dart';
import '../receipts/compact_receipts_view.dart';
import '../shared/ui_helpers.dart';

/// Plain-English Notification Capture Setup & Pending Alerts Inbox (`auto` flavor).
class CompactNotificationsScreen extends ConsumerStatefulWidget {
  const CompactNotificationsScreen({super.key});

  @override
  ConsumerState<CompactNotificationsScreen> createState() =>
      _CompactNotificationsScreenState();
}

class _CompactNotificationsScreenState
    extends ConsumerState<CompactNotificationsScreen>
    with WidgetsBindingObserver {
  NotificationBridgeStatus _status = const NotificationBridgeStatus();
  bool _scanning = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshStatus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshStatus();
    }
  }

  Future<void> _refreshStatus() async {
    final bridge = ref.read(notificationCaptureBridgeProvider);
    final next = await bridge.getStatus();
    if (mounted) {
      setState(() => _status = next);
    }
  }

  Future<void> _scanStatusBar() async {
    if (_scanning) return;
    setState(() => _scanning = true);
    try {
      final bridge = ref.read(notificationCaptureBridgeProvider);
      final found = await bridge.scanStatusBarNow();
      await _refreshStatus();
      if (!mounted) return;
      final msg = found > 0
          ? 'Found $found new notification(s)'
          : 'No new notifications found in status bar';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pending = ref
            .watch(stagedEventsProvider(StagedEventStatus.pending))
            .asData
            ?.value ??
        const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final bridge = ref.read(notificationCaptureBridgeProvider);

    return Scaffold(
      body: HyperAmbientCanvas(
        child: RefreshIndicator(
          onRefresh: _scanStatusBar,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              HyperSliverAppBar(
                title: 'Captured Alerts',
                actions: [
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: HyperGlassIconButton(
                      icon: _scanning
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.radar_rounded, size: 22),
                      tooltip: 'Scan Status Bar',
                      onPressed: _scanStatusBar,
                    ),
                  ),
                ],
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
                sliver: SliverList.list(
                  children: [
                    const HyperSectionLabel('AUTO-CAPTURE SETUP'),
                    HyperGlassCard(
                      child: Column(
                        children: [
                          ListTile(
                            leading: Icon(
                              !_status.hasNotificationAccess
                                  ? Icons.notifications_off_outlined
                                  : _status.isListenerConnected
                                      ? Icons.verified_user_rounded
                                      : Icons.sync_problem_rounded,
                              color: !_status.hasNotificationAccess
                                  ? const Color(0xFFF97316)
                                  : _status.isListenerConnected
                                      ? const Color(0xFF10B981)
                                      : const Color(0xFFF59E0B),
                            ),
                            title: const Text('Notification Access'),
                            subtitle: Text(
                              !_status.hasNotificationAccess
                                  ? 'Tap to allow reading payment alerts'
                                  : _status.isListenerConnected
                                      ? 'Connected — listening for bank, e-wallet & SMS alerts'
                                      : 'Allowed (reconnecting…) — tap Scan or enable Always-On Capture',
                            ),
                            trailing: const Icon(Icons.open_in_new_rounded, size: 18),
                            onTap: () => bridge.openNotificationAccessSettings(),
                          ),
                          const Divider(height: 1),
                          SwitchListTile.adaptive(
                            secondary: const Icon(Icons.bolt_rounded),
                            title: const Text('Always-On Background Capture'),
                            subtitle: Text(
                              _status.isKeepAliveRunning
                                  ? 'Active in background'
                                  : 'Keeps alert listener awake on HyperOS / MIUI',
                            ),
                            value: _status.isKeepAliveEnabled,
                            onChanged: (enabled) async {
                              if (enabled && !_status.hasPostNotificationPermission) {
                                await bridge.requestPostNotificationPermission();
                              }
                              await bridge.setKeepAliveEnabled(enabled);
                              await _refreshStatus();
                            },
                          ),
                          if (!_status.isIgnoringBatteryOptimizations) ...[
                            const Divider(height: 1),
                            ListTile(
                              leading: const Icon(
                                Icons.battery_saver_rounded,
                                color: Color(0xFFF59E0B),
                              ),
                              title: const Text('Allow Unrestricted Battery'),
                              subtitle: const Text(
                                'Prevents Android from pausing alert capture',
                              ),
                              trailing: const Icon(Icons.chevron_right_rounded),
                              onTap: () =>
                                  bridge.requestIgnoreBatteryOptimizations(),
                            ),
                          ],
                          const Divider(height: 1),
                          ListTile(
                            leading: const Icon(
                              Icons.restart_alt_rounded,
                              color: Color(0xFF38BDF8),
                            ),
                            title: const Text('Background Autostart'),
                            subtitle: const Text(
                              'Recommended on HyperOS / MIUI so capture restarts after cleanup',
                            ),
                            trailing: const Icon(Icons.open_in_new_rounded, size: 18),
                            onTap: () => bridge.openAutostartSettings(),
                          ),
                          const Divider(height: 1),
                          Padding(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              children: [
                                Expanded(
                                  child: FilledButton.tonalIcon(
                                    onPressed: _scanning ? null : _scanStatusBar,
                                    icon: const Icon(Icons.radar_rounded, size: 18),
                                    label: const Text('Scan Status Bar'),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                OutlinedButton.icon(
                                  onPressed: () async {
                                    if (!_status.hasPostNotificationPermission) {
                                      await bridge
                                          .requestPostNotificationPermission();
                                    }
                                    final ok = await bridge.postTestNotification();
                                    if (!context.mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          ok
                                              ? 'Test alert sent! Pull down to scan if needed.'
                                              : 'Allow notification permission first.',
                                        ),
                                      ),
                                    );
                                  },
                                  icon: const Icon(Icons.science_outlined, size: 18),
                                  label: const Text('Test'),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    HyperSectionLabel('PENDING REVIEW (${pending.length})'),
                    if (pending.isEmpty)
                      HyperGlassCard(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          children: [
                            Icon(
                              Icons.mark_email_read_rounded,
                              size: 36,
                              color: theme.colorScheme.primary,
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'No Pending Alerts',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Pull down or tap Scan Status Bar to check for bank & e-wallet alerts.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      for (final ev in pending) ...[
                        _PendingAlertCard(
                          event: ev,
                          currencies: currencies,
                          onConfirm: () =>
                              showStagedEventConfirmSheet(context, ref, ev),
                          onIgnore: () async {
                            await bridge.ignoreStagedEvent(ev.uuid);
                          },
                          onQuickLogPendingPayslip: (match) async {
                            final depositUuid =
                                match.profile.depositAccountUuid;
                            final amountMinor = ev.parsedAmountMinor ?? 0;
                            if (depositUuid == null || amountMinor <= 0) {
                              if (context.mounted) {
                                await showStagedEventConfirmSheet(
                                  context,
                                  ref,
                                  ev,
                                );
                              }
                              return;
                            }
                            final entryUuid = await bridge.confirmStagedEvent(
                              event: ev,
                              paymentAccountUuid: depositUuid,
                              merchantName: match.profile.employerName,
                              isIncome: true,
                            );
                            await ref
                                .read(payslipRepositoryProvider)
                                .recordProvisionalSalary(
                                  paydayDate: match.paydayDate,
                                  depositAccountUuid: depositUuid,
                                  netPayMinor: amountMinor,
                                  currencyCode:
                                      (ev.parsedCurrency ?? 'PHP').toUpperCase(),
                                  periodLabel: match.suggestedPeriodLabel,
                                  employerName: match.profile.employerName,
                                  existingEntryUuid: entryUuid,
                                );
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Logged ${match.suggestedPeriodLabel} to Pending Payslips',
                                  ),
                                ),
                              );
                            }
                          },
                        ),
                        const SizedBox(height: 10),
                      ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Reusable bottom sheet for confirming a captured bank/e-wallet alert.
///
/// Supports:
/// - **Expense** / **Money In** (with auto-matched wallet & category)
/// - **Collection** (AR/AP settlement with auto-suggested person & rounding
///   adjustment so future reimbursements & friend payments stay 1-to-1)
/// - **Transfer** (strictly wallet-to-wallet `AccountNature.asset` movements;
///   credit card payments are excluded from transfers)
/// - **One-tap Link / Link & Sync** to existing posted receipts, collection
///   payments, expenses, or transfers to prevent duplicate logging.
Future<void> showStagedEventConfirmSheet(
  BuildContext context,
  WidgetRef ref,
  StagedEvent event,
) async {
  final bridge = ref.read(notificationCaptureBridgeProvider);
  final suggestion = await bridge.prepareStagedEventReview(event);
  if (!context.mounted) return;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _StagedEventConfirmSheet(
      event: event,
      suggestion: suggestion,
    ),
  );
}

class _StagedEventConfirmSheet extends ConsumerStatefulWidget {
  final StagedEvent event;
  final StagedEventReviewSuggestion suggestion;

  const _StagedEventConfirmSheet({
    required this.event,
    required this.suggestion,
  });

  @override
  ConsumerState<_StagedEventConfirmSheet> createState() =>
      _StagedEventConfirmSheetState();
}

class _StagedEventConfirmSheetState
    extends ConsumerState<_StagedEventConfirmSheet> {
  late StagedEventActionKind _mode = widget.suggestion.suggestedAction;
  late bool _collectionIsReceiving = widget.suggestion.collectionIsReceiving;
  late final TextEditingController _merchantCtrl = TextEditingController(
    text: (widget.suggestion.suggestedMerchantName?.trim().isNotEmpty ?? false)
        ? widget.suggestion.suggestedMerchantName!.trim()
        : widget.event.rawTitle,
  );
  final TextEditingController _fxRateCtrl = TextEditingController();
  final TextEditingController _fxConvertedCtrl = TextEditingController();
  final TextEditingController _cardRatePctCtrl = TextEditingController();
  final TextEditingController _cardFeeCtrl = TextEditingController();

  String? _selectedWallet;
  String? _selectedToWallet;
  String? _selectedCategory;
  String? _selectedInterestExpenseUuid;
  String? _selectedPersonUuid;
  String? _seededCardFeeKey;
  CreditDueSettlementCandidate? _selectedDue;
  bool _userTouchedDueSelection = false;
  bool _splitRemainingDue = true;
  String? _remainingDueDate;
  bool _cardRateOrFeeEdited = false;
  bool _updateCardDefaultRate = true;
  bool _closeFullBalanceWithRounding = true;
  bool _convertForeignCurrency = true;
  String? _seededFxPair;
  bool _userEditedFx = false;
  bool _fetchingFx = false;
  bool _autoFxAttempted = false;
  String? _fxStatusMessage;
  bool _initialized = false;
  bool _saving = false;
  bool? _logAsPendingPayslip;
  String? _error;

  @override
  void dispose() {
    _merchantCtrl.dispose();
    _fxRateCtrl.dispose();
    _fxConvertedCtrl.dispose();
    _cardRatePctCtrl.dispose();
    _cardFeeCtrl.dispose();
    super.dispose();
  }

  void _seedCardInterestFromCard({
    required LedgerAccount? card,
    required int grossMinor,
    required CurrencySpec spec,
    bool force = false,
  }) {
    final key = '${card?.uuid ?? ''}:$grossMinor';
    if (!force && _seededCardFeeKey == key) return;
    _seededCardFeeKey = key;
    _cardRateOrFeeEdited = false;
    final bps = card?.interestRateBps;
    if (bps != null && bps > 0 && grossMinor > 0) {
      _cardRatePctCtrl.text =
          CreditCardCycleCalculator.formatInterestRatePercent(bps);
      final split = CreditCardCycleCalculator.splitGrossPayment(
        grossMinor: grossMinor,
        rateBps: bps,
      );
      _cardFeeCtrl.text =
          split.feeMinor > 0 ? editableMajor(split.feeMinor, spec) : '';
    } else {
      _cardRatePctCtrl.text = '';
      _cardFeeCtrl.text = '';
    }
  }

  void _syncFxFieldsForPair({
    required String fromCcy,
    required String toCcy,
    required int sourceMinor,
    required CurrencySpec sourceSpec,
    required CurrencySpec targetSpec,
    required AppPreferences prefs,
    bool force = false,
  }) {
    final pair = CurrencyConverter.pairKey(fromCcy, toCcy);
    if (!force && _seededFxPair == pair) return;
    _seededFxPair = pair;
    _userEditedFx = false;
    final rate =
        CurrencyConverter.resolveRate(fromCcy, toCcy, prefs.fxRates) ?? 1.0;
    _fxRateCtrl.text = CurrencyConverter.formatRate(rate);
    final convertedMinor = CurrencyConverter.convertMinor(
      sourceMinor: sourceMinor,
      sourceSpec: sourceSpec,
      targetSpec: targetSpec,
      rate: rate,
    );
    _fxConvertedCtrl.text = editableMajor(convertedMinor, targetSpec);

    // Refresh live rates once in the background if stale (>12h) or never fetched.
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final updatedMs = prefs.fxRatesUpdatedEpochMs;
    final isStale =
        updatedMs == null || (nowMs - updatedMs) > 12 * 60 * 60 * 1000;
    if (!_autoFxAttempted && isStale) {
      _autoFxAttempted = true;
      Future.microtask(
        () => _refreshLiveFxRate(
          fromCcy: fromCcy,
          toCcy: toCcy,
          sourceMinor: sourceMinor,
          sourceSpec: sourceSpec,
          targetSpec: targetSpec,
          silent: true,
        ),
      );
    }
  }

  Future<void> _refreshLiveFxRate({
    required String fromCcy,
    required String toCcy,
    required int sourceMinor,
    required CurrencySpec sourceSpec,
    required CurrencySpec targetSpec,
    bool silent = false,
  }) async {
    if (_fetchingFx) return;
    if (mounted) {
      setState(() {
        _fetchingFx = true;
        if (!silent) _fxStatusMessage = null;
      });
    }
    try {
      final result = await ref
          .read(fxRateBridgeProvider)
          .fetchLatestRates(baseCurrency: toCcy);
      if (!mounted) return;
      if (result.success) {
        final rate = CurrencyConverter.resolveRate(
          fromCcy,
          toCcy,
          result.rates,
        );
        if (rate != null && (!silent || !_userEditedFx)) {
          _fxRateCtrl.text = CurrencyConverter.formatRate(rate);
          final convertedMinor = CurrencyConverter.convertMinor(
            sourceMinor: sourceMinor,
            sourceSpec: sourceSpec,
            targetSpec: targetSpec,
            rate: rate,
          );
          _fxConvertedCtrl.text = editableMajor(convertedMinor, targetSpec);
          _userEditedFx = false;
        }
        setState(() {
          _fxStatusMessage = 'Live rate updated (${result.source ?? 'FX'})';
        });
      } else if (!silent) {
        setState(() {
          _fxStatusMessage =
              result.error ?? 'Offline — enter rate or billed amount manually.';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _fetchingFx = false);
      }
    }
  }

  static String _matchKindLabel(EntryKind kind) => switch (kind) {
        EntryKind.receipt => 'Split Receipt',
        EntryKind.payment => 'Collection Payment',
        EntryKind.transfer => 'Wallet Transfer',
        EntryKind.income => 'Money In',
        EntryKind.refund => 'Refund',
        EntryKind.expense => 'Expense',
        _ => 'Entry',
      };

  static String _modeLabel(StagedEventActionKind mode) => switch (mode) {
        StagedEventActionKind.expense => 'Expense',
        StagedEventActionKind.income => 'Money In',
        StagedEventActionKind.refund => 'Refund',
        StagedEventActionKind.collection => 'Collection',
        StagedEventActionKind.transfer => 'Transfer',
        StagedEventActionKind.cardPayment => 'Pay Card',
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final people = ref.watch(peopleProvider).asData?.value ?? const [];
    final peopleBalances =
        ref.watch(peopleBalancesProvider).asData?.value ?? const [];
    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();
    final bridge = ref.read(notificationCaptureBridgeProvider);
    final payrollProfile = ref.watch(defaultPayrollProfileProvider);
    final allPayslips = ref.watch(payslipsProvider).asData?.value ?? const [];
    final paydayMatch = payrollProfile == null
        ? null
        : PayslipCalculator.matchPaydayAlert(
            event: widget.event,
            profile: payrollProfile,
            suggestedWalletUuid:
                _selectedWallet ?? widget.suggestion.suggestedWalletUuid,
            isLikelyIncome: _mode == StagedEventActionKind.income,
            existingPayslips: allPayslips,
          );
    final shouldLogAsPendingPayslip =
        _logAsPendingPayslip ?? (paydayMatch != null);

    final ccy = (widget.event.parsedCurrency ?? 'PHP').toUpperCase();
    final spec = resolveCurrencySpec(currencies, ccy);
    final alertAmount = widget.event.parsedAmountMinor ?? 0;

    final allWallets = accounts
        .where(
          (a) =>
              !a.isSystem &&
              !a.archived &&
              (a.nature == AccountNature.asset ||
                  a.nature == AccountNature.liability),
        )
        .toList();
    // Asset wallets (Cash / E-Wallet / Bank) vs Credit Cards / Liabilities.
    final assetWallets = allWallets
        .where((a) => a.nature == AccountNature.asset)
        .toList();
    final liabilityCards = allWallets
        .where((a) => a.nature == AccountNature.liability)
        .toList();
    final expenses = accounts
        .where(
          (a) =>
              !a.isSystem &&
              !a.archived &&
              a.nature == AccountNature.expense &&
              a.taxTag == TaxTag.none &&
              a.code != SystemAccountCodes.roundingVariance,
        )
        .toList();
    final incomes = accounts
        .where(
          (a) =>
              !a.isSystem &&
              !a.archived &&
              a.nature == AccountNature.income,
        )
        .toList();
    final activePeople =
        people.where((p) => !p.isSelf && !p.archived).toList();
    final balByPerson = {
      for (final b in peopleBalances) b.person.uuid: b.netMinor,
    };

    if (!_initialized && accounts.isNotEmpty) {
      _initialized = true;
      _selectedWallet =
          allWallets.any((w) => w.uuid == widget.suggestion.suggestedWalletUuid)
              ? widget.suggestion.suggestedWalletUuid
              : allWallets.firstOrNull?.uuid;
      if (_mode == StagedEventActionKind.cardPayment) {
        _selectedToWallet = liabilityCards
                .any((c) => c.uuid == widget.suggestion.suggestedToWalletUuid)
            ? widget.suggestion.suggestedToWalletUuid
            : liabilityCards.firstOrNull?.uuid;
      } else {
        _selectedToWallet = assetWallets
                .any((w) => w.uuid == widget.suggestion.suggestedToWalletUuid)
            ? widget.suggestion.suggestedToWalletUuid
            : assetWallets
                .where((w) => w.uuid != _selectedWallet)
                .firstOrNull
                ?.uuid;
      }
      _selectedCategory = expenses.any(
              (c) => c.uuid == widget.suggestion.suggestedCategoryUuid)
          ? widget.suggestion.suggestedCategoryUuid
          : (_mode == StagedEventActionKind.income
              ? incomes.firstOrNull?.uuid
              : expenses.firstOrNull?.uuid);
      _selectedPersonUuid = activePeople
              .any((p) => p.uuid == widget.suggestion.suggestedPersonUuid)
          ? widget.suggestion.suggestedPersonUuid
          : activePeople.firstOrNull?.uuid;
    }

    // Keep mode-specific selections valid as the user switches modes.
    final activeCats =
        _mode == StagedEventActionKind.income ? incomes : expenses;
    if (!activeCats.any((c) => c.uuid == _selectedCategory)) {
      _selectedCategory = activeCats.firstOrNull?.uuid;
    }
    final activeWallets = (_mode == StagedEventActionKind.transfer ||
            _mode == StagedEventActionKind.cardPayment)
        ? assetWallets
        : allWallets;
    if (!activeWallets.any((w) => w.uuid == _selectedWallet)) {
      _selectedWallet = activeWallets.firstOrNull?.uuid;
    }
    if (_mode == StagedEventActionKind.transfer &&
        (_selectedToWallet == null ||
            _selectedToWallet == _selectedWallet ||
            !assetWallets.any((w) => w.uuid == _selectedToWallet))) {
      _selectedToWallet = assetWallets
          .where((w) => w.uuid != _selectedWallet)
          .firstOrNull
          ?.uuid;
    } else if (_mode == StagedEventActionKind.cardPayment &&
        (_selectedToWallet == null ||
            !liabilityCards.any((c) => c.uuid == _selectedToWallet))) {
      _selectedToWallet = liabilityCards.firstOrNull?.uuid;
    }

    // Detect foreign-currency alert vs selected wallet's ledger currency
    // (e.g. USD 5.00 alert on a PHP card like Maya Landers).
    final selectedWalletAccount = allWallets
        .where((w) => w.uuid == _selectedWallet)
        .firstOrNull;
    final walletCcy =
        (selectedWalletAccount?.currencyCode ?? prefs.activeCurrencyCode)
            .toUpperCase();
    final walletSpec = resolveCurrencySpec(currencies, walletCcy);
    final hasCurrencyMismatch = alertAmount > 0 && ccy != walletCcy;
    if (hasCurrencyMismatch) {
      _syncFxFieldsForPair(
        fromCcy: ccy,
        toCcy: walletCcy,
        sourceMinor: alertAmount,
        sourceSpec: spec,
        targetSpec: walletSpec,
        prefs: prefs,
      );
    }
    final convertedMinorPreview = hasCurrencyMismatch && _convertForeignCurrency
        ? parseMinorInput(_fxConvertedCtrl.text, walletSpec)
        : null;
    final effectiveAmountForCalc =
        (hasCurrencyMismatch && _convertForeignCurrency && convertedMinorPreview != null)
            ? convertedMinorPreview
            : alertAmount;
    final effectiveSpecForCalc =
        (hasCurrencyMismatch && _convertForeignCurrency) ? walletSpec : spec;

    final selectedCardForPayment = _mode == StagedEventActionKind.cardPayment
        ? liabilityCards.where((c) => c.uuid == _selectedToWallet).firstOrNull
        : null;
    if (_mode == StagedEventActionKind.cardPayment &&
        selectedCardForPayment != null) {
      _seedCardInterestFromCard(
        card: selectedCardForPayment,
        grossMinor: effectiveAmountForCalc,
        spec: effectiveSpecForCalc,
      );
    }
    if (!expenses.any((e) => e.uuid == _selectedInterestExpenseUuid)) {
      _selectedInterestExpenseUuid = pickDefaultInterestExpenseUuid(expenses);
    }
    final cardFeeMinor = _mode == StagedEventActionKind.cardPayment
        ? (parseMinorInput(_cardFeeCtrl.text, effectiveSpecForCalc) ?? 0)
        : 0;
    final cardPrincipalMinor =
        (effectiveAmountForCalc - cardFeeMinor).clamp(0, effectiveAmountForCalc);
    final parsedCardRateBps = CreditCardCycleCalculator.parseInterestRateBps(
      _cardRatePctCtrl.text,
    );
    final normalizedCardRateBps =
        (parsedCardRateBps != null && parsedCardRateBps > 0)
            ? parsedCardRateBps
            : null;
    final cardRateChanged = _mode == StagedEventActionKind.cardPayment &&
        selectedCardForPayment != null &&
        _cardRateOrFeeEdited &&
        normalizedCardRateBps != selectedCardForPayment.interestRateBps;

    // Compute automatic rounding adjustment for Collection mode when the alert
    // is within ±₱5.00 of the selected person's open balance in the same direction.
    final selectedPersonBal =
        _selectedPersonUuid != null ? (balByPerson[_selectedPersonUuid!] ?? 0) : 0;
    final personOpenInDirection = _collectionIsReceiving
        ? (selectedPersonBal > 0 ? selectedPersonBal : 0)
        : (selectedPersonBal < 0 ? -selectedPersonBal : 0);
    final autoRoundingDiff =
        personOpenInDirection > 0 && effectiveAmountForCalc > 0
            ? (personOpenInDirection - effectiveAmountForCalc)
            : 0;
    final canAutoRound = autoRoundingDiff != 0 &&
        autoRoundingDiff.abs() <= 500 &&
        (effectiveAmountForCalc + autoRoundingDiff) > 0;

    final matches = widget.suggestion.existingEntryMatches;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        18,
        8,
        18,
        MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const HyperSheetHandle(),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Review Captured Alert',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                ),
                if (alertAmount > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      hasCurrencyMismatch &&
                              _convertForeignCurrency &&
                              convertedMinorPreview != null
                          ? '${formatMinor(alertAmount, spec)} → ${formatMinor(convertedMinorPreview, walletSpec)}'
                          : formatMinor(alertAmount, spec),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.onPrimaryContainer,
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              widget.event.rawBody,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),

            // 0. Foreign Currency Conversion Card (when alert currency != wallet currency)
            if (hasCurrencyMismatch) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF59E0B).withValues(alpha: 0.11),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: const Color(0xFFF59E0B).withValues(alpha: 0.35),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.currency_exchange_rounded,
                          size: 18,
                          color: Color(0xFFF59E0B),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Convert $ccy → $walletCcy',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Refresh Live FX Rate',
                          visualDensity: VisualDensity.compact,
                          onPressed: _fetchingFx
                              ? null
                              : () => _refreshLiveFxRate(
                                    fromCcy: ccy,
                                    toCcy: walletCcy,
                                    sourceMinor: alertAmount,
                                    sourceSpec: spec,
                                    targetSpec: walletSpec,
                                  ),
                          icon: _fetchingFx
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.refresh_rounded, size: 18),
                        ),
                        Switch.adaptive(
                          value: _convertForeignCurrency,
                          onChanged: (v) =>
                              setState(() => _convertForeignCurrency = v),
                        ),
                      ],
                    ),
                    if (_convertForeignCurrency) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _fxRateCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              decoration: InputDecoration(
                                labelText: 'Rate (1 $ccy)',
                                prefixText: '${walletSpec.symbol} ',
                                isDense: true,
                              ),
                              onChanged: (val) {
                                _userEditedFx = true;
                                final parsedRate =
                                    CurrencyConverter.parseRate(val);
                                if (parsedRate != null) {
                                  final converted =
                                      CurrencyConverter.convertMinor(
                                    sourceMinor: alertAmount,
                                    sourceSpec: spec,
                                    targetSpec: walletSpec,
                                    rate: parsedRate,
                                  );
                                  _fxConvertedCtrl.text =
                                      editableMajor(converted, walletSpec);
                                }
                                setState(() {});
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: _fxConvertedCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              decoration: InputDecoration(
                                labelText: 'Billed ($walletCcy)',
                                prefixText: '${walletSpec.symbol} ',
                                isDense: true,
                              ),
                              onChanged: (val) {
                                _userEditedFx = true;
                                final billedMinor =
                                    parseMinorInput(val, walletSpec);
                                if (billedMinor != null && billedMinor > 0) {
                                  final imp = CurrencyConverter.impliedRate(
                                    sourceMinor: alertAmount,
                                    sourceSpec: spec,
                                    targetMinor: billedMinor,
                                    targetSpec: walletSpec,
                                  );
                                  if (imp != null) {
                                    _fxRateCtrl.text =
                                        CurrencyConverter.formatRate(imp);
                                  }
                                }
                                setState(() {});
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _fxStatusMessage ??
                            (CurrencyConverter.hasStoredRate(
                              ccy,
                              walletCcy,
                              prefs.fxRates,
                            )
                                ? 'Tip: Enter exact $walletCcy billed by your card if FX fees apply.'
                                : 'Offline default rate — tap refresh or enter exact $walletCcy billed.'),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ] else ...[
                      const SizedBox(height: 4),
                      Text(
                        'Warning: Posting in $ccy on a $walletCcy wallet excludes this charge from $walletCcy balances & reports.',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.error,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],

            // 1. Existing Entry / Duplicate Matches (Receipts, Collections, Expenses, Transfers)
            if (matches.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: const Color(0xFF10B981).withValues(alpha: 0.30),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(
                          Icons.link_rounded,
                          size: 16,
                          color: Color(0xFF10B981),
                        ),
                        SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Already logged? Link instead of duplicating',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF10B981),
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    for (final m in matches.take(3)) ...[
                      Builder(
                        builder: (_) {
                          final mSpec =
                              resolveCurrencySpec(currencies, m.currencyCode);
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${_matchKindLabel(m.kind)} · ${m.title}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                        ),
                                      ),
                                      Text(
                                        m.differenceMinor == 0
                                            ? '${m.date} · ${formatMinor(m.amountMinor, mSpec)} (exact)'
                                            : '${m.date} · ${formatMinor(m.amountMinor, mSpec)} (diff ${formatMinor(m.differenceMinor.abs(), mSpec)})',
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                          color: theme
                                              .colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                if (m.kind == EntryKind.payment &&
                                    m.differenceMinor != 0)
                                  FilledButton.tonal(
                                    onPressed: _saving
                                        ? null
                                        : () => _linkExisting(
                                              bridge,
                                              m,
                                              syncAmount: true,
                                            ),
                                    style: FilledButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    child: const Text('Link & Sync'),
                                  )
                                else
                                  FilledButton(
                                    onPressed: _saving
                                        ? null
                                        : () => _linkExisting(
                                              bridge,
                                              m,
                                              syncAmount: false,
                                            ),
                                    style: FilledButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    child: const Text('Link'),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _saving
                    ? null
                    : () => _pickExistingEntryToLink(
                          bridge: bridge,
                          currencies: currencies,
                          fallbackSpec: spec,
                        ),
                icon: const Icon(Icons.link_rounded, size: 17),
                label: const Text('Link to existing receipt or transaction…'),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ),

            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: TextStyle(
                  color: theme.colorScheme.error,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],

            // 2. Mode selector: Expense | Money In | Collection | Transfer
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final m in StagedEventActionKind.values) ...[
                    ChoiceChip(
                      label: Text(_modeLabel(m)),
                      selected: _mode == m,
                      onSelected: (_) => setState(() {
                        _mode = m;
                        _error = null;
                      }),
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),

            // 3. Mode-specific fields
            const SizedBox(height: 12),
            if (_mode == StagedEventActionKind.collection) ...[
              HyperSegmentedControl<bool>(
                selected: _collectionIsReceiving,
                segments: const [
                  HyperSegment(value: true, label: 'Collect (In)'),
                  HyperSegment(value: false, label: 'Pay Back (Out)'),
                ],
                onChanged: (v) => setState(() => _collectionIsReceiving = v),
              ),
              const SizedBox(height: 10),
              if (activePeople.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'No people added yet. Add someone in the People tab first.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                )
              else
                DropdownButtonFormField<String>(
                  initialValue: activePeople
                          .any((p) => p.uuid == _selectedPersonUuid)
                      ? _selectedPersonUuid
                      : null,
                  decoration: const InputDecoration(
                    labelText: 'Collection From / To',
                  ),
                  items: [
                    for (final p in activePeople)
                      DropdownMenuItem(
                        value: p.uuid,
                        child: Text(
                          () {
                            final b = balByPerson[p.uuid] ?? 0;
                            if (b > 0) {
                              return '${p.name} (owes ${formatMinor(b, spec)})';
                            }
                            if (b < 0) {
                              return '${p.name} (you owe ${formatMinor(-b, spec)})';
                            }
                            return p.name;
                          }(),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (v) => setState(() => _selectedPersonUuid = v),
                ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue:
                    allWallets.any((w) => w.uuid == _selectedWallet)
                        ? _selectedWallet
                        : null,
                decoration: InputDecoration(
                  labelText:
                      _collectionIsReceiving ? 'Deposit Into Wallet' : 'Paid From Wallet',
                ),
                items: [
                  for (final w in allWallets)
                    DropdownMenuItem(value: w.uuid, child: Text(w.name)),
                ],
                onChanged: (v) => setState(() => _selectedWallet = v),
              ),
              if (canAutoRound) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.secondaryContainer
                        .withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: SwitchListTile.adaptive(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: _closeFullBalanceWithRounding,
                    onChanged: (v) =>
                        setState(() => _closeFullBalanceWithRounding = v),
                    title: Text(
                      'Close full ${formatMinor(personOpenInDirection, effectiveSpecForCalc)} balance',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                    subtitle: Text(
                      autoRoundingDiff > 0
                          ? 'Absorbs ${formatMinor(autoRoundingDiff, effectiveSpecForCalc)} rounding difference'
                          : 'Absorbs ${formatMinor(-autoRoundingDiff, effectiveSpecForCalc)} rounded-up overpayment',
                      style: theme.textTheme.labelSmall,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: _merchantCtrl,
                decoration: const InputDecoration(labelText: 'Note'),
              ),
            ] else if (_mode == StagedEventActionKind.cardPayment) ...[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: const Color(0xFF10B981).withValues(alpha: 0.3),
                  ),
                ),
                child: Text(
                  'Lowers your card owed balance and increases remaining credit without double-counting expenses.',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: const Color(0xFF10B981),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              if (assetWallets.isEmpty || liabilityCards.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'Add at least one wallet/bank and one credit card to log a card payment.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                )
              else ...[
                DropdownButtonFormField<String>(
                  initialValue:
                      assetWallets.any((w) => w.uuid == _selectedWallet)
                          ? _selectedWallet
                          : null,
                  decoration: const InputDecoration(
                    labelText: 'Paid From Wallet / Bank',
                  ),
                  items: [
                    for (final w in assetWallets)
                      DropdownMenuItem(value: w.uuid, child: Text(w.name)),
                  ],
                  onChanged: (v) => setState(() => _selectedWallet = v),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue:
                      liabilityCards.any((c) => c.uuid == _selectedToWallet)
                          ? _selectedToWallet
                          : null,
                  decoration: const InputDecoration(
                    labelText: 'Credit Card Paid',
                  ),
                  items: [
                    for (final c in liabilityCards)
                      DropdownMenuItem(value: c.uuid, child: Text(c.name)),
                  ],
                  onChanged: (v) => setState(() {
                    _selectedToWallet = v;
                    _userTouchedDueSelection = false;
                    _selectedDue = null;
                    _remainingDueDate = null;
                    final nextCard =
                        liabilityCards.where((c) => c.uuid == v).firstOrNull;
                    _seedCardInterestFromCard(
                      card: nextCard,
                      grossMinor: effectiveAmountForCalc,
                      spec: effectiveSpecForCalc,
                      force: true,
                    );
                  }),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _cardRatePctCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        onChanged: (_) => setState(() {
                          _cardRateOrFeeEdited = true;
                          final bps =
                              CreditCardCycleCalculator.parseInterestRateBps(
                            _cardRatePctCtrl.text,
                          );
                          if (bps != null &&
                              bps > 0 &&
                              effectiveAmountForCalc > 0) {
                            final split =
                                CreditCardCycleCalculator.splitGrossPayment(
                              grossMinor: effectiveAmountForCalc,
                              rateBps: bps,
                            );
                            _cardFeeCtrl.text = split.feeMinor > 0
                                ? editableMajor(
                                    split.feeMinor,
                                    effectiveSpecForCalc,
                                  )
                                : '';
                          } else {
                            _cardFeeCtrl.text = '';
                          }
                          _error = null;
                        }),
                        decoration: const InputDecoration(
                          labelText: 'Interest / Fee %',
                          hintText: 'optional',
                          suffixText: '%',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _cardFeeCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        onChanged: (_) => setState(() {
                          _cardRateOrFeeEdited = true;
                          final fee = parseMinorInput(
                                _cardFeeCtrl.text,
                                effectiveSpecForCalc,
                              ) ??
                              0;
                          final principal = effectiveAmountForCalc - fee;
                          if (fee > 0 && principal > 0) {
                            final bps = CreditCardCycleCalculator
                                .impliedInterestRateBps(
                              principalMinor: principal,
                              feeMinor: fee,
                            );
                            _cardRatePctCtrl.text = bps != null && bps > 0
                                ? CreditCardCycleCalculator
                                    .formatInterestRatePercent(bps)
                                : '';
                          } else if (_cardFeeCtrl.text.trim().isEmpty ||
                              fee == 0) {
                            _cardRatePctCtrl.text = '';
                          }
                          _error = null;
                        }),
                        decoration: InputDecoration(
                          labelText:
                              'Interest / Fee (${effectiveSpecForCalc.code})',
                          prefixText: '${effectiveSpecForCalc.symbol} ',
                        ),
                      ),
                    ),
                  ],
                ),
                if (cardFeeMinor > 0 && effectiveAmountForCalc > 0) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Principal ${formatMinor(cardPrincipalMinor, effectiveSpecForCalc)} + Interest/Fee ${formatMinor(cardFeeMinor, effectiveSpecForCalc)}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: const Color(0xFFF59E0B),
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
                if (cardRateChanged) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.secondaryContainer
                          .withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: SwitchListTile.adaptive(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: _updateCardDefaultRate,
                      onChanged: (v) =>
                          setState(() => _updateCardDefaultRate = v),
                      title: Text(
                        normalizedCardRateBps != null
                            ? 'Update default rate on ${selectedCardForPayment.name} to ${CreditCardCycleCalculator.formatInterestRatePercent(normalizedCardRateBps)}%'
                            : 'Clear default rate on ${selectedCardForPayment.name}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ),
                ],
                if (cardFeeMinor > 0 && expenses.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: expenses
                            .any((e) => e.uuid == _selectedInterestExpenseUuid)
                        ? _selectedInterestExpenseUuid
                        : null,
                    decoration: const InputDecoration(
                      labelText: 'Interest / Fee Expense Category',
                    ),
                    items: [
                      for (final e in expenses)
                        DropdownMenuItem(value: e.uuid, child: Text(e.name)),
                    ],
                    onChanged: (v) =>
                        setState(() => _selectedInterestExpenseUuid = v),
                  ),
                ],
                if (selectedCardForPayment != null)
                  () {
                    final allAccs =
                        ref.watch(accountsProvider).asData?.value ?? const [];
                    final groups =
                        ref.watch(accountGroupsProvider).asData?.value ??
                            const [];
                    final schedules =
                        ref.watch(schedulesProvider).asData?.value ?? const [];
                    final occurrences = ref
                            .watch(allScheduleOccurrencesProvider)
                            .asData
                            ?.value ??
                        const [];
                    final groupById = {for (final g in groups) g.uuid: g};
                    final duesResult = CreditPaymentReconciler
                        .findCandidateDuesForLiability(
                      liability: selectedCardForPayment,
                      allAccounts: allAccs,
                      groupById: groupById,
                      schedules: schedules,
                      occurrences: occurrences,
                      paymentAmountMinor: effectiveAmountForCalc,
                    );
                    if (duesResult.candidates.isEmpty) {
                      return const SizedBox.shrink();
                    }
                    final effectiveSelected = _userTouchedDueSelection
                        ? duesResult.candidates
                            .where(
                              (c) =>
                                  c.selectionKey == _selectedDue?.selectionKey,
                            )
                            .firstOrNull
                        : duesResult.defaultSelected;
                    return Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: CreditDueSettlementSelector(
                        candidates: duesResult.candidates,
                        selected: effectiveSelected,
                        isRevolvingCreditCard: duesResult.isRevolvingCreditCard,
                        paymentAmountMinor: effectiveAmountForCalc,
                        spec: effectiveSpecForCalc,
                        splitRemaining: _splitRemainingDue,
                        remainingDueDate: _remainingDueDate,
                        onSelected: (cand) => setState(() {
                          _userTouchedDueSelection = true;
                          _selectedDue = cand;
                          _remainingDueDate = cand?.dueDate;
                        }),
                        onSplitRemainingChanged: (v) =>
                            setState(() => _splitRemainingDue = v),
                        onPickRemainingDueDate: effectiveSelected == null
                            ? null
                            : () async {
                                final base = parseIsoDate(
                                      _remainingDueDate ??
                                          effectiveSelected.dueDate,
                                    ) ??
                                    DateTime.now();
                                final picked = await showDatePicker(
                                  context: context,
                                  initialDate: base,
                                  firstDate: DateTime(2020),
                                  lastDate: DateTime(2040),
                                );
                                if (picked != null && mounted) {
                                  setState(
                                    () => _remainingDueDate =
                                        formatIsoDate(picked),
                                  );
                                }
                              },
                      ),
                    );
                  }(),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: _merchantCtrl,
                decoration: const InputDecoration(labelText: 'Note'),
              ),
            ] else if (_mode == StagedEventActionKind.transfer) ...[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'Wallet-to-wallet transfers only. Use "Pay Card" to pay a credit card.',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              if (assetWallets.length < 2)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'Add at least 2 asset wallets (Cash, E-Wallet, or Bank) to record a wallet transfer.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                )
              else ...[
                DropdownButtonFormField<String>(
                  initialValue:
                      assetWallets.any((w) => w.uuid == _selectedWallet)
                          ? _selectedWallet
                          : null,
                  decoration: const InputDecoration(labelText: 'From Wallet'),
                  items: [
                    for (final w in assetWallets)
                      DropdownMenuItem(value: w.uuid, child: Text(w.name)),
                  ],
                  onChanged: (v) => setState(() {
                    _selectedWallet = v;
                    if (_selectedToWallet == v) {
                      _selectedToWallet = assetWallets
                          .where((w) => w.uuid != v)
                          .firstOrNull
                          ?.uuid;
                    }
                  }),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue:
                      assetWallets.any((w) => w.uuid == _selectedToWallet) &&
                              _selectedToWallet != _selectedWallet
                          ? _selectedToWallet
                          : null,
                  decoration: const InputDecoration(labelText: 'To Wallet'),
                  items: [
                    for (final w in assetWallets)
                      if (w.uuid != _selectedWallet)
                        DropdownMenuItem(value: w.uuid, child: Text(w.name)),
                  ],
                  onChanged: (v) => setState(() => _selectedToWallet = v),
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: _merchantCtrl,
                decoration: const InputDecoration(labelText: 'Note'),
              ),
            ] else ...[
              if (_mode == StagedEventActionKind.refund) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF06B6D4).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: const Color(0xFF06B6D4).withValues(alpha: 0.3),
                    ),
                  ),
                  child: Text(
                    'Credits your wallet or card and offsets spending in the original category (supports partial refunds).',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: const Color(0xFF06B6D4),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              TextField(
                controller: _merchantCtrl,
                decoration: InputDecoration(
                  labelText: _mode == StagedEventActionKind.refund
                      ? 'Merchant or Refund Note'
                      : 'Store or Description',
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue:
                    allWallets.any((w) => w.uuid == _selectedWallet)
                        ? _selectedWallet
                        : null,
                decoration: InputDecoration(
                  labelText: _mode == StagedEventActionKind.refund
                      ? 'Refund To Wallet / Card'
                      : 'Wallet / Card',
                ),
                items: [
                  for (final w in allWallets)
                    DropdownMenuItem(value: w.uuid, child: Text(w.name)),
                ],
                onChanged: (v) => setState(() => _selectedWallet = v),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue:
                    activeCats.any((c) => c.uuid == _selectedCategory)
                        ? _selectedCategory
                        : null,
                decoration: InputDecoration(
                  labelText: switch (_mode) {
                    StagedEventActionKind.income => 'Income Type',
                    StagedEventActionKind.refund => 'Original Expense Category',
                    _ => 'Category',
                  },
                ),
                items: [
                  for (final c in activeCats)
                    DropdownMenuItem(value: c.uuid, child: Text(c.name)),
                ],
                onChanged: (v) => setState(() => _selectedCategory = v),
              ),
              if (_mode == StagedEventActionKind.income) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: (paydayMatch != null
                            ? const Color(0xFF10B981)
                            : const Color(0xFFF59E0B))
                        .withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: (paydayMatch != null
                              ? const Color(0xFF10B981)
                              : const Color(0xFFF59E0B))
                          .withValues(alpha: 0.3),
                    ),
                  ),
                  child: SwitchListTile.adaptive(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: shouldLogAsPendingPayslip,
                    onChanged: (v) =>
                        setState(() => _logAsPendingPayslip = v),
                    title: const Text(
                      'Log as Pending Payslip',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                    subtitle: Text(
                      paydayMatch != null
                          ? '${paydayMatch.reason} · Attach payslip when HR sends it'
                          : 'Track in Payslips queue to itemize later without double-counting',
                      style: theme.textTheme.labelSmall,
                    ),
                  ),
                ),
              ],
            ],

            if (paydayMatch != null &&
                _mode != StagedEventActionKind.income) ...[
              const SizedBox(height: 10),
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => setState(() {
                  _mode = StagedEventActionKind.income;
                  _logAsPendingPayslip = true;
                  if (payrollProfile?.depositAccountUuid != null &&
                      allWallets.any(
                        (w) => w.uuid == payrollProfile!.depositAccountUuid,
                      )) {
                    _selectedWallet = payrollProfile!.depositAccountUuid;
                  }
                  if (incomes.isNotEmpty) {
                    _selectedCategory = incomes.first.uuid;
                  }
                }),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: const Color(0xFF10B981).withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.payments_rounded,
                        size: 18,
                        color: Color(0xFF10B981),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${paydayMatch.reason} — Tap to log as Pending Payslip',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: const Color(0xFF10B981),
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],

            const SizedBox(height: 16),
            if (_mode == StagedEventActionKind.expense) ...[
              FilledButton.tonalIcon(
                onPressed: _saving
                    ? null
                    : () {
                        final nav = Navigator.of(context);
                        nav.pop();
                        nav.push(
                          MaterialPageRoute<void>(
                            builder: (_) => CompactReceiptDetailScreen(
                              linkStagedEventUuid: widget.event.uuid,
                            ),
                          ),
                        );
                      },
                icon: const Icon(Icons.call_split_rounded, size: 18),
                label: const Text('Split This Bill'),
              ),
              const SizedBox(height: 8),
            ],
            FilledButton.icon(
              onPressed: _saving
                  ? null
                  : () => _submit(
                        bridge,
                        roundingWriteOffMinor:
                            canAutoRound && _closeFullBalanceWithRounding
                                ? autoRoundingDiff
                                : 0,
                        convertCurrency: hasCurrencyMismatch &&
                            _convertForeignCurrency,
                        sourceAmountMinor: alertAmount,
                        sourceSpec: spec,
                        targetSpec: walletSpec,
                        cardPaymentInterestMinor: cardFeeMinor,
                        cardPaymentInterestAccountUuid:
                            cardFeeMinor > 0 ? _selectedInterestExpenseUuid : null,
                        cardToUpdateRate:
                            cardRateChanged && _updateCardDefaultRate
                                ? selectedCardForPayment
                                : null,
                        newCardRateBps: normalizedCardRateBps,
                        selectedCardForDueSettlement:
                            _mode == StagedEventActionKind.cardPayment
                                ? selectedCardForPayment
                                : null,
                        logAsPendingPayslip:
                            _mode == StagedEventActionKind.income &&
                                shouldLogAsPendingPayslip,
                        payrollProfile: payrollProfile,
                      ),
              icon: const Icon(Icons.check_rounded),
              label: Text(
                switch (_mode) {
                  StagedEventActionKind.collection => 'Save Collection',
                  StagedEventActionKind.transfer => 'Save Transfer',
                  StagedEventActionKind.cardPayment => 'Save Card Payment',
                  StagedEventActionKind.income => 'Save Money In',
                  StagedEventActionKind.refund => hasCurrencyMismatch &&
                          _convertForeignCurrency &&
                          convertedMinorPreview != null
                      ? 'Save Refund (${formatMinor(convertedMinorPreview, walletSpec)})'
                      : 'Save Refund',
                  StagedEventActionKind.expense => hasCurrencyMismatch &&
                          _convertForeignCurrency &&
                          convertedMinorPreview != null
                      ? 'Save ${formatMinor(convertedMinorPreview, walletSpec)}'
                      : 'Save to History',
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickExistingEntryToLink({
    required NotificationCaptureBridgeContract bridge,
    required List<CurrencyRecord> currencies,
    required CurrencySpec fallbackSpec,
  }) async {
    final ledger = ref.read(ledgerRepositoryProvider);
    final now = DateTime.now();
    final feed = (await ledger
            .watchActivityFeed(
              ActivityFilter(
                startDate: formatIsoDate(now.subtract(const Duration(days: 30))),
                endDate: formatIsoDate(now.add(const Duration(days: 2))),
              ),
            )
            .first)
        .where(
          (e) =>
              e.entry.status == EntryStatus.posted &&
              e.entry.reversedEntryUuid == null,
        )
        .toList();

    final alertAmount = widget.event.parsedAmountMinor ?? 0;
    // Prioritize Split Receipts first, then closest amount match.
    feed.sort((a, b) {
      final aRec = a.entry.kind == EntryKind.receipt ? 0 : 1;
      final bRec = b.entry.kind == EntryKind.receipt ? 0 : 1;
      if (aRec != bRec) return aRec.compareTo(bRec);
      if (alertAmount > 0) {
        final aDiff = (a.totalDebitMinor - alertAmount).abs();
        final bDiff = (b.totalDebitMinor - alertAmount).abs();
        final byAmt = aDiff.compareTo(bDiff);
        if (byAmt != 0) return byAmt;
      }
      return b.entry.date.compareTo(a.entry.date);
    });

    if (!mounted) return;
    final picked = await showModalBottomSheet<EntryWithDetails>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.65,
        maxChildSize: 0.92,
        builder: (_, ctrl) => ListView(
          controller: ctrl,
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
          children: [
            const HyperSheetHandle(),
            Text(
              'Link Alert to Existing Transaction',
              style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 4),
            Text(
              'Attach this notification to an existing split receipt or transaction without creating a duplicate.',
              style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                    color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 12),
            if (feed.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 18),
                child: Text(
                  'No recent posted transactions found in the last 30 days.',
                  style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                      ),
                ),
              )
            else
              for (final e in feed.take(40)) ...[
                Builder(
                  builder: (_) {
                    final eCcy =
                        e.postings.firstOrNull?.currencyCode ?? fallbackSpec.code;
                    final eSpec = resolveCurrencySpec(currencies, eCcy);
                    final kindColor = entryKindColor(e.entry.kind);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: HyperGlassCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        onTap: () => Navigator.pop(ctx, e),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 16,
                              backgroundColor: kindColor.withValues(alpha: 0.16),
                              foregroundColor: kindColor,
                              child: Icon(entryKindIcon(e.entry.kind), size: 16),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    e.entry.memo ??
                                        e.merchantName ??
                                        _matchKindLabel(e.entry.kind),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    '${_matchKindLabel(e.entry.kind)} · ${formatHumanDate(e.entry.date)}',
                                    style: Theme.of(ctx)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(
                                          color: Theme.of(ctx)
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              formatMinor(e.totalDebitMinor, eSpec),
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ],
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await bridge.confirmStagedEvent(
        event: widget.event,
        linkToExistingEntryUuid: picked.entry.uuid,
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _saving = false;
        });
      }
    }
  }

  Future<void> _linkExisting(
    NotificationCaptureBridgeContract bridge,
    StagedEventReceiptMatch match, {
    required bool syncAmount,
  }) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await bridge.confirmStagedEvent(
        event: widget.event,
        linkToExistingEntryUuid: match.entryUuid,
        syncMatchedEntryAmount: syncAmount,
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _saving = false;
        });
      }
    }
  }

  Future<void> _submit(
    NotificationCaptureBridgeContract bridge, {
    required int roundingWriteOffMinor,
    required bool convertCurrency,
    required int sourceAmountMinor,
    required CurrencySpec sourceSpec,
    required CurrencySpec targetSpec,
    int cardPaymentInterestMinor = 0,
    String? cardPaymentInterestAccountUuid,
    LedgerAccount? cardToUpdateRate,
    int? newCardRateBps,
    LedgerAccount? selectedCardForDueSettlement,
    bool logAsPendingPayslip = false,
    PayrollProfile? payrollProfile,
  }) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      int? overrideAmountMinor;
      String? overrideCurrencyCode;
      String? memo;
      final merchant = _merchantCtrl.text.trim();

      if (convertCurrency) {
        final convertedMinor =
            parseMinorInput(_fxConvertedCtrl.text, targetSpec);
        if (convertedMinor == null || convertedMinor <= 0) {
          throw StateError(
            'Enter a valid converted ${targetSpec.code} amount greater than 0.',
          );
        }
        overrideAmountMinor = convertedMinor;
        overrideCurrencyCode = targetSpec.code;
        final effectiveRate = CurrencyConverter.impliedRate(
              sourceMinor: sourceAmountMinor,
              sourceSpec: sourceSpec,
              targetMinor: convertedMinor,
              targetSpec: targetSpec,
            ) ??
            CurrencyConverter.parseRate(_fxRateCtrl.text) ??
            1.0;
        memo = CurrencyConverter.appendForeignNote(
          merchant.isEmpty ? widget.event.rawTitle : merchant,
          sourceMinor: sourceAmountMinor,
          sourceSpec: sourceSpec,
          rate: effectiveRate,
          targetSpec: targetSpec,
        );
      }

      if (_mode == StagedEventActionKind.cardPayment &&
          cardPaymentInterestMinor > 0) {
        final effectiveGross = overrideAmountMinor ?? sourceAmountMinor;
        if (cardPaymentInterestMinor >= effectiveGross) {
          throw StateError(
            'Interest / fee must be less than the total payment amount.',
          );
        }
        if (cardPaymentInterestAccountUuid == null) {
          throw StateError(
            'Select an expense category for the interest / fee portion.',
          );
        }
      }

      CreditDueSettlementSelection? dueSettlement;
      if (_mode == StagedEventActionKind.cardPayment &&
          selectedCardForDueSettlement != null) {
        final allAccs = ref.read(accountsProvider).asData?.value ?? const [];
        final groups =
            ref.read(accountGroupsProvider).asData?.value ?? const [];
        final schedules = ref.read(schedulesProvider).asData?.value ?? const [];
        final occurrences =
            ref.read(allScheduleOccurrencesProvider).asData?.value ?? const [];
        final groupById = {for (final g in groups) g.uuid: g};
        final duesResult = CreditPaymentReconciler.findCandidateDuesForLiability(
          liability: selectedCardForDueSettlement,
          allAccounts: allAccs,
          groupById: groupById,
          schedules: schedules,
          occurrences: occurrences,
          paymentAmountMinor: overrideAmountMinor ?? sourceAmountMinor,
        );
        final resolvedDue = _userTouchedDueSelection
            ? duesResult.candidates
                .where((c) => c.selectionKey == _selectedDue?.selectionKey)
                .firstOrNull
            : duesResult.defaultSelected;
        if (resolvedDue != null) {
          dueSettlement = CreditDueSettlementSelection(
            scheduleUuid: resolvedDue.scheduleUuid,
            occurrenceUuid: resolvedDue.occurrenceUuid,
            dueDate: resolvedDue.dueDate,
            splitRemaining: _splitRemainingDue,
            remainingDueDate: _remainingDueDate,
          );
        }
      }

      final createdEntryUuid = await bridge.confirmStagedEvent(
        event: widget.event,
        expenseOrIncomeAccountUuid: _selectedCategory,
        paymentAccountUuid: _selectedWallet,
        transferToAccountUuid: _selectedToWallet,
        merchantName: merchant,
        memo: memo,
        overrideAmountMinor: overrideAmountMinor,
        overrideCurrencyCode: overrideCurrencyCode,
        isIncome: _mode == StagedEventActionKind.income,
        isRefund: _mode == StagedEventActionKind.refund,
        isTransfer: _mode == StagedEventActionKind.transfer,
        isCardPayment: _mode == StagedEventActionKind.cardPayment,
        cardPaymentInterestMinor: cardPaymentInterestMinor,
        cardPaymentInterestAccountUuid: cardPaymentInterestAccountUuid,
        dueSettlement: dueSettlement,
        isCollection: _mode == StagedEventActionKind.collection,
        collectionIsReceiving: _collectionIsReceiving,
        collectionPersonUuid: _selectedPersonUuid,
        collectionRoundingWriteOffMinor: roundingWriteOffMinor,
      );
      if (logAsPendingPayslip &&
          _mode == StagedEventActionKind.income &&
          _selectedWallet != null) {
        final effectiveNet = overrideAmountMinor ?? sourceAmountMinor;
        final effectiveCcy = overrideCurrencyCode ?? sourceSpec.code;
        final dt = DateTime.fromMillisecondsSinceEpoch(widget.event.receivedAt)
            .toLocal();
        final paydayDate = formatIsoDate(dt);
        if (effectiveNet > 0) {
          await ref.read(payslipRepositoryProvider).recordProvisionalSalary(
                paydayDate: paydayDate,
                depositAccountUuid: _selectedWallet!,
                netPayMinor: effectiveNet,
                currencyCode: effectiveCcy,
                periodLabel: PayslipCalculator.suggestPeriodLabel(paydayDate),
                employerName: payrollProfile?.employerName ??
                    (merchant.isEmpty ? null : merchant),
                existingEntryUuid: createdEntryUuid,
              );
        }
      }
      if (cardToUpdateRate != null) {
        await ref.read(accountRepositoryProvider).upsert(
              cardToUpdateRate.copyWith(
                interestRateBps: newCardRateBps,
                clearInterestRateBps: newCardRateBps == null,
              ),
            );
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceFirst('Bad state: ', '');
          _saving = false;
        });
      }
    }
  }
}

class _PendingAlertCard extends ConsumerWidget {
  final StagedEvent event;
  final List<CurrencyRecord> currencies;
  final VoidCallback onConfirm;
  final VoidCallback onIgnore;
  final Future<void> Function(PaydayAlertMatch match)? onQuickLogPendingPayslip;

  const _PendingAlertCard({
    required this.event,
    required this.currencies,
    required this.onConfirm,
    required this.onIgnore,
    this.onQuickLogPendingPayslip,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();
    final profile = ref.watch(defaultPayrollProfileProvider);
    final allPayslips = ref.watch(payslipsProvider).asData?.value ?? const [];
    final paydayMatch = profile == null
        ? null
        : PayslipCalculator.matchPaydayAlert(
            event: event,
            profile: profile,
            existingPayslips: allPayslips,
          );
    final ccy = (event.parsedCurrency ?? 'PHP').toUpperCase();
    final spec = resolveCurrencySpec(currencies, ccy);
    final amountText = event.parsedAmountMinor != null
        ? Money(event.parsedAmountMinor!, spec.code).format(spec)
        : '—';

    String? approxLocalText;
    final activeCcy = prefs.activeCurrencyCode.toUpperCase();
    if (event.parsedAmountMinor != null &&
        event.parsedAmountMinor! > 0 &&
        ccy != activeCcy) {
      final rate = CurrencyConverter.resolveRate(ccy, activeCcy, prefs.fxRates);
      if (rate != null) {
        final localSpec = resolveCurrencySpec(currencies, activeCcy);
        final converted = CurrencyConverter.convertMinor(
          sourceMinor: event.parsedAmountMinor!,
          sourceSpec: spec,
          targetSpec: localSpec,
          rate: rate,
        );
        approxLocalText = '≈ ${formatMinor(converted, localSpec)}';
      }
    }

    return HyperGlassCard(
      tintColor: paydayMatch != null ? const Color(0xFF10B981) : null,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (paydayMatch != null) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFF10B981).withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.payments_rounded,
                    size: 14,
                    color: Color(0xFF10B981),
                  ),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      paydayMatch.reason,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: const Color(0xFF10B981),
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          Row(
            children: [
              Expanded(
                child: Text(
                  event.rawTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    amountText,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  if (approxLocalText != null)
                    Text(
                      approxLocalText,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: const Color(0xFFF59E0B),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            event.rawBody,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            runSpacing: 6,
            children: [
              TextButton(
                onPressed: onIgnore,
                child: const Text('Ignore'),
              ),
              if (paydayMatch != null && onQuickLogPendingPayslip != null)
                FilledButton.tonalIcon(
                  onPressed: () => onQuickLogPendingPayslip!(paydayMatch),
                  icon: const Icon(Icons.schedule_send_rounded, size: 16),
                  label: const Text('Log Pending Payslip'),
                ),
              FilledButton.tonal(
                onPressed: onConfirm,
                child: const Text('Review & Save'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
