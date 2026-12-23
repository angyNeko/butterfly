// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../shared/ui_helpers.dart';

enum ManualEntryMode { expense, income, payslip, transfer, refund, opening }

/// Full Manual Entry composer supporting Expense (with tags), Cash In / Income,
/// Multi-line PH Payslip, Transfer / CC Payment, Refund, and Opening Balance.
///
/// When [replaceEntryUuid] is supplied, submitting atomically executes
/// `LedgerRepository.voidAndRepost` instead of creating an orphan entry.
Future<String?> showEntryComposerSheet(
  BuildContext context,
  WidgetRef ref, {
  ManualEntryMode initialMode = ManualEntryMode.expense,
  String? preselectedAccountUuid,
  String? replaceEntryUuid,
  EntryWithDetails? initialDetails,
  String? initialMemo,
  String? initialDate,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _EntryComposerSheet(
      initialMode: initialMode,
      preselectedAccountUuid: preselectedAccountUuid,
      replaceEntryUuid: replaceEntryUuid,
      initialDetails: initialDetails,
      initialMemo: initialMemo,
      initialDate: initialDate,
    ),
  );
}

class _EntryComposerSheet extends ConsumerStatefulWidget {
  final ManualEntryMode initialMode;
  final String? preselectedAccountUuid;
  final String? replaceEntryUuid;
  final EntryWithDetails? initialDetails;
  final String? initialMemo;
  final String? initialDate;

  const _EntryComposerSheet({
    required this.initialMode,
    this.preselectedAccountUuid,
    this.replaceEntryUuid,
    this.initialDetails,
    this.initialMemo,
    this.initialDate,
  });

  @override
  ConsumerState<_EntryComposerSheet> createState() =>
      _EntryComposerSheetState();
}

class _PayslipLineRow {
  String? accountUuid;
  final TextEditingController amountCtrl;
  _PayslipLineRow({this.accountUuid, String initial = ''})
      : amountCtrl = TextEditingController(text: initial);
  void dispose() => amountCtrl.dispose();
}

class _EntryComposerSheetState extends ConsumerState<_EntryComposerSheet> {
  late ManualEntryMode _mode = widget.initialMode;
  late String _date = widget.initialDate ?? todayIsoDate();
  late final TextEditingController _amountCtrl = TextEditingController();
  final TextEditingController _feeCtrl = TextEditingController();
  late final TextEditingController _memoCtrl =
      TextEditingController(text: widget.initialMemo ?? '');
  final TextEditingController _foreignAmountCtrl = TextEditingController();
  final TextEditingController _fxRateCtrl = TextEditingController();

  String? _paymentAccountUuid;
  String? _depositAccountUuid;
  String? _expenseAccountUuid;
  String? _feeAccountUuid;
  String? _incomeAccountUuid;
  String? _fromAccountUuid;
  String? _toAccountUuid;
  String? _openingAccountUuid;
  String? _merchantUuid;
  final Set<String> _selectedTagUuids = {};

  bool _useForeignCurrency = false;
  String _foreignCcyCode = 'USD';
  bool _userEditedFx = false;
  bool _fetchingFx = false;
  bool _autoFxAttempted = false;
  String? _fxStatusMessage;

  final List<_PayslipLineRow> _incomeLines = [];
  final List<_PayslipLineRow> _deductionLines = [];
  bool _initializedDefaults = false;
  String? _hydratedEntryUuid;
  String? _preservedExternalRef;
  bool _submitting = false;
  bool _submitted = false;
  String? _error;

  @override
  void dispose() {
    _amountCtrl.dispose();
    _feeCtrl.dispose();
    _memoCtrl.dispose();
    _foreignAmountCtrl.dispose();
    _fxRateCtrl.dispose();
    for (final r in _incomeLines) {
      r.dispose();
    }
    for (final r in _deductionLines) {
      r.dispose();
    }
    super.dispose();
  }

  void _recalculateFromForeign({
    required List<CurrencyRecord> currencies,
    required String targetCcyCode,
  }) {
    final sourceSpec = resolveCurrencySpec(currencies, _foreignCcyCode);
    final targetSpec = resolveCurrencySpec(currencies, targetCcyCode);
    final sourceMinor = parseMinorInput(_foreignAmountCtrl.text, sourceSpec);
    final rate = CurrencyConverter.parseRate(_fxRateCtrl.text);
    if (sourceMinor != null && sourceMinor > 0 && rate != null) {
      final converted = CurrencyConverter.convertMinor(
        sourceMinor: sourceMinor,
        sourceSpec: sourceSpec,
        targetSpec: targetSpec,
        rate: rate,
      );
      _amountCtrl.text = _formatEditableMinor(converted, targetSpec);
    }
  }

