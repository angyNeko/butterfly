// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:riverpod/riverpod.dart';

import '../models/derived_models.dart';
import '../models/enums.dart';
import '../models/ledger_exceptions.dart';
import '../models/ledger_models.dart';
import '../models/masterdata_models.dart';
import '../money/currency_converter.dart';
import '../money/money.dart';
import '../payslips/payslip_calculator.dart';
import '../repos/providers.dart';
import '../repos/repositories.dart';

/// Entry form modes shared by the compact entry composer and wide entry dialog.
enum ManualEntryKind {
  expense,
  income,
  payslip,
  transfer,
  refund,
  opening,
}

/// A single account + amount text row in the manual payslip form.
class EntryAmountLine {
  final String? accountUuid;
  final String amountText;

  const EntryAmountLine({
    required this.accountUuid,
    required this.amountText,
  });
}

/// Optional foreign-currency conversion metadata attached to an entry memo.
class ForeignCurrencyNoteInput {
  final String foreignCurrencyCode;
  final String foreignAmountText;
  final String fxRateText;

  const ForeignCurrencyNoteInput({
    required this.foreignCurrencyCode,
    required this.foreignAmountText,
    required this.fxRateText,
  });
}

/// Raw form state submitted by the compact or wide manual entry composer.
class ManualEntrySubmission {
  final ManualEntryKind kind;
  final String date;
  final String? replaceEntryUuid;
  final String? preservedExternalRef;
  final String? memo;
  final String? merchantUuid;
  final String? amountText;
  final String? feeAmountText;
  final String? feeAccountUuid;
  final String? paymentAccountUuid;
  final String? expenseAccountUuid;
  final String? incomeAccountUuid;
  final String? fromAccountUuid;
  final String? toAccountUuid;
  final String? openingAccountUuid;
  final List<String> tagUuids;
  final List<EntryAmountLine> incomeLines;
  final List<EntryAmountLine> deductionLines;
  final ForeignCurrencyNoteInput? foreignCurrency;

  const ManualEntrySubmission({
    required this.kind,
    required this.date,
    this.replaceEntryUuid,
    this.preservedExternalRef,
    this.memo,
    this.merchantUuid,
    this.amountText,
    this.feeAmountText,
    this.feeAccountUuid,
    this.paymentAccountUuid,
    this.expenseAccountUuid,
    this.incomeAccountUuid,
    this.fromAccountUuid,
    this.toAccountUuid,
    this.openingAccountUuid,
    this.tagUuids = const [],
    this.incomeLines = const [],
    this.deductionLines = const [],
    this.foreignCurrency,
  });
}

/// Result of submitting a manual ledger entry.
class EntryActionResult {
  final String? entryUuid;
  final String? error;

  const EntryActionResult.success(String this.entryUuid) : error = null;
  const EntryActionResult.failure(String this.error) : entryUuid = null;

  bool get isSuccess => error == null;
}

/// Shared ledger-entry and staged-notification use-cases for compact and wide UIs.
class EntryActions {
  final LedgerRepository ledger;
  final StagedEventRepository stagedEvents;
  final PayslipRepository payslips;

  const EntryActions({
    required this.ledger,
    required this.stagedEvents,
    required this.payslips,
  });

  static int? parseMinor(String raw, CurrencySpec spec) {
    final cleaned = raw.trim().replaceAll(',', '').replaceAll(spec.symbol, '');
    if (cleaned.isEmpty) return null;
    return Money.tryParse(cleaned, spec)?.minor;
  }

  /// Picks the best default Expense category for transaction / bank fees.
  static String? pickDefaultFeeExpenseUuid(
    List<LedgerAccount> expenseAccounts,
  ) {
    final candidates = expenseAccounts
        .where((a) => !a.isSystem && a.nature == AccountNature.expense)
        .toList();
    if (candidates.isEmpty) return null;
    const keywords = ['fee', 'bank', 'charge', 'finance', 'interest'];
    for (final kw in keywords) {
      final hit = candidates
          .where((a) => a.name.toLowerCase().contains(kw))
          .firstOrNull;
      if (hit != null) return hit.uuid;
    }
    final other = candidates
        .where((a) => a.name.toLowerCase().contains('other'))
        .firstOrNull;
    return other?.uuid ?? candidates.first.uuid;
  }

