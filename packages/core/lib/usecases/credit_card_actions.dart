// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:riverpod/riverpod.dart';

import '../cards/credit_payment_allocator.dart';
import '../cards/credit_payment_reconciler.dart';
import '../models/enums.dart';
import '../models/ledger_exceptions.dart';
import '../models/ledger_models.dart';
import '../models/masterdata_models.dart';
import '../money/money.dart';
import '../repos/providers.dart';
import '../repos/repositories.dart';
import '../utils/uuid_v7.dart';

/// Outcome of a credit-card payment or credit-line draw.
class CreditCardActionResult {
  final String? entryUuid;
  final String? error;

  const CreditCardActionResult.success(String this.entryUuid) : error = null;
  const CreditCardActionResult.failure(String this.error) : entryUuid = null;

  bool get isSuccess => error == null;
}

/// Shared credit-card payment and credit-line draw use-cases for compact and
/// wide UIs.
class CreditCardActions {
  final LedgerRepository ledger;
  final AccountRepository accounts;
  final ScheduleRepository? schedules;
  final ScheduleCadenceRepository? cadences;
  final OccurrenceAllocationRepository? allocations;
  final CreditProfileRepository? creditProfiles;
  final CreditLimitHistoryRepository? creditLimitHistory;

  const CreditCardActions({
    required this.ledger,
    required this.accounts,
    this.schedules,
    this.cadences,
    this.allocations,
    this.creditProfiles,
    this.creditLimitHistory,
  });

  static int? _parseMinor(String raw, CurrencySpec spec) {
    final cleaned = raw.trim().replaceAll(',', '').replaceAll(spec.symbol, '');
    if (cleaned.isEmpty) return null;
    return Money.tryParse(cleaned, spec)?.minor;
  }

