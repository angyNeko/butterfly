// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:riverpod/riverpod.dart';

import '../cards/credit_payment_reconciler.dart';
import '../models/ledger_exceptions.dart';
import '../models/masterdata_models.dart';
import '../money/money.dart';
import '../repos/providers.dart';
import '../repos/repositories.dart';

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

  const CreditCardActions({
    required this.ledger,
    required this.accounts,
    this.schedules,
    this.cadences,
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
      if (dueSettlement != null && schedules != null) {
        final schedList = await schedules!.watchAll().first;
        final occList = await schedules!.watchAllOccurrences().first;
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
}

final creditCardActionsProvider = Provider<CreditCardActions>(
  (ref) => CreditCardActions(
    ledger: ref.watch(ledgerRepositoryProvider),
    accounts: ref.watch(accountRepositoryProvider),
    schedules: ref.watch(scheduleRepositoryProvider),
    cadences: ref.watch(scheduleCadenceRepositoryProvider),
  ),
);