  static ({int feeMinor, String? feeAccountUuid, String? error})
      _resolveFeeInput({
    required String? feeAmountText,
    required String? feeAccountUuid,
    required CurrencySpec spec,
    required List<LedgerAccount> accounts,
  }) {
    final raw = feeAmountText?.trim() ?? '';
    if (raw.isEmpty) {
      return (feeMinor: 0, feeAccountUuid: null, error: null);
    }
    final parsed = parseMinor(raw, spec);
    if (parsed == null || parsed < 0) {
      return (
        feeMinor: 0,
        feeAccountUuid: null,
        error: 'Enter a valid transaction fee (0 or greater).',
      );
    }
    if (parsed == 0) {
      return (feeMinor: 0, feeAccountUuid: null, error: null);
    }
    final userExpenseAccounts = accounts
        .where(
          (a) =>
              !a.isSystem &&
              a.nature == AccountNature.expense &&
              a.taxTag == TaxTag.none,
        )
        .toList();
    final validChosen = feeAccountUuid != null &&
            userExpenseAccounts.any((a) => a.uuid == feeAccountUuid)
        ? feeAccountUuid
        : null;
    final resolvedUuid =
        validChosen ?? pickDefaultFeeExpenseUuid(userExpenseAccounts);
    if (resolvedUuid == null) {
      return (
        feeMinor: parsed,
        feeAccountUuid: null,
        error: 'Select a fee expense category.',
      );
    }
    return (feeMinor: parsed, feeAccountUuid: resolvedUuid, error: null);
  }

  /// Returns true when an [EntryKind.income] entry has multiple income lines or
  /// any expense/deduction postings (i.e. an itemized payslip rather than a
  /// simple single-line Cash In).
  static bool isMultiLineIncomeEntry(
    EntryWithDetails details,
    Map<String, LedgerAccount> accountsById,
  ) {
    var incomeCount = 0;
    for (final p in details.postings) {
      final nature = accountsById[p.accountUuid]?.nature;
      if (p.debitMinor > 0 && nature == AccountNature.expense) {
        return true;
      }
      if (p.creditMinor > 0 && nature == AccountNature.income) {
        incomeCount++;
        if (incomeCount > 1) return true;
      }
    }
    return false;
  }

  static String? _blankToNull(String? value) {
    final t = value?.trim();
    return (t == null || t.isEmpty) ? null : t;
  }

  static String? _appendForeignNoteIfActive({
    required String? baseMemo,
    required ForeignCurrencyNoteInput? foreign,
    required int targetMinor,
    required String targetCcy,
    required CurrencySpec targetSpec,
    required List<CurrencyRecord> currencies,
  }) {
    if (foreign == null ||
        foreign.foreignCurrencyCode.toUpperCase() == targetCcy.toUpperCase()) {
      return baseMemo;
    }
    final sourceSpec =
        CurrencyConverter.specForCode(foreign.foreignCurrencyCode, currencies);
    final sourceMinor = parseMinor(foreign.foreignAmountText, sourceSpec);
    if (sourceMinor == null || sourceMinor <= 0) return baseMemo;
    final effRate = CurrencyConverter.impliedRate(
          sourceMinor: sourceMinor,
          sourceSpec: sourceSpec,
          targetMinor: targetMinor,
          targetSpec: targetSpec,
        ) ??
        CurrencyConverter.parseRate(foreign.fxRateText) ??
        1.0;
    return CurrencyConverter.appendForeignNote(
      baseMemo,
      sourceMinor: sourceMinor,
      sourceSpec: sourceSpec,
      rate: effRate,
      targetSpec: targetSpec,
    );
  }

