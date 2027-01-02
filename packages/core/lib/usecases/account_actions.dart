// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:riverpod/riverpod.dart';

import '../cards/credit_card_cycle_calculator.dart';
import '../models/enums.dart';
import '../models/ledger_exceptions.dart';
import '../models/ledger_models.dart';
import '../models/masterdata_models.dart';
import '../money/money.dart';
import '../repos/providers.dart';
import '../repos/repositories.dart';
import '../utils/uuid_v7.dart';

/// Raw (still-textual) values collected by the account editor form.
///
/// The compact sheet and the wide dialog both fill one of these and hand it to
/// [AccountActions.saveAccount], so parsing and defaulting live in one place.
class AccountDraft {
  final LedgerAccount? existing;
  final AccountGroup group;
  final AccountSubtype? accountSubtype;
  final CreditRepaymentMode? repaymentMode;
  final String? providerUuid;
  final String currencyCode;
  final TaxTag taxTag;
  final bool showOnHome;
  final String colorHex;
  final String name;
  final String code;
  final String creditLimit;
  final String statementDay;
  final String dueDay;
  final String interestRate;
  final String lastFour;

  /// Comma-separated notification match keywords.
  final String keywords;

  const AccountDraft({
    this.existing,
    required this.group,
    this.accountSubtype,
    this.repaymentMode,
    this.providerUuid,
    required this.currencyCode,
    this.taxTag = TaxTag.none,
    this.showOnHome = true,
    required this.colorHex,
    required this.name,
    this.code = '',
    this.creditLimit = '',
    this.statementDay = '',
    this.dueDay = '',
    this.interestRate = '',
    this.lastFour = '',
    this.keywords = '',
  });
}

/// Result of posting an opening balance.
class OpeningBalanceResult {
  /// Amount that was posted, or `null` when [error] is set.
  final Money? posted;
  final String? error;

  const OpeningBalanceResult.success(Money this.posted) : error = null;
  const OpeningBalanceResult.failure(String this.error) : posted = null;

  bool get isSuccess => error == null;
}

/// Result of a balance reconciliation attempt.
class ReconcileOutcome {
  final String? error;

  const ReconcileOutcome.success() : error = null;
  const ReconcileOutcome.failure(String this.error);

  bool get isSuccess => error == null;
}

/// Shared account use-cases used by both compact and wide editors.
class AccountActions {
  final AccountRepository accounts;
  final LedgerRepository ledger;
  final CreditProfileRepository? creditProfiles;

  const AccountActions({
    required this.accounts,
    required this.ledger,
    this.creditProfiles,
  });

  static CurrencySpec specFor(
    List<CurrencyRecord> currencies,
    String currencyCode,
  ) =>
      currencies
          .where((c) => c.code == currencyCode)
          .firstOrNull
          ?.toSpec() ??
      CurrencySpec.php;

  static String? _blankToNull(String value) {
    final t = value.trim();
    return t.isEmpty ? null : t;
  }

  // -------------------------------------------------------------------------
  // Account editor
  // -------------------------------------------------------------------------

  /// Builds a [LedgerAccount] from [draft] (preserving the immutable fields of
  /// `draft.existing`) without persisting it.
  LedgerAccount buildAccount(
    AccountDraft draft,
    List<CurrencyRecord> currencies,
  ) {
    final spec = specFor(currencies, draft.currencyCode);
    final limitText = draft.creditLimit.trim();
    final creditLimitMinor =
        limitText.isEmpty ? null : Money.tryParse(limitText, spec)?.minor;
    final keywords = draft.keywords
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList(growable: false);
    final e = draft.existing;
    return LedgerAccount(
      uuid: e?.uuid ?? newUuidV7(),
      parentUuid: e?.parentUuid,
      providerUuid: draft.providerUuid,
      accountGroupUuid: draft.group.uuid,
      currencyCode: draft.currencyCode,
      code: _blankToNull(draft.code),
      name: draft.name.trim(),
      nature: draft.group.nature,
      accountSubtype: draft.accountSubtype ??
          e?.accountSubtype ??
          AccountSubtype.defaultForNature(draft.group.nature),
      taxTag: draft.taxTag,
      creditLimitMinor: creditLimitMinor,
      statementDay: int.tryParse(draft.statementDay.trim()),
      dueDay: int.tryParse(draft.dueDay.trim()),
      interestRateBps:
          CreditCardCycleCalculator.parseInterestRateBps(draft.interestRate),
      iconKey: e?.iconKey,
      colorHex: draft.colorHex,
      lastFourDigits: _blankToNull(draft.lastFour),
      matchKeywords: keywords,
      hasQrImage: e?.hasQrImage ?? false,
      qrPayload: e?.qrPayload,
      qrAccountName: e?.qrAccountName,
      qrAccountNumber: e?.qrAccountNumber,
      showOnHome: draft.showOnHome,
      sortOrder: e?.sortOrder ?? 100,
      isSystem: e?.isSystem ?? false,
      archived: e?.archived ?? false,
    );
  }