  /// Validates and posts a credit-card payment (principal + optional
  /// interest/fee), optionally updating the card's default interest rate and
  /// settling a selected `Bills & Dues` occurrence with zero double-logging.
  Future<CreditCardActionResult> payCard({
    required LedgerAccount card,
    required CurrencySpec spec,
    required String date,
    required String? fromWalletUuid,
    required String principalText,
    String feeText = '',
    String? interestExpenseAccountUuid,
    String memoText = '',
    bool updateCardDefaultRate = false,
    int? newInterestRateBps,
    CreditDueSettlementSelection? dueSettlement,
    CreditWaterfallPlan? waterfallPlan,
  }) async {
    final principal = _parseMinor(principalText, spec);
    final fee = _parseMinor(feeText, spec) ?? 0;
    if (principal == null || principal <= 0) {
      return const CreditCardActionResult.failure(
        'Enter a principal amount > 0.',
      );
    }
    if (fee < 0) {
      return const CreditCardActionResult.failure(
        'Interest / fee cannot be negative.',
      );
    }
    if (fee > 0 && interestExpenseAccountUuid == null) {
      return const CreditCardActionResult.failure(
        'Select an expense category for the interest/fee.',
      );
    }
    if (fromWalletUuid == null) {
      return const CreditCardActionResult.failure(
        'Select a wallet to pay from.',
      );
    }

    try {
      final allAccounts = await accounts.watchAll().first;
      final fromWallet =
          allAccounts.where((a) => a.uuid == fromWalletUuid).firstOrNull;
      if (fromWallet != null &&
          fromWallet.currencyCode.toUpperCase() !=
              card.currencyCode.toUpperCase()) {
        return CreditCardActionResult.failure(
          'Payment wallet (${fromWallet.currencyCode}) must match card currency (${card.currencyCode}).',
        );
      }
      final memo = memoText.trim();
      final entryUuid = await ledger.postCardPayment(
        date: date,
        fromAccountUuid: fromWalletUuid,
        cardAccountUuid: card.uuid,
        principalMinor: principal,
        interestFeeMinor: fee,
        interestExpenseAccountUuid: fee > 0 ? interestExpenseAccountUuid : null,
        currencyCode: spec.code,
        memo: memo.isEmpty ? 'Payment to ${card.name}' : memo,
      );
      if (waterfallPlan != null &&
          waterfallPlan.occurrenceAllocations.isNotEmpty &&
          allocations != null &&
          schedules != null) {
        await CreditPaymentReconciler.applyWaterfallPayment(
          allocationRepo: allocations!,
          scheduleRepo: schedules!,
          plan: waterfallPlan,
          entryUuid: entryUuid,
          paidDate: date,
        );
      } else if (dueSettlement != null && schedules != null) {
        final schedList = await schedules!.watchAll().first;
        final occList = await schedules!.watchAllOccurrences().first;
        final targetOcc = dueSettlement.occurrenceUuid == null
            ? null
            : occList
                .where((o) => o.uuid == dueSettlement.occurrenceUuid)
                .firstOrNull;
        if (allocations != null && targetOcc != null) {
          final paidTotal = principal + fee;
          final singlePlan = CreditWaterfallPlan(
            totalPaymentMinor: paidTotal,
            occurrenceAllocations: [
              OccurrenceAllocationPlanItem(
                occurrence: targetOcc,
                scheduleName: schedList
                        .where((s) => s.uuid == targetOcc.scheduleUuid)
                        .firstOrNull
                        ?.name ??
                    card.name,
                principalMinor: principal,
                interestMinor: fee,
                feeMinor: 0,
                isOverdue: targetOcc.dueDate.compareTo(date) < 0,
                isFuturePrepay: false,
              ),
            ],
            billedRevolvingAppliedMinor: 0,
            unbilledUsageOverflowMinor: 0,
          );
          await CreditPaymentReconciler.applyWaterfallPayment(
            allocationRepo: allocations!,
            scheduleRepo: schedules!,
            plan: singlePlan,
            entryUuid: entryUuid,
            paidDate: date,
          );
        } else {
          final cadenceList = cadences != null
              ? await cadences!.watchAll().first
              : const <ScheduleCadence>[];
          await CreditPaymentReconciler.applyOccurrenceSettlement(
            scheduleRepo: schedules!,
            schedules: schedList,
            occurrences: occList,
            cadences: cadenceList,
            selection: dueSettlement,
            entryUuid: entryUuid,
            paidTotalMinor: principal + fee,
            paidDate: date,
            currencyCode: spec.code,
          );
        }
      }
      if (updateCardDefaultRate && newInterestRateBps != card.interestRateBps) {
        await accounts.upsert(
          card.copyWith(
            interestRateBps: newInterestRateBps,
            clearInterestRateBps: newInterestRateBps == null,
          ),
        );
      }
      return CreditCardActionResult.success(entryUuid);
    } on LedgerException catch (e) {
      return CreditCardActionResult.failure(e.message);
    } catch (e) {
      return CreditCardActionResult.failure(
        e.toString().replaceFirst('Bad state: ', ''),
      );
    }
  }

  /// Validates and posts a credit-line draw into a destination wallet/bank,
  /// optionally updating the card's default interest rate.
  Future<CreditCardActionResult> drawToWallet({
    required LedgerAccount card,
    required CurrencySpec spec,
    required String date,
    required String? toWalletUuid,
    required String amountText,
    String memoText = '',
    bool updateCardDefaultRate = false,
    int? newInterestRateBps,
  }) async {
    final minor = _parseMinor(amountText, spec);
    if (minor == null || minor <= 0) {
      return const CreditCardActionResult.failure(
        'Enter a draw amount > 0.',
      );
    }
    if (toWalletUuid == null) {
      return const CreditCardActionResult.failure(
        'Select a wallet to deposit into.',
      );
    }

    try {
      final allAccounts = await accounts.watchAll().first;
      final toWallet =
          allAccounts.where((a) => a.uuid == toWalletUuid).firstOrNull;
      if (toWallet != null &&
          toWallet.currencyCode.toUpperCase() !=
              card.currencyCode.toUpperCase()) {
        return CreditCardActionResult.failure(
          'Destination wallet (${toWallet.currencyCode}) must match card currency (${card.currencyCode}).',
        );
      }
      final memo = memoText.trim();
      final entryUuid = await ledger.postTransfer(
        date: date,
        fromAccountUuid: card.uuid,
        toAccountUuid: toWalletUuid,
        amountMinor: minor,
        currencyCode: spec.code,
        memo: memo.isEmpty ? 'Draw from ${card.name}' : memo,
      );
      if (updateCardDefaultRate && newInterestRateBps != card.interestRateBps) {
        await accounts.upsert(
          card.copyWith(
            interestRateBps: newInterestRateBps,
            clearInterestRateBps: newInterestRateBps == null,
          ),
        );
      }
      return CreditCardActionResult.success(entryUuid);
    } on LedgerException catch (e) {
      return CreditCardActionResult.failure(e.message);
    } catch (e) {
      return CreditCardActionResult.failure(
        e.toString().replaceFirst('Bad state: ', ''),
      );
    }
  }