  /// Validates and posts (or voids-and-reposts) a manual entry.
  Future<EntryActionResult> submitManualEntry(
    ManualEntrySubmission submission, {
    required List<LedgerAccount> accounts,
    required List<CurrencyRecord> currencies,
    required List<LedgerTag> tags,
    required String defaultCurrency,
  }) async {
    final rawMemo = _blankToNull(submission.memo);
    final byId = {for (final a in accounts) a.uuid: a};

    try {
      String resultUuid;
      switch (submission.kind) {
        case ManualEntryKind.expense:
          if (submission.paymentAccountUuid == null ||
              submission.expenseAccountUuid == null) {
            return const EntryActionResult.failure(
              'Select both expense category and payment account.',
            );
          }
          final ccy = byId[submission.paymentAccountUuid]?.currencyCode ??
              defaultCurrency;
          final spec = CurrencyConverter.specForCode(ccy, currencies);
          final minor = parseMinor(submission.amountText ?? '', spec);
          if (minor == null || minor <= 0) {
            return const EntryActionResult.failure(
              'Enter a valid amount greater than 0.',
            );
          }
          final fee = _resolveFeeInput(
            feeAmountText: submission.feeAmountText,
            feeAccountUuid: submission.feeAccountUuid,
            spec: spec,
            accounts: accounts,
          );
          if (fee.error != null) {
            return EntryActionResult.failure(fee.error!);
          }
          final memo = _appendForeignNoteIfActive(
            baseMemo: rawMemo,
            foreign: submission.foreignCurrency,
            targetMinor: minor,
            targetCcy: ccy,
            targetSpec: spec,
            currencies: currencies,
          );
          if (submission.replaceEntryUuid != null) {
            resultUuid = await ledger.voidAndRepost(
              submission.replaceEntryUuid!,
              replacement: EntryDraft(
                date: submission.date,
                kind: EntryKind.expense,
                merchantUuid: submission.merchantUuid,
                memo: memo,
                externalRef: submission.preservedExternalRef,
                postings: [
                  PostingDraft.debit(
                    accountUuid: submission.expenseAccountUuid!,
                    amountMinor: minor,
                    currencyCode: ccy,
                    tagUuids: submission.tagUuids,
                  ),
                  if (fee.feeMinor > 0)
                    PostingDraft.debit(
                      accountUuid: fee.feeAccountUuid!,
                      amountMinor: fee.feeMinor,
                      currencyCode: ccy,
                      tagUuids: submission.tagUuids,
                    ),
                  PostingDraft.credit(
                    accountUuid: submission.paymentAccountUuid!,
                    amountMinor: minor + fee.feeMinor,
                    currencyCode: ccy,
                  ),
                ],
              ),
            );
          } else {
            resultUuid = await ledger.postExpense(
              date: submission.date,
              expenseAccountUuid: submission.expenseAccountUuid!,
              paymentAccountUuid: submission.paymentAccountUuid!,
              amountMinor: minor,
              feeMinor: fee.feeMinor,
              feeExpenseAccountUuid: fee.feeAccountUuid,
              currencyCode: ccy,
              merchantUuid: submission.merchantUuid,
              memo: memo,
              tagUuids: submission.tagUuids,
            );
          }

        case ManualEntryKind.income:
          if (submission.paymentAccountUuid == null ||
              submission.incomeAccountUuid == null) {
            return const EntryActionResult.failure(
              'Select both deposit wallet and income category.',
            );
          }
          final ccy = byId[submission.paymentAccountUuid]?.currencyCode ??
              defaultCurrency;
          final spec = CurrencyConverter.specForCode(ccy, currencies);
          final minor = parseMinor(submission.amountText ?? '', spec);
          if (minor == null || minor <= 0) {
            return const EntryActionResult.failure(
              'Enter a valid amount greater than 0.',
            );
          }
          final memo = _appendForeignNoteIfActive(
            baseMemo: rawMemo ?? 'Cash In',
            foreign: submission.foreignCurrency,
            targetMinor: minor,
            targetCcy: ccy,
            targetSpec: spec,
            currencies: currencies,
          );
          final draft = EntryDraft(
            date: submission.date,
            kind: EntryKind.income,
            merchantUuid: submission.merchantUuid,
            memo: memo,
            externalRef: submission.preservedExternalRef,
            postings: [
              PostingDraft.debit(
                accountUuid: submission.paymentAccountUuid!,
                amountMinor: minor,
                currencyCode: ccy,
              ),
              PostingDraft.credit(
                accountUuid: submission.incomeAccountUuid!,
                amountMinor: minor,
                currencyCode: ccy,
                tagUuids: submission.tagUuids,
              ),
            ],
          );
          resultUuid = submission.replaceEntryUuid != null
              ? await ledger.voidAndRepost(
                  submission.replaceEntryUuid!,
                  replacement: draft,
                )
              : await ledger.postEntry(draft);

        case ManualEntryKind.payslip:
          if (submission.paymentAccountUuid == null) {
            return const EntryActionResult.failure('Select a deposit account.');
          }
          final ccy = byId[submission.paymentAccountUuid]?.currencyCode ??
              defaultCurrency;
          final spec = CurrencyConverter.specForCode(ccy, currencies);
          final incomeMap = <String, int>{};
          for (final row in submission.incomeLines) {
            final v = parseMinor(row.amountText, spec);
            if (row.accountUuid != null && v != null && v > 0) {
              incomeMap[row.accountUuid!] =
                  (incomeMap[row.accountUuid!] ?? 0) + v;
            }
          }
          final deductionMap = <String, int>{};
          for (final row in submission.deductionLines) {
            final v = parseMinor(row.amountText, spec);
            if (row.accountUuid != null && v != null && v > 0) {
              deductionMap[row.accountUuid!] =
                  (deductionMap[row.accountUuid!] ?? 0) + v;
            }
          }
          final totalIn = incomeMap.values.fold<int>(0, (s, v) => s + v);
          final totalDed = deductionMap.values.fold<int>(0, (s, v) => s + v);
          final netDeposit = totalIn - totalDed;
          if (totalIn <= 0 || netDeposit <= 0) {
            return const EntryActionResult.failure(
              'Gross income must be greater than total deductions.',
            );
          }
          final statutoryTag = tags
              .where((t) => t.name.toLowerCase().contains('statutory'))
              .firstOrNull;
          final dedTags = <String>[
            ...submission.tagUuids,
            if (statutoryTag != null &&
                !submission.tagUuids.contains(statutoryTag.uuid))
              statutoryTag.uuid,
          ];
          if (submission.replaceEntryUuid != null) {
            resultUuid = await ledger.voidAndRepost(
              submission.replaceEntryUuid!,
              replacement: EntryDraft(
                date: submission.date,
                kind: EntryKind.income,
                merchantUuid: submission.merchantUuid,
                memo: rawMemo ?? 'Payslip',
                externalRef: submission.preservedExternalRef,
                postings: [
                  PostingDraft.debit(
                    accountUuid: submission.paymentAccountUuid!,
                    amountMinor: netDeposit,
                    currencyCode: ccy,
                  ),
                  for (final d in deductionMap.entries)
                    PostingDraft.debit(
                      accountUuid: d.key,
                      amountMinor: d.value,
                      currencyCode: ccy,
                      tagUuids: dedTags,
                    ),
                  for (final inc in incomeMap.entries)
                    PostingDraft.credit(
                      accountUuid: inc.key,
                      amountMinor: inc.value,
                      currencyCode: ccy,
                    ),
                ],
              ),
            );
          } else {
            resultUuid = await ledger.postPayslip(
              date: submission.date,
              depositAccountUuid: submission.paymentAccountUuid!,
              netDepositMinor: netDeposit,
              currencyCode: ccy,
              incomeByAccountUuid: incomeMap,
              deductionsByAccountUuid: deductionMap,
              merchantUuid: submission.merchantUuid,
              memo: rawMemo ?? 'Payslip',
              deductionTagUuids: dedTags,
            );
          }

        case ManualEntryKind.transfer:
          if (submission.fromAccountUuid == null ||
              submission.toAccountUuid == null ||
              submission.fromAccountUuid == submission.toAccountUuid) {
            return const EntryActionResult.failure(
              'Select two different accounts for transfer.',
            );
          }
          final fromAcc = byId[submission.fromAccountUuid];
          final toAcc = byId[submission.toAccountUuid];
          if (fromAcc != null &&
              toAcc != null &&
              fromAcc.currencyCode.toUpperCase() !=
                  toAcc.currencyCode.toUpperCase()) {
            return EntryActionResult.failure(
              'Source (${fromAcc.currencyCode}) and destination (${toAcc.currencyCode}) accounts must use the same currency.',
            );
          }
          final ccy = fromAcc?.currencyCode ?? defaultCurrency;
          final spec = CurrencyConverter.specForCode(ccy, currencies);
          final minor = parseMinor(submission.amountText ?? '', spec);
          if (minor == null || minor <= 0) {
            return const EntryActionResult.failure(
              'Enter a valid transfer amount.',
            );
          }
          final fee = _resolveFeeInput(
            feeAmountText: submission.feeAmountText,
            feeAccountUuid: submission.feeAccountUuid,
            spec: spec,
            accounts: accounts,
          );
          if (fee.error != null) {
            return EntryActionResult.failure(fee.error!);
          }
          final memo = _appendForeignNoteIfActive(
            baseMemo: rawMemo,
            foreign: submission.foreignCurrency,
            targetMinor: minor,
            targetCcy: ccy,
            targetSpec: spec,
            currencies: currencies,
          );
          if (submission.replaceEntryUuid != null) {
            resultUuid = await ledger.voidAndRepost(
              submission.replaceEntryUuid!,
              replacement: EntryDraft(
                date: submission.date,
                kind: EntryKind.transfer,
                memo: memo,
                externalRef: submission.preservedExternalRef,
                postings: [
                  PostingDraft.debit(
                    accountUuid: submission.toAccountUuid!,
                    amountMinor: minor,
                    currencyCode: ccy,
                  ),
                  if (fee.feeMinor > 0)
                    PostingDraft.debit(
                      accountUuid: fee.feeAccountUuid!,
                      amountMinor: fee.feeMinor,
                      currencyCode: ccy,
                    ),
                  PostingDraft.credit(
                    accountUuid: submission.fromAccountUuid!,
                    amountMinor: minor + fee.feeMinor,
                    currencyCode: ccy,
                  ),
                ],
              ),
            );
          } else {
            resultUuid = await ledger.postTransfer(
              date: submission.date,
              fromAccountUuid: submission.fromAccountUuid!,
              toAccountUuid: submission.toAccountUuid!,
              amountMinor: minor,
              feeMinor: fee.feeMinor,
              feeExpenseAccountUuid: fee.feeAccountUuid,
              currencyCode: ccy,
              memo: memo,
            );
          }

        case ManualEntryKind.refund:
          if (submission.paymentAccountUuid == null ||
              submission.expenseAccountUuid == null) {
            return const EntryActionResult.failure(
              'Select both refund destination and category.',
            );
          }
          final ccy = byId[submission.paymentAccountUuid]?.currencyCode ??
              defaultCurrency;
          final spec = CurrencyConverter.specForCode(ccy, currencies);
          final minor = parseMinor(submission.amountText ?? '', spec);
          if (minor == null || minor <= 0) {
            return const EntryActionResult.failure(
              'Enter a valid refund amount.',
            );
          }
          final memo = _appendForeignNoteIfActive(
            baseMemo: rawMemo ?? 'Refund',
            foreign: submission.foreignCurrency,
            targetMinor: minor,
            targetCcy: ccy,
            targetSpec: spec,
            currencies: currencies,
          );
          final draft = EntryDraft(
            date: submission.date,
            kind: EntryKind.refund,
            merchantUuid: submission.merchantUuid,
            memo: memo,
            externalRef: submission.preservedExternalRef,
            postings: [
              PostingDraft.debit(
                accountUuid: submission.paymentAccountUuid!,
                amountMinor: minor,
                currencyCode: ccy,
              ),
              PostingDraft.credit(
                accountUuid: submission.expenseAccountUuid!,
                amountMinor: minor,
                currencyCode: ccy,
                tagUuids: submission.tagUuids,
              ),
            ],
          );
          resultUuid = submission.replaceEntryUuid != null
              ? await ledger.voidAndRepost(
                  submission.replaceEntryUuid!,
                  replacement: draft,
                )
              : await ledger.postEntry(draft);

        case ManualEntryKind.opening:
          if (submission.openingAccountUuid == null) {
            return const EntryActionResult.failure(
              'Select an account for opening balance.',
            );
          }
          final ccy = byId[submission.openingAccountUuid]?.currencyCode ??
              defaultCurrency;
          final spec = CurrencyConverter.specForCode(ccy, currencies);
          final minor = parseMinor(submission.amountText ?? '', spec);
          if (minor == null || minor == 0) {
            return const EntryActionResult.failure(
              'Enter a non-zero opening balance.',
            );
          }
          if (submission.replaceEntryUuid != null) {
            await ledger.voidAndRepost(submission.replaceEntryUuid!);
          }
          resultUuid = await ledger.postOpeningBalance(
            accountUuid: submission.openingAccountUuid!,
            amountMinor: minor,
            currencyCode: ccy,
            date: submission.date,
            memo: rawMemo,
          );
          if (submission.replaceEntryUuid != null) {
            await stagedEvents.relinkEntry(
              submission.replaceEntryUuid!,
              resultUuid,
            );
          }
      }

      return EntryActionResult.success(resultUuid);
    } on LedgerException catch (e) {
      return EntryActionResult.failure(e.message);
    } catch (e) {
      return EntryActionResult.failure(
        e.toString().replaceFirst('Bad state: ', ''),
      );
    }
  }