  Future<LedgerAccount> saveAccount(
    AccountDraft draft,
    List<CurrencyRecord> currencies,
  ) async {
    final account = buildAccount(draft, currencies);
    await accounts.upsert(account);
    if (account.nature == AccountNature.liability && creditProfiles != null) {
      final existingProfile =
          await creditProfiles!.getByAccountUuid(account.uuid);
      final mode = draft.repaymentMode ??
          existingProfile?.repaymentMode ??
          (account.effectiveSubtype == AccountSubtype.creditCard
              ? CreditRepaymentMode.statementRevolving
              : account.effectiveSubtype == AccountSubtype.installmentLoan
                  ? CreditRepaymentMode.scheduleOnly
                  : CreditRepaymentMode.hybrid);
      await creditProfiles!.upsert(
        CreditProfile(
          accountUuid: account.uuid,
          creditLimitMinor: account.creditLimitMinor,
          statementDay: account.statementDay,
          dueDay: account.dueDay,
          interestRateBps: account.interestRateBps,
          repaymentMode: mode,
        ),
      );
    }
    return account;
  }

  // -------------------------------------------------------------------------
  // Opening balance
  // -------------------------------------------------------------------------

  Future<OpeningBalanceResult> postOpeningBalance({
    required LedgerAccount account,
    required CurrencySpec spec,
    required String amountText,
    required String dateText,
    DateTime? now,
  }) async {
    final parsed = Money.tryParse(amountText, spec);
    if (parsed == null || parsed.minor == 0) {
      return const OpeningBalanceResult.failure('Enter a non-zero amount');
    }
    final date = dateText.trim().isEmpty
        ? CurrentLocalDateNotifier.formatDate(now ?? DateTime.now())
        : dateText.trim();
    await ledger.postOpeningBalance(
      accountUuid: account.uuid,
      amountMinor: parsed.minor,
      currencyCode: account.currencyCode,
      date: date,
    );
    return OpeningBalanceResult.success(parsed);
  }

  // -------------------------------------------------------------------------
  // Balance reconciliation
  // -------------------------------------------------------------------------

  /// Resolves the typed per-wallet amounts into transfer legs.
  ///
  /// With a single selected wallet an empty/invalid amount falls back to the
  /// whole [absDeltaMinor]; with several wallets only positive amounts count.
  static List<ReconciliationTransferLeg> buildTransferLegs({
    required Iterable<String> selectedIds,
    required String Function(String accountUuid) amountTextFor,
    required int absDeltaMinor,
    required CurrencySpec spec,
  }) {
    final ids = selectedIds.toList(growable: false);
    if (ids.isEmpty) return const [];
    if (ids.length == 1) {
      final onlyId = ids.first;
      final typed = Money.tryParse(amountTextFor(onlyId), spec)?.minor;
      return [
        ReconciliationTransferLeg(
          accountUuid: onlyId,
          amountMinor: (typed != null && typed > 0) ? typed : absDeltaMinor,
        ),
      ];
    }
    final legs = <ReconciliationTransferLeg>[];
    for (final id in ids) {
      final minor = Money.tryParse(amountTextFor(id), spec)?.minor ?? 0;
      if (minor > 0) {
        legs.add(ReconciliationTransferLeg(accountUuid: id, amountMinor: minor));
      }
    }
    return legs;
  }