  Future<void> _refreshLiveFxRate({
    required List<CurrencyRecord> currencies,
    required String targetCcyCode,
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
          .fetchLatestRates(baseCurrency: targetCcyCode);
      if (!mounted) return;
      if (result.success) {
        final rate = CurrencyConverter.resolveRate(
          _foreignCcyCode,
          targetCcyCode,
          result.rates,
        );
        if (rate != null && (!silent || !_userEditedFx)) {
          _fxRateCtrl.text = CurrencyConverter.formatRate(rate);
          _recalculateFromForeign(
            currencies: currencies,
            targetCcyCode: targetCcyCode,
          );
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
      if (mounted) setState(() => _fetchingFx = false);
    }
  }

  static String _formatEditableMinor(int minor, CurrencySpec spec) =>
      editableMajor(minor, spec);

  void _initDefaults(
    List<LedgerAccount> accounts,
    List<LedgerTag> tags,
    List<CurrencyRecord> currencies,
    AppPreferences prefs,
    EntryWithDetails? existing,
  ) {
    if (accounts.isEmpty) return;

    final userAccounts = accounts.where((a) => !a.isSystem).toList();
    final byId = {for (final a in accounts) a.uuid: a};
    final liquid = userAccounts
        .where(
          (a) =>
              a.nature == AccountNature.asset ||
              a.nature == AccountNature.liability,
        )
        .toList();
    final assets =
        userAccounts.where((a) => a.nature == AccountNature.asset).toList();
    final expenses = userAccounts
        .where(
          (a) =>
              a.nature == AccountNature.expense && a.taxTag == TaxTag.none,
        )
        .toList();
    final incomes =
        userAccounts.where((a) => a.nature == AccountNature.income).toList();
    final taxAndStat = userAccounts
        .where(
          (a) =>
              a.taxTag == TaxTag.withholdingTax || a.taxTag == TaxTag.statutory,
        )
        .toList();

    if (!_initializedDefaults) {
      _initializedDefaults = true;
      final savedLastWallet = prefs.lastUsedPaymentAccountUuid;
      final rememberedWallet = savedLastWallet != null &&
              liquid.any((a) => a.uuid == savedLastWallet)
          ? savedLastWallet
          : null;
      final preselectedAsset = widget.preselectedAccountUuid != null &&
              assets.any((a) => a.uuid == widget.preselectedAccountUuid)
          ? widget.preselectedAccountUuid
          : null;
      final rememberedAsset = savedLastWallet != null &&
              assets.any((a) => a.uuid == savedLastWallet)
          ? savedLastWallet
          : null;
      _paymentAccountUuid = widget.preselectedAccountUuid ??
          rememberedWallet ??
          liquid.firstOrNull?.uuid;
      _depositAccountUuid =
          preselectedAsset ?? rememberedAsset ?? assets.firstOrNull?.uuid;
      _expenseAccountUuid = expenses.firstOrNull?.uuid;
      _feeAccountUuid = EntryActions.pickDefaultFeeExpenseUuid(expenses);
      _incomeAccountUuid = incomes
              .where((a) => a.taxTag == TaxTag.none)
              .firstOrNull
              ?.uuid ??
          incomes.firstOrNull?.uuid;
      _fromAccountUuid =
          widget.preselectedAccountUuid ?? liquid.firstOrNull?.uuid;
      _toAccountUuid =
          liquid.length > 1 ? liquid[1].uuid : liquid.firstOrNull?.uuid;
      _openingAccountUuid =
          widget.preselectedAccountUuid ?? liquid.firstOrNull?.uuid;

      if (incomes.isNotEmpty) {
        final gross = incomes
                .where((a) => a.taxTag == TaxTag.taxableIncome)
                .firstOrNull ??
            incomes.first;
        _incomeLines.add(_PayslipLineRow(accountUuid: gross.uuid));
        final deMinimis = incomes
            .where((a) => a.taxTag == TaxTag.nonTaxableIncome)
            .firstOrNull;
        if (deMinimis != null && deMinimis.uuid != gross.uuid) {
          _incomeLines.add(_PayslipLineRow(accountUuid: deMinimis.uuid));
        }
      }

      for (final acc in taxAndStat.take(4)) {
        _deductionLines.add(_PayslipLineRow(accountUuid: acc.uuid));
      }
    }

    // Hydrate ALL fields from the existing entry when editing & replacing so
    // changing a single field (e.g. expense category) never requires re-typing.
    if (existing != null && _hydratedEntryUuid != existing.entry.uuid) {
      _hydratedEntryUuid = existing.entry.uuid;
      _preservedExternalRef =
          widget.replaceEntryUuid != null ? existing.entry.externalRef : null;
      _date = widget.initialDate ?? existing.entry.date;
      _memoCtrl.text = widget.initialMemo ?? existing.entry.memo ?? '';
      _merchantUuid = existing.entry.merchantUuid;
      _selectedTagUuids.clear();

      final ccy =
          (existing.postings.firstOrNull?.currencyCode ?? 'PHP').toUpperCase();
      final spec = resolveCurrencySpec(currencies, ccy);

      void maybeHydrateForeignMismatch(int existingMinor, String? walletUuid) {
        final walletCcy =
            (byId[walletUuid]?.currencyCode ?? prefs.activeCurrencyCode)
                .toUpperCase();
        if (existingMinor > 0 && ccy != walletCcy) {
          final walletSpec = resolveCurrencySpec(currencies, walletCcy);
          final rate =
              CurrencyConverter.resolveRate(ccy, walletCcy, prefs.fxRates) ??
                  1.0;
          final converted = CurrencyConverter.convertMinor(
            sourceMinor: existingMinor,
            sourceSpec: spec,
            targetSpec: walletSpec,
            rate: rate,
          );
          _useForeignCurrency = true;
          _foreignCcyCode = ccy;
          _foreignAmountCtrl.text = _formatEditableMinor(existingMinor, spec);
          _fxRateCtrl.text = CurrencyConverter.formatRate(rate);
          _amountCtrl.text = _formatEditableMinor(converted, walletSpec);
          _userEditedFx = false;
          final nowMs = DateTime.now().millisecondsSinceEpoch;
          final updatedMs = prefs.fxRatesUpdatedEpochMs;
          if (!_autoFxAttempted &&
              (updatedMs == null || (nowMs - updatedMs) > 12 * 60 * 60 * 1000)) {
            _autoFxAttempted = true;
            Future.microtask(
              () => _refreshLiveFxRate(
                currencies: currencies,
                targetCcyCode: walletCcy,
                silent: true,
              ),
            );
          }
        }
      }

      switch (_mode) {
        case ManualEntryMode.expense:
          final expPostings = existing.postings
              .where(
                (p) =>
                    p.debitMinor > 0 &&
                    byId[p.accountUuid]?.nature == AccountNature.expense,
              )
              .toList();
          final expPosting = expPostings.firstOrNull ??
              existing.postings.where((p) => p.debitMinor > 0).firstOrNull;
          final feePosting = expPostings.length >= 2 ? expPostings[1] : null;
          final payPosting = existing.postings
                  .where(
                    (p) =>
                        p.creditMinor > 0 &&
                        (byId[p.accountUuid]?.nature == AccountNature.asset ||
                            byId[p.accountUuid]?.nature ==
                                AccountNature.liability),
                  )
                  .firstOrNull ??
              existing.postings.where((p) => p.creditMinor > 0).firstOrNull;
          var existingMinor = 0;
          if (expPosting != null) {
            _expenseAccountUuid = expPosting.accountUuid;
            existingMinor = expPosting.debitMinor;
            _amountCtrl.text = _formatEditableMinor(existingMinor, spec);
          } else if (payPosting != null) {
            existingMinor = payPosting.creditMinor;
            _amountCtrl.text = _formatEditableMinor(existingMinor, spec);
          }
          if (feePosting != null) {
            _feeAccountUuid = feePosting.accountUuid;
            _feeCtrl.text = _formatEditableMinor(feePosting.debitMinor, spec);
          }
          if (payPosting != null) {
            _paymentAccountUuid = payPosting.accountUuid;
          }
          for (final p in existing.postings) {
            _selectedTagUuids.addAll(p.tagUuids);
          }
          maybeHydrateForeignMismatch(existingMinor, _paymentAccountUuid);

        case ManualEntryMode.income:
          final depositPosting = existing.postings
                  .where(
                    (p) =>
                        p.debitMinor > 0 &&
                        byId[p.accountUuid]?.nature == AccountNature.asset,
                  )
                  .firstOrNull ??
              existing.postings.where((p) => p.debitMinor > 0).firstOrNull;
          final incPosting = existing.postings
                  .where(
                    (p) =>
                        p.creditMinor > 0 &&
                        byId[p.accountUuid]?.nature == AccountNature.income,
                  )
                  .firstOrNull ??
              existing.postings.where((p) => p.creditMinor > 0).firstOrNull;
          var existingMinor = 0;
          if (depositPosting != null) {
            _depositAccountUuid = depositPosting.accountUuid;
            existingMinor = depositPosting.debitMinor;
            _amountCtrl.text = _formatEditableMinor(existingMinor, spec);
          } else if (incPosting != null) {
            existingMinor = incPosting.creditMinor;
            _amountCtrl.text = _formatEditableMinor(existingMinor, spec);
          }
          if (incPosting != null) {
            _incomeAccountUuid = incPosting.accountUuid;
          }
          for (final p in existing.postings) {
            _selectedTagUuids.addAll(p.tagUuids);
          }
          maybeHydrateForeignMismatch(existingMinor, _depositAccountUuid);

        case ManualEntryMode.refund:
          var existingMinor = 0;
          if (existing.entry.kind == EntryKind.refund) {
            final payPosting = existing.postings
                    .where(
                      (p) =>
                          p.debitMinor > 0 &&
                          (byId[p.accountUuid]?.nature == AccountNature.asset ||
                              byId[p.accountUuid]?.nature ==
                                  AccountNature.liability),
                    )
                    .firstOrNull ??
                existing.postings.where((p) => p.debitMinor > 0).firstOrNull;
            final expPosting = existing.postings
                    .where(
                      (p) =>
                          p.creditMinor > 0 &&
                          byId[p.accountUuid]?.nature == AccountNature.expense,
                    )
                    .firstOrNull ??
                existing.postings.where((p) => p.creditMinor > 0).firstOrNull;
            if (payPosting != null) {
              _paymentAccountUuid = payPosting.accountUuid;
              existingMinor = payPosting.debitMinor;
              _amountCtrl.text = _formatEditableMinor(existingMinor, spec);
            }
            if (expPosting != null) {
              _expenseAccountUuid = expPosting.accountUuid;
            }
            for (final p in existing.postings) {
              _selectedTagUuids.addAll(p.tagUuids);
            }
          } else {
            // Hydrating a new refund pre-filled from an original Expense or
            // Split Receipt: original wallet was credited, expense was debited.
            final payPosting = existing.postings
                .where(
                  (p) =>
                      p.creditMinor > 0 &&
                      byId[p.accountUuid]?.isSystem != true &&
                      (byId[p.accountUuid]?.nature == AccountNature.asset ||
                          byId[p.accountUuid]?.nature ==
                              AccountNature.liability),
                )
                .firstOrNull;
            final expPostings = existing.postings
                .where(
                  (p) =>
                      p.debitMinor > 0 &&
                      byId[p.accountUuid]?.isSystem != true &&
                      byId[p.accountUuid]?.nature == AccountNature.expense &&
                      byId[p.accountUuid]?.taxTag == TaxTag.none,
                )
                .toList();
            final primaryExp = expPostings.isEmpty
                ? null
                : expPostings.reduce(
                    (a, b) => a.debitMinor >= b.debitMinor ? a : b,
                  );
            if (payPosting != null) {
              _paymentAccountUuid = payPosting.accountUuid;
            }
            if (primaryExp != null) {
              _expenseAccountUuid = primaryExp.accountUuid;
              existingMinor = existing.entry.kind == EntryKind.receipt
                  ? expPostings.fold<int>(0, (s, p) => s + p.debitMinor)
                  : primaryExp.debitMinor;
              _amountCtrl.text = _formatEditableMinor(existingMinor, spec);
              for (final p in expPostings) {
                _selectedTagUuids.addAll(p.tagUuids);
              }
            } else if (payPosting != null) {
              existingMinor = payPosting.creditMinor;
              _amountCtrl.text = _formatEditableMinor(existingMinor, spec);
            }
          }
          maybeHydrateForeignMismatch(existingMinor, _paymentAccountUuid);

        case ManualEntryMode.transfer:
          final toPosting = existing.postings
                  .where(
                    (p) =>
                        p.debitMinor > 0 &&
                        (byId[p.accountUuid]?.nature == AccountNature.asset ||
                            byId[p.accountUuid]?.nature ==
                                AccountNature.liability),
                  )
                  .firstOrNull ??
              existing.postings.where((p) => p.debitMinor > 0).firstOrNull;
          final feePosting = existing.postings
              .where(
                (p) =>
                    p.debitMinor > 0 &&
                    byId[p.accountUuid]?.nature == AccountNature.expense,
              )
              .firstOrNull;
          final fromPosting =
              existing.postings.where((p) => p.creditMinor > 0).firstOrNull;
          var existingMinor = 0;
          if (fromPosting != null) {
            _fromAccountUuid = fromPosting.accountUuid;
          }
          if (toPosting != null) {
            _toAccountUuid = toPosting.accountUuid;
            existingMinor = toPosting.debitMinor;
            _amountCtrl.text = _formatEditableMinor(existingMinor, spec);
          } else if (fromPosting != null) {
            existingMinor = fromPosting.creditMinor;
            _amountCtrl.text = _formatEditableMinor(existingMinor, spec);
          }
          if (feePosting != null) {
            _feeAccountUuid = feePosting.accountUuid;
            _feeCtrl.text = _formatEditableMinor(feePosting.debitMinor, spec);
          }
          maybeHydrateForeignMismatch(existingMinor, _fromAccountUuid);

        case ManualEntryMode.opening:
          final targetPosting = existing.postings
              .where((p) => byId[p.accountUuid]?.isSystem == false)
              .firstOrNull;
          if (targetPosting != null) {
            final acc = byId[targetPosting.accountUuid];
            _openingAccountUuid = targetPosting.accountUuid;
            final absMinor = targetPosting.amountMinor;
            final isPositive = acc == null
                ? true
                : (acc.nature.isDebitNormal
                    ? targetPosting.debitMinor > 0
                    : targetPosting.creditMinor > 0);
            _amountCtrl.text = _formatEditableMinor(
              isPositive ? absMinor : -absMinor,
              spec,
            );
          }

        case ManualEntryMode.payslip:
          final depositPosting = existing.postings
              .where(
                (p) =>
                    p.debitMinor > 0 &&
                    (byId[p.accountUuid]?.nature == AccountNature.asset ||
                        byId[p.accountUuid]?.nature == AccountNature.liability),
              )
              .firstOrNull;
          if (depositPosting != null) {
            _depositAccountUuid = depositPosting.accountUuid;
          }
          final incomePostings = existing.postings
              .where(
                (p) =>
                    p.creditMinor > 0 &&
                    byId[p.accountUuid]?.nature == AccountNature.income,
              )
              .toList();
          if (incomePostings.isNotEmpty) {
            for (final r in _incomeLines) {
              r.dispose();
            }
            _incomeLines
              ..clear()
              ..addAll(
                incomePostings.map(
                  (p) => _PayslipLineRow(
                    accountUuid: p.accountUuid,
                    initial: _formatEditableMinor(p.creditMinor, spec),
                  ),
                ),
              );
          }
          final deductionPostings = existing.postings
              .where(
                (p) =>
                    p.debitMinor > 0 &&
                    byId[p.accountUuid]?.nature == AccountNature.expense,
              )
              .toList();
          if (deductionPostings.isNotEmpty) {
            for (final r in _deductionLines) {
              r.dispose();
            }
            _deductionLines
              ..clear()
              ..addAll(
                deductionPostings.map(
                  (p) => _PayslipLineRow(
                    accountUuid: p.accountUuid,
                    initial: _formatEditableMinor(p.debitMinor, spec),
                  ),
                ),
              );
          }
          for (final p in existing.postings) {
            _selectedTagUuids.addAll(p.tagUuids);
          }
      }
    }
  }

  int _sumLines(List<_PayslipLineRow> rows, CurrencySpec spec) {
    var total = 0;
    for (final row in rows) {
      final v = parseMinorInput(row.amountCtrl.text, spec);
      if (v != null && v > 0) total += v;
    }
    return total;
  }

  Future<void> _submit(
    List<LedgerAccount> accounts,
    List<CurrencyRecord> currencies,
    List<LedgerTag> tags,
    String defaultCurrency,
  ) async {
    setState(() {
      _error = null;
      _submitting = true;
    });

    final kind = switch (_mode) {
      ManualEntryMode.expense => ManualEntryKind.expense,
      ManualEntryMode.income => ManualEntryKind.income,
      ManualEntryMode.payslip => ManualEntryKind.payslip,
      ManualEntryMode.transfer => ManualEntryKind.transfer,
      ManualEntryMode.refund => ManualEntryKind.refund,
      ManualEntryMode.opening => ManualEntryKind.opening,
    };

    final effectivePaymentAccountUuid =
        (_mode == ManualEntryMode.income || _mode == ManualEntryMode.payslip)
            ? _depositAccountUuid
            : _paymentAccountUuid;

    final result = await ref.read(entryActionsProvider).submitManualEntry(
          ManualEntrySubmission(
            kind: kind,
            date: _date,
            replaceEntryUuid: widget.replaceEntryUuid,
            preservedExternalRef: _preservedExternalRef,
            memo: _memoCtrl.text,
            merchantUuid: _merchantUuid,
            amountText: _amountCtrl.text,
            feeAmountText: (_mode == ManualEntryMode.transfer ||
                    _mode == ManualEntryMode.expense)
                ? _feeCtrl.text
                : null,
            feeAccountUuid: _feeAccountUuid,
            paymentAccountUuid: effectivePaymentAccountUuid,
            expenseAccountUuid: _expenseAccountUuid,
            incomeAccountUuid: _incomeAccountUuid,
            fromAccountUuid: _fromAccountUuid,
            toAccountUuid: _toAccountUuid,
            openingAccountUuid: _openingAccountUuid,
            tagUuids: _selectedTagUuids.toList(),
            incomeLines: _incomeLines
                .map(
                  (r) => EntryAmountLine(
                    accountUuid: r.accountUuid,
                    amountText: r.amountCtrl.text,
                  ),
                )
                .toList(),
            deductionLines: _deductionLines
                .map(
                  (r) => EntryAmountLine(
                    accountUuid: r.accountUuid,
                    amountText: r.amountCtrl.text,
                  ),
                )
                .toList(),
            foreignCurrency: _useForeignCurrency
                ? ForeignCurrencyNoteInput(
                    foreignCurrencyCode: _foreignCcyCode,
                    foreignAmountText: _foreignAmountCtrl.text,
                    fxRateText: _fxRateCtrl.text,
                  )
                : null,
          ),
          accounts: accounts,
          currencies: currencies,
          tags: tags,
          defaultCurrency: defaultCurrency,
        );

    if (!mounted) return;
    if (result.isSuccess) {
      if ((_mode == ManualEntryMode.expense ||
              _mode == ManualEntryMode.refund) &&
          _paymentAccountUuid != null) {
        await ref
            .read(preferencesActionsProvider)
            .setLastUsedPaymentAccountUuid(_paymentAccountUuid!);
      }
      if (!mounted) return;
      Navigator.of(context).pop(result.entryUuid);
    } else {
      setState(() {
        _error = result.error;
        _submitted = true;
        _submitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final merchants = ref.watch(merchantsProvider).asData?.value ?? const [];
    final tags = ref.watch(ledgerTagsProvider).asData?.value ?? const [];
    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();
    final recentEntries = ref
            .watch(activityFeedProvider(const ActivityFilter(limit: 100)))
            .asData
            ?.value ??
        const [];
    final existing = widget.initialDetails ??
        (widget.replaceEntryUuid == null
            ? null
            : ref
                .watch(entryDetailsProvider(widget.replaceEntryUuid!))
                .asData
                ?.value);

    _initDefaults(accounts, tags, currencies, prefs, existing);

    final userAccounts = accounts.where((a) => !a.isSystem).toList();
    final liquidAccounts = userAccounts
        .where(
          (a) =>
              a.nature == AccountNature.asset ||
              a.nature == AccountNature.liability,
        )
        .toList();
    final assetAccounts =
        userAccounts.where((a) => a.nature == AccountNature.asset).toList();
    final expenseAccounts = userAccounts
        .where((a) => a.nature == AccountNature.expense)
        .toList();
    final incomeAccounts =
        userAccounts.where((a) => a.nature == AccountNature.income).toList();

    final activeCcyCode = switch (_mode) {
      ManualEntryMode.income || ManualEntryMode.payslip => userAccounts
              .where((a) => a.uuid == _depositAccountUuid)
              .firstOrNull
              ?.currencyCode ??
          prefs.activeCurrencyCode,
      ManualEntryMode.transfer => userAccounts
              .where((a) => a.uuid == _fromAccountUuid)
              .firstOrNull
              ?.currencyCode ??
          prefs.activeCurrencyCode,
      ManualEntryMode.opening => userAccounts
              .where((a) => a.uuid == _openingAccountUuid)
              .firstOrNull
              ?.currencyCode ??
          prefs.activeCurrencyCode,
      _ => userAccounts
              .where((a) => a.uuid == _paymentAccountUuid)
              .firstOrNull
              ?.currencyCode ??
          prefs.activeCurrencyCode,
    };
    final spec = resolveCurrencySpec(currencies, activeCcyCode);

    final grossMinor = _sumLines(_incomeLines, spec);
    final dedMinor = _sumLines(_deductionLines, spec);
    final netPayslipMinor = grossMinor - dedMinor;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.86,
        minChildSize: 0.55,
        maxChildSize: 0.96,
        builder: (ctx, scrollCtrl) => ListView(
          controller: scrollCtrl,
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 28),
          children: [
            const HyperSheetHandle(),
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.replaceEntryUuid != null
                        ? 'Edit & Replace Transaction'
                        : 'Add Transaction',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: () async {
                    final picked = await pickIsoDate(context, _date);
                    if (picked != null) setState(() => _date = picked);
                  },
                  icon: const Icon(Icons.calendar_today_rounded, size: 16),
                  label: Text(_date),
                ),
              ],
            ),
            const SizedBox(height: 6),
            () {
              final todayIso = todayIsoDate();
              final yesterdayIso = formatIsoDate(
                DateTime.now().subtract(const Duration(days: 1)),
              );
              return Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    label: const Text('Today'),
                    selected: _date == todayIso,
                    visualDensity: VisualDensity.compact,
                    onSelected: (sel) {
                      if (sel) setState(() => _date = todayIso);
                    },
                  ),
                  ChoiceChip(
                    label: const Text('Yesterday'),
                    selected: _date == yesterdayIso,
                    visualDensity: VisualDensity.compact,
                    onSelected: (sel) {
                      if (sel) setState(() => _date = yesterdayIso);
                    },
                  ),
                ],
              );
            }(),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final m in ManualEntryMode.values) ...[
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
            const SizedBox(height: 16),
            if (_error != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  _error!,
                  style: TextStyle(
                    color: theme.colorScheme.onErrorContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (_mode != ManualEntryMode.payslip) ...[
              () {
                final supportsFx = _mode == ManualEntryMode.expense ||
                    _mode == ManualEntryMode.income ||
                    _mode == ManualEntryMode.refund ||
                    _mode == ManualEntryMode.transfer;
                final foreignOptions = CurrencyConverter.commonForeignCodes
                    .where((c) => c != activeCcyCode.toUpperCase())
                    .toList();
                if (!foreignOptions.contains(_foreignCcyCode)) {
                  _foreignCcyCode = foreignOptions.firstOrNull ?? 'USD';
                }
                final fSpec =
                    resolveCurrencySpec(currencies, _foreignCcyCode);

                void toggleForeignConverter() {
                  if (_useForeignCurrency) {
                    setState(() => _useForeignCurrency = false);
                    return;
                  }
                  final rate = CurrencyConverter.resolveRate(
                        _foreignCcyCode,
                        activeCcyCode,
                        prefs.fxRates,
                      ) ??
                      1.0;
                  setState(() {
                    _useForeignCurrency = true;
                    _fxRateCtrl.text = CurrencyConverter.formatRate(rate);
                    _fxStatusMessage = null;
                  });
                  final nowMs = DateTime.now().millisecondsSinceEpoch;
                  final updatedMs = prefs.fxRatesUpdatedEpochMs;
                  if (!_autoFxAttempted &&
                      (updatedMs == null ||
                          (nowMs - updatedMs) > 12 * 60 * 60 * 1000)) {
                    _autoFxAttempted = true;
                    _refreshLiveFxRate(
                      currencies: currencies,
                      targetCcyCode: activeCcyCode,
                      silent: true,
                    );
                  }
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(bottom: 8),
                      child: HyperRequiredLegend(),
                    ),
                    TextField(
                      controller: _amountCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                      decoration: hyperInputDecoration(
                        context,
                        label: _useForeignCurrency && supportsFx
                            ? 'Billed Amount (${spec.code})'
                            : 'Amount (${spec.code})',
                        required: true,
                        hasError: _submitted &&
                            ((parseMinorInput(_amountCtrl.text, spec) ?? 0) <=
                                0),
                        errorText: 'Enter an amount > 0',
                        prefixText: '${spec.symbol} ',
                        hintText: '0.00',
                        suffixIcon: supportsFx
                            ? Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: TextButton.icon(
                                  onPressed: toggleForeignConverter,
                                  style: TextButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    foregroundColor: _useForeignCurrency
                                        ? const Color(0xFFF59E0B)
                                        : theme.colorScheme.primary,
                                  ),
                                  icon: const Icon(
                                    Icons.currency_exchange_rounded,
                                    size: 16,
                                  ),
                                  label: Text(
                                    _useForeignCurrency ? 'Hide FX' : 'FX',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              )
                            : null,
                      ),
                      onChanged: (val) {
                        if (_submitted) setState(() {});
                        if (!_useForeignCurrency || !supportsFx) {
                          return;
                        }
                        _userEditedFx = true;
                        final fMinor =
                            parseMinorInput(_foreignAmountCtrl.text, fSpec);
                        final tMinor = parseMinorInput(val, spec);
                        if (fMinor != null &&
                            fMinor > 0 &&
                            tMinor != null &&
                            tMinor > 0) {
                          final imp = CurrencyConverter.impliedRate(
                            sourceMinor: fMinor,
                            sourceSpec: fSpec,
                            targetMinor: tMinor,
                            targetSpec: spec,
                          );
                          if (imp != null) {
                            _fxRateCtrl.text =
                                CurrencyConverter.formatRate(imp);
                            setState(() {});
                          }
                        }
                      },
                    ),
                    if (supportsFx && _useForeignCurrency) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color:
                              const Color(0xFFF59E0B).withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color:
                                const Color(0xFFF59E0B).withValues(alpha: 0.34),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.currency_exchange_rounded,
                                  size: 17,
                                  color: Color(0xFFF59E0B),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Convert $_foreignCcyCode → ${spec.code}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Refresh Live FX Rate',
                                  visualDensity: VisualDensity.compact,
                                  onPressed: _fetchingFx
                                      ? null
                                      : () => _refreshLiveFxRate(
                                            currencies: currencies,
                                            targetCcyCode: activeCcyCode,
                                          ),
                                  icon: _fetchingFx
                                      ? const SizedBox(
                                          width: 15,
                                          height: 15,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(
                                          Icons.refresh_rounded,
                                          size: 18,
                                        ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                SizedBox(
                                  width: 102,
                                  child: DropdownButtonFormField<String>(
                                    isExpanded: true,
                                    initialValue: _foreignCcyCode,
                                    decoration: const InputDecoration(
                                      labelText: 'From',
                                      isDense: true,
                                    ),
                                    items: [
                                      for (final code in foreignOptions)
                                        DropdownMenuItem(
                                          value: code,
                                          child: Text(code),
                                        ),
                                    ],
                                    onChanged: (next) {
                                      if (next == null) return;
                                      final rate =
                                          CurrencyConverter.resolveRate(
                                                next,
                                                activeCcyCode,
                                                prefs.fxRates,
                                              ) ??
                                              1.0;
                                      setState(() {
                                        _foreignCcyCode = next;
                                        _fxRateCtrl.text =
                                            CurrencyConverter.formatRate(rate);
                                        _recalculateFromForeign(
                                          currencies: currencies,
                                          targetCcyCode: activeCcyCode,
                                        );
                                      });
                                    },
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: TextField(
                                    controller: _foreignAmountCtrl,
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                    decoration: InputDecoration(
                                      labelText: 'Foreign ($_foreignCcyCode)',
                                      prefixText: '${fSpec.symbol} ',
                                      isDense: true,
                                    ),
                                    onChanged: (_) {
                                      _userEditedFx = true;
                                      _recalculateFromForeign(
                                        currencies: currencies,
                                        targetCcyCode: activeCcyCode,
                                      );
                                      setState(() {});
                                    },
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: TextField(
                                    controller: _fxRateCtrl,
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                    decoration: InputDecoration(
                                      labelText: 'Rate (1 $_foreignCcyCode)',
                                      prefixText: '${spec.symbol} ',
                                      isDense: true,
                                    ),
                                    onChanged: (_) {
                                      _userEditedFx = true;
                                      _recalculateFromForeign(
                                        currencies: currencies,
                                        targetCcyCode: activeCcyCode,
                                      );
                                      setState(() {});
                                    },
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _fxStatusMessage ??
                                  'Type exact ${spec.code} above if your card added an FX fee — rate updates automatically.',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                );
              }(),
              const SizedBox(height: 14),
            ],
            if (_mode == ManualEntryMode.expense &&
                widget.replaceEntryUuid == null) ...[
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final tpl in prefs.quickExpenseTemplates) ...[
                      InputChip(
                        label: Text(
                          tpl.amountMinor > 0
                              ? '${tpl.label} · ${formatMinor(tpl.amountMinor, spec)}'
                              : tpl.label,
                        ),
                        visualDensity: VisualDensity.compact,
                        onPressed: () {
                          setState(() {
                            if (tpl.paymentAccountUuid != null &&
                                liquidAccounts.any(
                                  (a) => a.uuid == tpl.paymentAccountUuid,
                                )) {
                              _paymentAccountUuid = tpl.paymentAccountUuid;
                            }
                            if (tpl.expenseAccountUuid != null &&
                                expenseAccounts.any(
                                  (a) => a.uuid == tpl.expenseAccountUuid,
                                )) {
                              _expenseAccountUuid = tpl.expenseAccountUuid;
                            }
                            if (tpl.amountMinor > 0) {
                              _amountCtrl.text =
                                  editableMajor(tpl.amountMinor, spec);
                            }
                            if (tpl.memo != null && tpl.memo!.isNotEmpty) {
                              _memoCtrl.text = tpl.memo!;
                            }
                          });
                        },
                        onDeleted: () async {
                          await ref
                              .read(preferencesActionsProvider)
                              .removeQuickExpenseTemplate(tpl.id);
                        },
                      ),
                      const SizedBox(width: 8),
                    ],
                    ActionChip(
                      avatar: const Icon(Icons.bookmark_add_outlined, size: 16),
                      label: const Text('Save Quick Log'),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _saveQuickTemplate(
                        context,
                        expenseAccounts: expenseAccounts,
                        spec: spec,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (_mode == ManualEntryMode.expense ||
                _mode == ManualEntryMode.refund) ...[
              if (_mode == ManualEntryMode.refund) ...[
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
                    'Credits your wallet or card and offsets spending in the original category. Edit the amount for partial refunds.',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: const Color(0xFF06B6D4),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (_mode == ManualEntryMode.expense &&
                  widget.replaceEntryUuid == null) ...[
                () {
                  final counts = <String, int>{};
                  final expIds = {for (final a in expenseAccounts) a.uuid};
                  for (final e in recentEntries) {
                    if (e.entry.status != EntryStatus.posted ||
                        e.entry.reversedEntryUuid != null) {
                      continue;
                    }
                    for (final p in e.postings) {
                      if (expIds.contains(p.accountUuid) && p.debitMinor > 0) {
                        counts[p.accountUuid] =
                            (counts[p.accountUuid] ?? 0) + 1;
                      }
                    }
                  }
                  final topIds = counts.entries.toList()
                    ..sort((a, b) => b.value.compareTo(a.value));
                  final topCats = [
                    for (final entry in topIds.take(5))
                      expenseAccounts
                          .where((a) => a.uuid == entry.key)
                          .firstOrNull,
                  ].whereType<LedgerAccount>().toList();
                  if (topCats.isEmpty) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final cat in topCats) ...[
                            ChoiceChip(
                              label: Text(cat.name),
                              selected: _expenseAccountUuid == cat.uuid,
                              visualDensity: VisualDensity.compact,
                              onSelected: (sel) {
                                if (sel) {
                                  setState(
                                    () => _expenseAccountUuid = cat.uuid,
                                  );
                                }
                              },
                            ),
                            const SizedBox(width: 8),
                          ],
                        ],
                      ),
                    ),
                  );
                }(),
              ],
              DropdownButtonFormField<String>(
                key: ValueKey(
                  'exp_${_hydratedEntryUuid}_${_merchantUuid}_$_expenseAccountUuid',
                ),
                isExpanded: true,
                initialValue:
                    expenseAccounts.any((a) => a.uuid == _expenseAccountUuid)
                        ? _expenseAccountUuid
                        : null,
                decoration: hyperInputDecoration(
                  context,
                  label: _mode == ManualEntryMode.refund
                      ? 'Original Expense Category'
                      : 'Expense Category',
                  required: true,
                  hasError: _submitted && _expenseAccountUuid == null,
                  errorText: 'Select a category',
                ),
                items: [
                  for (final a in expenseAccounts)
                    DropdownMenuItem(
                      value: a.uuid,
                      child: Text(a.name, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => setState(() => _expenseAccountUuid = v),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: ValueKey('pay_${_hydratedEntryUuid}_$_paymentAccountUuid'),
                isExpanded: true,
                initialValue:
                    liquidAccounts.any((a) => a.uuid == _paymentAccountUuid)
                        ? _paymentAccountUuid
                        : null,
                decoration: hyperInputDecoration(
                  context,
                  label: _mode == ManualEntryMode.refund
                      ? 'Refund To Account'
                      : 'Paid From Account',
                  required: true,
                  hasError: _submitted && _paymentAccountUuid == null,
                  errorText: 'Select an account',
                ),
                items: [
                  for (final a in liquidAccounts)
                    DropdownMenuItem(
                      value: a.uuid,
                      child: Text(
                        '${a.name} (${a.currencyCode})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => _paymentAccountUuid = v),
              ),
              if (_mode == ManualEntryMode.expense) ...[
                const SizedBox(height: 12),
                _buildTransactionFeeSection(
                  theme: theme,
                  spec: spec,
                  expenseAccounts: expenseAccounts,
                  totalLabel: 'Total Charged',
                ),
              ],
              const SizedBox(height: 12),
              DropdownButtonFormField<String?>(
                key: ValueKey('mrc_$_hydratedEntryUuid'),
                isExpanded: true,
                initialValue: merchants.any((m) => m.uuid == _merchantUuid)
                    ? _merchantUuid
                    : null,
                decoration:
                    const InputDecoration(labelText: 'Merchant (optional)'),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('None'),
                  ),
                  for (final m in merchants)
                    DropdownMenuItem<String?>(
                      value: m.uuid,
                      child: Text(m.name, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) {
                  setState(() {
                    _merchantUuid = v;
                    final m = merchants.where((x) => x.uuid == v).firstOrNull;
                    if (m?.defaultExpenseAccountUuid != null) {
                      _expenseAccountUuid = m!.defaultExpenseAccountUuid;
                    }
                    if (m?.defaultTagUuid != null) {
                      _selectedTagUuids.add(m!.defaultTagUuid!);
                    }
                  });
                },
              ),
              const SizedBox(height: 12),
              const HyperSectionLabel('TAGS (OPTIONAL)'),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final t in tags)
                    FilterChip(
                      label: Text(
                        t.excludeFromDailyGauge ? '${t.name} (No Daily Limit)' : t.name,
                      ),
                      selected: _selectedTagUuids.contains(t.uuid),
                      onSelected: (sel) => setState(() {
                        if (sel) {
                          _selectedTagUuids.add(t.uuid);
                        } else {
                          _selectedTagUuids.remove(t.uuid);
                        }
                      }),
                    ),
                ],
              ),
            ],
            if (_mode == ManualEntryMode.income) ...[
              if (incomeAccounts.length > 1)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final cat in incomeAccounts) ...[
                          ChoiceChip(
                            label: Text(cat.name),
                            selected: _incomeAccountUuid == cat.uuid,
                            visualDensity: VisualDensity.compact,
                            onSelected: (sel) {
                              if (sel) {
                                setState(() => _incomeAccountUuid = cat.uuid);
                              }
                            },
                          ),
                          const SizedBox(width: 8),
                        ],
                      ],
                    ),
                  ),
                ),
              DropdownButtonFormField<String>(
                key: ValueKey('inc_${_hydratedEntryUuid}_$_incomeAccountUuid'),
                isExpanded: true,
                initialValue:
                    incomeAccounts.any((a) => a.uuid == _incomeAccountUuid)
                        ? _incomeAccountUuid
                        : null,
                decoration: hyperInputDecoration(
                  context,
                  label: 'Income Category',
                  required: true,
                  hasError: _submitted && _incomeAccountUuid == null,
                  errorText: 'Select an income category',
                ),
                items: [
                  for (final a in incomeAccounts)
                    DropdownMenuItem(
                      value: a.uuid,
                      child: Text(a.name, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => setState(() => _incomeAccountUuid = v),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: ValueKey(
                  'inc_dep_${_hydratedEntryUuid}_$_depositAccountUuid',
                ),
                isExpanded: true,
                initialValue:
                    assetAccounts.any((a) => a.uuid == _depositAccountUuid)
                        ? _depositAccountUuid
                        : assetAccounts.firstOrNull?.uuid,
                decoration: hyperInputDecoration(
                  context,
                  label: 'Deposit To Wallet',
                  required: true,
                  hasError: _submitted &&
                      _depositAccountUuid == null &&
                      assetAccounts.isEmpty,
                  errorText: 'Select a wallet',
                ),
                items: [
                  for (final a in assetAccounts)
                    DropdownMenuItem(
                      value: a.uuid,
                      child: Text(
                        '${a.name} (${a.currencyCode})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => _depositAccountUuid = v),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String?>(
                key: ValueKey('inc_mrc_$_hydratedEntryUuid'),
                isExpanded: true,
                initialValue: merchants.any((m) => m.uuid == _merchantUuid)
                    ? _merchantUuid
                    : null,
                decoration: const InputDecoration(
                  labelText: 'Source / Store (optional)',
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('None'),
                  ),
                  for (final m in merchants)
                    DropdownMenuItem<String?>(
                      value: m.uuid,
                      child: Text(m.name, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => setState(() => _merchantUuid = v),
              ),
            ],
            if (_mode == ManualEntryMode.transfer) ...[
              DropdownButtonFormField<String>(
                key: ValueKey('from_$_hydratedEntryUuid'),
                isExpanded: true,
                initialValue:
                    liquidAccounts.any((a) => a.uuid == _fromAccountUuid)
                        ? _fromAccountUuid
                        : null,
                decoration: hyperInputDecoration(
                  context,
                  label: 'From Account',
                  required: true,
                  hasError: _submitted && _fromAccountUuid == null,
                  errorText: 'Select source account',
                ),
                items: [
                  for (final a in liquidAccounts)
                    DropdownMenuItem(
                      value: a.uuid,
                      child: Text(a.name, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => setState(() => _fromAccountUuid = v),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: ValueKey('to_$_hydratedEntryUuid'),
                isExpanded: true,
                initialValue:
                    liquidAccounts.any((a) => a.uuid == _toAccountUuid)
                        ? _toAccountUuid
                        : null,
                decoration: hyperInputDecoration(
                  context,
                  label: 'To Account / Credit Card',
                  required: true,
                  hasError: _submitted &&
                      (_toAccountUuid == null ||
                          _toAccountUuid == _fromAccountUuid),
                  errorText: _toAccountUuid == _fromAccountUuid &&
                          _toAccountUuid != null
                      ? 'Choose a different account'
                      : 'Select destination account',
                ),
                items: [
                  for (final a in liquidAccounts)
                    DropdownMenuItem(
                      value: a.uuid,
                      child: Text(a.name, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => setState(() => _toAccountUuid = v),
              ),
              if (liquidAccounts
                      .where((a) => a.uuid == _toAccountUuid)
                      .firstOrNull
                      ?.nature ==
                  AccountNature.liability) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    'Card payment — lowers card owed balance and increases remaining credit without double-counting expenses.',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: const Color(0xFF10B981),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              _buildTransactionFeeSection(
                theme: theme,
                spec: spec,
                expenseAccounts: expenseAccounts,
                totalLabel: 'Total Deducted',
              ),
            ],
            if (_mode == ManualEntryMode.opening) ...[
              DropdownButtonFormField<String>(
                key: ValueKey('open_$_hydratedEntryUuid'),
                isExpanded: true,
                initialValue:
                    liquidAccounts.any((a) => a.uuid == _openingAccountUuid)
                        ? _openingAccountUuid
                        : null,
                decoration: hyperInputDecoration(
                  context,
                  label: 'Wallet / Card',
                  required: true,
                  hasError: _submitted && _openingAccountUuid == null,
                  errorText: 'Select a wallet or card',
                ),
                items: [
                  for (final a in liquidAccounts)
                    DropdownMenuItem(
                      value: a.uuid,
                      child: Text(
                        '${a.name} (${a.nature == AccountNature.liability ? "Card / Debt" : "Wallet"})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => _openingAccountUuid = v),
              ),
              const SizedBox(height: 8),
              Text(
                'Sets the starting balance for this wallet or credit card.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            if (_mode == ManualEntryMode.payslip) ...[
              DropdownButtonFormField<String>(
                key: ValueKey('dep_${_hydratedEntryUuid}_$_depositAccountUuid'),
                isExpanded: true,
                initialValue:
                    assetAccounts.any((a) => a.uuid == _depositAccountUuid)
                        ? _depositAccountUuid
                        : assetAccounts.firstOrNull?.uuid,
                decoration: const InputDecoration(
                  labelText: 'Deposit Bank / Wallet',
                ),
                items: [
                  for (final a in assetAccounts)
                    DropdownMenuItem(
                      value: a.uuid,
                      child: Text(a.name, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => setState(() => _depositAccountUuid = v),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  const Expanded(
                    child: HyperSectionLabel('EARNINGS (GROSS & DE MINIMIS)'),
                  ),
                  TextButton.icon(
                    onPressed: () => setState(() {
                      _incomeLines.add(
                        _PayslipLineRow(
                          accountUuid: incomeAccounts.firstOrNull?.uuid,
                        ),
                      );
                    }),
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('Line'),
                  ),
                ],
              ),
              for (var i = 0; i < _incomeLines.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue: incomeAccounts
                                  .any((a) => a.uuid == _incomeLines[i].accountUuid)
                              ? _incomeLines[i].accountUuid
                              : null,
                          decoration: const InputDecoration(
                            labelText: 'Income Account',
                            isDense: true,
                          ),
                          items: [
                            for (final a in incomeAccounts)
                              DropdownMenuItem(
                                value: a.uuid,
                                child: Text(
                                  a.name,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (v) =>
                              setState(() => _incomeLines[i].accountUuid = v),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: _incomeLines[i].amountCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            labelText: spec.symbol,
                            isDense: true,
                          ),
                        ),
                      ),
                      if (_incomeLines.length > 1)
                        IconButton(
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () => setState(() {
                            _incomeLines.removeAt(i).dispose();
                          }),
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 10),
              Row(
                children: [
                  const Expanded(
                    child: HyperSectionLabel('TAXES & DEDUCTIONS'),
                  ),
                  TextButton.icon(
                    onPressed: () => setState(() {
                      _deductionLines.add(
                        _PayslipLineRow(
                          accountUuid: expenseAccounts.firstOrNull?.uuid,
                        ),
                      );
                    }),
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('Deduction'),
                  ),
                ],
              ),
              for (var i = 0; i < _deductionLines.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue: expenseAccounts.any(
                            (a) => a.uuid == _deductionLines[i].accountUuid,
                          )
                              ? _deductionLines[i].accountUuid
                              : null,
                          decoration: const InputDecoration(
                            labelText: 'Deduction Account',
                            isDense: true,
                          ),
                          items: [
                            for (final a in expenseAccounts)
                              DropdownMenuItem(
                                value: a.uuid,
                                child: Text(
                                  a.name,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (v) => setState(
                            () => _deductionLines[i].accountUuid = v,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: _deductionLines[i].amountCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            labelText: spec.symbol,
                            isDense: true,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () => setState(() {
                          _deductionLines.removeAt(i).dispose();
                        }),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 8),
              HyperGlassCard(
                tintColor: const Color(0xFF10B981),
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    _SummaryRow(
                      label: 'Gross Earnings',
                      value: formatMinor(grossMinor, spec),
                    ),
                    const SizedBox(height: 4),
                    _SummaryRow(
                      label: 'Taxes & Deductions',
                      value: '-${formatMinor(dedMinor, spec)}',
                    ),
                    const Divider(height: 16),
                    _SummaryRow(
                      label: 'Take-Home Deposit',
                      value: formatMinor(netPayslipMinor, spec),
                      bold: true,
                      valueColor: netPayslipMinor > 0
                          ? const Color(0xFF10B981)
                          : theme.colorScheme.error,
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _memoCtrl,
              decoration: InputDecoration(
                labelText: 'Memo / Description',
                hintText: _mode == ManualEntryMode.income
                    ? 'e.g. Christmas Raffle Prize, Cash Gift, Cashback'
                    : 'e.g. 7-Eleven Coffee, BPI Payroll Cutoff',
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _submitting
                  ? null
                  : () => _submit(
                        accounts,
                        currencies,
                        tags,
                        prefs.activeCurrencyCode,
                      ),
              icon: _submitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check_rounded),
              label: Text(
                widget.replaceEntryUuid != null
                    ? 'Save Replacement'
                    : 'Save Transaction',
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _saveQuickTemplate(
    BuildContext context, {
    required List<LedgerAccount> expenseAccounts,
    required CurrencySpec spec,
  }) async {
    final selectedCat = expenseAccounts
        .where((a) => a.uuid == _expenseAccountUuid)
        .firstOrNull;
    final defaultLabel = _memoCtrl.text.trim().isNotEmpty
        ? _memoCtrl.text.trim()
        : (selectedCat?.name ?? 'Quick Expense');
    final nameCtrl = TextEditingController(text: defaultLabel);
    final label = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Save Quick Log Preset'),
        content: TextField(
          controller: nameCtrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Preset Name',
            hintText: 'e.g. PUV Fare',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final clean = nameCtrl.text.trim();
              if (clean.isEmpty) return;
              Navigator.pop(ctx, clean);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    nameCtrl.dispose();
    if (label == null || !mounted) return;
    final amt = parseMinorInput(_amountCtrl.text, spec) ?? 0;
    final tpl = QuickExpenseTemplate(
      id: newUuidV7(),
      label: label,
      amountMinor: amt > 0 ? amt : 0,
      currencyCode: spec.code,
      paymentAccountUuid: _paymentAccountUuid,
      expenseAccountUuid: _expenseAccountUuid,
      memo: _memoCtrl.text.trim().isEmpty ? label : _memoCtrl.text.trim(),
    );
    await ref.read(preferencesActionsProvider).addQuickExpenseTemplate(tpl);
  }

  Widget _buildTransactionFeeSection({
    required ThemeData theme,
    required CurrencySpec spec,
    required List<LedgerAccount> expenseAccounts,
    required String totalLabel,
  }) {
    final feeMinor = parseMinorInput(_feeCtrl.text, spec) ?? 0;
    final amountMinor = parseMinorInput(_amountCtrl.text, spec) ?? 0;
    final countableExpenses = expenseAccounts
        .where((a) => !a.isSystem && a.taxTag == TaxTag.none)
        .toList();
    final safeFeeUuid =
        countableExpenses.any((a) => a.uuid == _feeAccountUuid)
            ? _feeAccountUuid
            : EntryActions.pickDefaultFeeExpenseUuid(countableExpenses);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _feeCtrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => setState(() {
            _error = null;
          }),
          decoration: InputDecoration(
            labelText: 'Transaction Fee (optional)',
            prefixText: '${spec.symbol} ',
            hintText: '0.00',
          ),
        ),
        if (feeMinor > 0) ...[
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: ValueKey('fee_${_hydratedEntryUuid}_$safeFeeUuid'),
            isExpanded: true,
            initialValue: safeFeeUuid,
            decoration: const InputDecoration(
              labelText: 'Fee Category',
            ),
            items: [
              for (final a in countableExpenses)
                DropdownMenuItem(
                  value: a.uuid,
                  child: Text(a.name, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (v) => setState(() => _feeAccountUuid = v),
          ),
          if (amountMinor > 0) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: theme.colorScheme.secondaryContainer.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    totalLabel,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    formatMinor(amountMinor + feeMinor, spec),
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ],
    );
  }

  String _modeLabel(ManualEntryMode m) => switch (m) {
        ManualEntryMode.expense => 'Expense',
        ManualEntryMode.income => 'Cash In',
        ManualEntryMode.payslip => 'Payslip',
        ManualEntryMode.transfer => 'Transfer',
        ManualEntryMode.refund => 'Refund',
        ManualEntryMode.opening => 'Starting Bal.',
      };
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;
  final bool bold;
  final Color? valueColor;

  const _SummaryRow({
    required this.label,
    required this.value,
    this.bold = false,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: bold
              ? theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w800)
              : theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
        ),
        Text(
          value,
          style: (bold
                  ? theme.textTheme.titleMedium
                  : theme.textTheme.bodyMedium)
              ?.copyWith(
            fontWeight: bold ? FontWeight.w800 : FontWeight.w700,
            color: valueColor,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