  /// Voids an existing entry without creating a replacement.
  Future<void> voidEntry(String entryUuid) async {
    await ledger.voidAndRepost(entryUuid);
  }

  /// Relinks staged notifications from [duplicateEntryUuid] onto
  /// [targetEntryUuid] and voids [duplicateEntryUuid].
  Future<void> mergeDuplicateEntryInto({
    required String duplicateEntryUuid,
    required String targetEntryUuid,
  }) async {
    await stagedEvents.relinkEntry(duplicateEntryUuid, targetEntryUuid);
    await ledger.voidAndRepost(duplicateEntryUuid);
  }

  /// Confirms and links a single staged notification event to [targetEntryUuid].
  Future<void> linkStagedEventToEntry({
    required String stagedEventUuid,
    required String targetEntryUuid,
  }) async {
    await stagedEvents.updateStatus(
      stagedEventUuid,
      StagedEventStatus.confirmed,
      linkedEntryUuid: targetEntryUuid,
    );
  }

  /// Moves a linked staged notification back to pending and clears its link.
  Future<void> unlinkStagedEvent(String stagedEventUuid) async {
    await stagedEvents.updateStatus(
      stagedEventUuid,
      StagedEventStatus.pending,
      linkedEntryUuid: null,
    );
  }

  /// Fetches a one-shot snapshot of [entryUuid] details.
  Future<EntryWithDetails?> loadEntryDetails(String entryUuid) =>
      ledger.watchEntryDetails(entryUuid).first;