  /// Atomically adjusts a credit card or credit line's credit limit and records
  /// a [CreditLimitHistoryEntry]. Writes **zero** ledger entries or postings.
  Future<CreditCardActionResult> adjustCreditLimit({
    required LedgerAccount account,
    required int newLimitMinor,
    required CreditLimitChangeKind kind,
    required String effectiveDate,
    String? expiresOn,
    String? notes,
  }) async {
    if (account.nature != AccountNature.liability) {
      return const CreditCardActionResult.failure(
        'Credit limits can only be adjusted on liability accounts.',
      );
    }
    if (newLimitMinor <= 0) {
      return const CreditCardActionResult.failure(
        'New credit limit must be greater than zero.',
      );
    }
    final existingProfile =
        await creditProfiles?.getByAccountUuid(account.uuid);
    final previousLimitMinor =
        existingProfile?.creditLimitMinor ?? account.creditLimitMinor;
    if (previousLimitMinor != null && newLimitMinor == previousLimitMinor) {
      return const CreditCardActionResult.failure(
        'New credit limit must differ from the current limit.',
      );
    }
    final cleanExpiresOn =
        (kind == CreditLimitChangeKind.temporary &&
                expiresOn != null &&
                expiresOn.trim().isNotEmpty)
            ? expiresOn.trim()
            : null;
    if (cleanExpiresOn != null &&
        cleanExpiresOn.compareTo(effectiveDate) < 0) {
      return const CreditCardActionResult.failure(
        'Expiry date must be on or after the effective date.',
      );
    }

    try {
      final cleanNotes =
          (notes != null && notes.trim().isNotEmpty) ? notes.trim() : null;
      final updatedAccount = account.copyWith(
        creditLimitMinor: newLimitMinor,
      );
      final updatedProfile = (existingProfile ??
              CreditProfile(
                accountUuid: account.uuid,
                statementDay: account.statementDay,
                dueDay: account.dueDay,
                interestRateBps: account.interestRateBps,
                repaymentMode:
                    account.accountSubtype == AccountSubtype.installmentLoan
                        ? CreditRepaymentMode.scheduleOnly
                        : CreditRepaymentMode.hybrid,
              ))
          .copyWith(creditLimitMinor: newLimitMinor);
      final historyEntry = CreditLimitHistoryEntry(
        uuid: newUuidV7(),
        accountUuid: account.uuid,
        effectiveDate: effectiveDate,
        previousLimitMinor: previousLimitMinor,
        newLimitMinor: newLimitMinor,
        kind: kind,
        expiresOn: cleanExpiresOn,
        notes: cleanNotes,
      );

      if (creditLimitHistory != null) {
        await creditLimitHistory!.applyLimitAdjustment(
          updatedAccount: updatedAccount,
          updatedProfile: updatedProfile,
          historyEntry: historyEntry,
        );
      } else {
        await accounts.upsert(updatedAccount);
        await creditProfiles?.upsert(updatedProfile);
      }
      return CreditCardActionResult.success(historyEntry.uuid);
    } on LedgerException catch (e) {
      return CreditCardActionResult.failure(e.message);
    } catch (e) {
      return CreditCardActionResult.failure(
        e.toString().replaceFirst('Bad state: ', ''),
      );
    }
  }
}

final creditCardActionsProvider = Provider<CreditCardActions>(
  (ref) => CreditCardActions(
    ledger: ref.watch(ledgerRepositoryProvider),
    accounts: ref.watch(accountRepositoryProvider),
    schedules: ref.watch(scheduleRepositoryProvider),
    cadences: ref.watch(scheduleCadenceRepositoryProvider),
    allocations: ref.watch(occurrenceAllocationRepositoryProvider),
    creditProfiles: ref.watch(creditProfileRepositoryProvider),
    creditLimitHistory: ref.watch(creditLimitHistoryRepositoryProvider),
  ),
);