  /// Amount still unassigned for [accountUuid] once the other selected wallets'
  /// typed amounts are subtracted from [absDeltaMinor] (never negative).
  static int remainingForLeg({
    required String accountUuid,
    required Iterable<String> selectedIds,
    required String Function(String accountUuid) amountTextFor,
    required int absDeltaMinor,
    required CurrencySpec spec,
  }) {
    var otherSum = 0;
    for (final id in selectedIds) {
      if (id == accountUuid) continue;
      otherSum += Money.tryParse(amountTextFor(id), spec)?.minor ?? 0;
    }
    final remaining = absDeltaMinor - otherSum;
    return remaining > 0 ? remaining : 0;
  }

  /// Default counter (income) account for interest reconciliations:
  /// prefers one named "interest", then "other", then any income account.
  static String? defaultCounterFor({
    required BalanceReconciliationReason reason,
    required bool isInflow,
    required List<LedgerAccount> incomeAccounts,
  }) {
    if (reason != BalanceReconciliationReason.interest || !isInflow) return null;
    final interest = incomeAccounts
        .where((a) => a.name.toLowerCase().contains('interest'))
        .firstOrNull;
    if (interest != null) return interest.uuid;
    final other = incomeAccounts
        .where((a) => a.name.toLowerCase().contains('other'))
        .firstOrNull;
    if (other != null) return other.uuid;
    return incomeAccounts.firstOrNull?.uuid;
  }

  /// Validates and posts a reconciliation entry. Never throws for domain
  /// problems; they come back as [ReconcileOutcome.failure].
  Future<ReconcileOutcome> reconcile({
    required LedgerAccount account,
    required CurrencySpec spec,
    required int currentBalanceMinor,
    required int? targetBalanceMinor,
    required String dateIso,
    required BalanceReconciliationReason reason,
    required String? resolvedCounterUuid,
    required Iterable<String> selectedLegIds,
    required String Function(String accountUuid) legAmountTextFor,
    String? memo,
  }) async {
    if (targetBalanceMinor == null) {
      return const ReconcileOutcome.failure(
        'Enter the actual amount from your bank or wallet',
      );
    }
    final deltaMinor = targetBalanceMinor - currentBalanceMinor;
    if (deltaMinor == 0) {
      return const ReconcileOutcome.failure(
        'Already matches — no adjustment needed',
      );
    }

    var transferLegs = const <ReconciliationTransferLeg>[];
    if (reason == BalanceReconciliationReason.transfer) {
      if (selectedLegIds.isEmpty) {
        return const ReconcileOutcome.failure(
          'Select at least one wallet or bank',
        );
      }
      transferLegs = buildTransferLegs(
        selectedIds: selectedLegIds,
        amountTextFor: legAmountTextFor,
        absDeltaMinor: deltaMinor.abs(),
        spec: spec,
      );
      final legSum = transferLegs.fold<int>(0, (s, l) => s + l.amountMinor);
      if (legSum != deltaMinor.abs()) {
        return ReconcileOutcome.failure(
          'Selected wallet amounts (${Money(legSum, spec.code).format(spec)}) '
          'must equal ${Money(deltaMinor.abs(), spec.code).format(spec)}',
        );
      }
    }

    if (account.nature == AccountNature.liability &&
        (reason == BalanceReconciliationReason.unloggedItems ||
            reason == BalanceReconciliationReason.interest) &&
        (resolvedCounterUuid == null || resolvedCounterUuid.isEmpty)) {
      return const ReconcileOutcome.failure(
        'Select an expense or income category for this liability adjustment, or choose Starting Balance.',
      );
    }

    try {
      await ledger.reconcileAccountBalance(
        accountUuid: account.uuid,
        targetBalanceMinor: targetBalanceMinor,
        currencyCode: account.currencyCode,
        date: dateIso,
        reason: reason,
        counterAccountUuid: (reason == BalanceReconciliationReason.startingBalance ||
                reason == BalanceReconciliationReason.transfer)
            ? null
            : resolvedCounterUuid,
        transferLegs: transferLegs,
        memo: _blankToNull(memo ?? ''),
      );
      return const ReconcileOutcome.success();
    } on LedgerException catch (e) {
      return ReconcileOutcome.failure(e.message);
    } catch (e) {
      return ReconcileOutcome.failure(e.toString());
    }
  }
}

final accountActionsProvider = Provider<AccountActions>(
  (ref) => AccountActions(
    accounts: ref.watch(accountRepositoryProvider),
    ledger: ref.watch(ledgerRepositoryProvider),
    creditProfiles: ref.watch(creditProfileRepositoryProvider),
  ),
);