  /// Fetches active (posted, non-reversed) split receipts for link pickers.
  Future<List<EntryWithDetails>> loadActiveReceipts({
    String? excludeEntryUuid,
  }) async {
    final all = await ledger
        .watchActivityFeed(const ActivityFilter(kind: EntryKind.receipt))
        .first;
    return all
        .where(
          (r) =>
              r.entry.status == EntryStatus.posted &&
              r.entry.reversedEntryUuid == null &&
              r.entry.uuid != excludeEntryUuid,
        )
        .toList();
  }

  /// Fetches staged notification events not already linked to [excludeEntryUuid].
  Future<List<StagedEvent>> loadLinkableStagedEvents({
    required String excludeEntryUuid,
  }) async {
    final all = await stagedEvents.watchAll().first;
    return all.where((e) => e.linkedEntryUuid != excludeEntryUuid).toList();
  }

  /// Records a provisional/pending payslip linked to an already-posted salary
  /// deposit entry.
  Future<void> markIncomeAsPendingPayslip({
    required String paydayDate,
    required String depositAccountUuid,
    required int netPayMinor,
    required String currencyCode,
    required String existingEntryUuid,
    String? employerName,
  }) async {
    await payslips.recordProvisionalSalary(
      paydayDate: paydayDate,
      depositAccountUuid: depositAccountUuid,
      netPayMinor: netPayMinor,
      currencyCode: currencyCode,
      periodLabel: PayslipCalculator.suggestPeriodLabel(paydayDate),
      employerName: employerName,
      existingEntryUuid: existingEntryUuid,
    );
  }
}

final entryActionsProvider = Provider<EntryActions>(
  (ref) => EntryActions(
    ledger: ref.watch(ledgerRepositoryProvider),
    stagedEvents: ref.watch(stagedEventRepositoryProvider),
    payslips: ref.watch(payslipRepositoryProvider),
  ),
);
