// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'entity_models.dart';
import 'enums.dart';
import 'ledger_models.dart';
import 'masterdata_models.dart';

bool _mapEquals<K, V>(Map<K, V> a, Map<K, V> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (final entry in a.entries) {
    if (!b.containsKey(entry.key) || b[entry.key] != entry.value) {
      return false;
    }
  }
  return true;
}

/// Derived balance for an account computed strictly from posted `postings`.
class AccountBalance {
  final LedgerAccount account;

  /// Normal balance in integer minor units:
  /// - `asset` / `expense`: `SUM(debit - credit)`
  /// - `liability` / `equity` / `income`: `SUM(credit - debit)` (positive = owed)
  final int balanceMinor;

  const AccountBalance({
    required this.account,
    required this.balanceMinor,
  });

  /// Remaining credit limit for credit cards (`creditLimitMinor - balanceMinor`).
  int? get availableCreditMinor {
    final limit = account.creditLimitMinor;
    if (limit == null || account.nature != AccountNature.liability) {
      return null;
    }
    return limit - balanceMinor;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AccountBalance &&
          account == other.account &&
          balanceMinor == other.balanceMinor;

  @override
  int get hashCode => Object.hash(account, balanceMinor);
}

/// Segregated liquid money totals across Cash, E-Wallet, and Bank accounts
/// in a single currency, along with distribution shares.
class LiquidMoneyDistribution {
  final int cashMinor;
  final int eWalletMinor;
  final int bankMinor;
  final int cashCount;
  final int eWalletCount;
  final int bankCount;

  const LiquidMoneyDistribution({
    required this.cashMinor,
    required this.eWalletMinor,
    required this.bankMinor,
    required this.cashCount,
    required this.eWalletCount,
    required this.bankCount,
  });

  static const empty = LiquidMoneyDistribution(
    cashMinor: 0,
    eWalletMinor: 0,
    bankMinor: 0,
    cashCount: 0,
    eWalletCount: 0,
    bankCount: 0,
  );

  int get totalMinor => cashMinor + eWalletMinor + bankMinor;
  int get totalCount => cashCount + eWalletCount + bankCount;

  /// Sum of non-negative bucket balances used as the denominator for visual
  /// distribution shares.
  int get positiveTotalMinor =>
      (cashMinor > 0 ? cashMinor : 0) +
      (eWalletMinor > 0 ? eWalletMinor : 0) +
      (bankMinor > 0 ? bankMinor : 0);

  double shareFraction(int bucketMinor) {
    final denom = positiveTotalMinor;
    if (denom <= 0 || bucketMinor <= 0) return 0.0;
    return (bucketMinor / denom).clamp(0.0, 1.0);
  }

  double get cashShare => shareFraction(cashMinor);
  double get eWalletShare => shareFraction(eWalletMinor);
  double get bankShare => shareFraction(bankMinor);
}

/// Computes the segregated [LiquidMoneyDistribution] (Cash, E-Wallet, Bank)
/// for active liquid accounts matching [currencyCode].
LiquidMoneyDistribution computeLiquidMoneyDistribution({
  required List<AccountBalance> balances,
  required Map<String, AccountGroup> groupById,
  required String currencyCode,
}) {
  final upperCcy = currencyCode.toUpperCase();
  var cashMinor = 0;
  var eWalletMinor = 0;
  var bankMinor = 0;
  var cashCount = 0;
  var eWalletCount = 0;
  var bankCount = 0;

  for (final bal in balances) {
    if (bal.account.currencyCode.toUpperCase() != upperCcy) continue;
    final bucket = liquidMoneyBucketForAccount(bal.account, groupById);
    if (bucket == null) continue;
    switch (bucket) {
      case LiquidMoneyBucket.cash:
        cashMinor += bal.balanceMinor;
        cashCount++;
      case LiquidMoneyBucket.eWallet:
        eWalletMinor += bal.balanceMinor;
        eWalletCount++;
      case LiquidMoneyBucket.bank:
        bankMinor += bal.balanceMinor;
        bankCount++;
    }
  }

  return LiquidMoneyDistribution(
    cashMinor: cashMinor,
    eWalletMinor: eWalletMinor,
    bankMinor: bankMinor,
    cashCount: cashCount,
    eWalletCount: eWalletCount,
    bankCount: bankCount,
  );
}

/// Derived AR/AP totals for a person computed strictly from `SYS_AR` / `SYS_AP` postings.
class PersonBalance {
  final Person person;
  final String currencyCode;

  /// Amount this person owes Me (`SYS_AR`: `SUM(debit - credit)`).
  final int receivableMinor;

  /// Amount I owe this person (`SYS_AP`: `SUM(credit - debit)`).
  final int payableMinor;

  const PersonBalance({
    required this.person,
    required this.currencyCode,
    required this.receivableMinor,
    required this.payableMinor,
  });

  /// Positive means they owe Me net; negative means I owe them net.
  int get netMinor => receivableMinor - payableMinor;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PersonBalance &&
          person == other.person &&
          currencyCode == other.currencyCode &&
          receivableMinor == other.receivableMinor &&
          payableMinor == other.payableMinor;

  @override
  int get hashCode =>
      Object.hash(person, currencyCode, receivableMinor, payableMinor);
}

/// An open, partially or fully unreconciled AR/AP posting for settlement UI.
class OpenReceivablePosting {
  final String postingUuid;
  final String entryUuid;
  final String entryDate;
  final String? memo;
  final String? merchantName;
  final String personUuid;
  final String accountUuid;
  final bool isReceivable;
  final int originalMinor;
  final int reconciledMinor;
  final String currencyCode;
  final String? dueDate;

  const OpenReceivablePosting({
    required this.postingUuid,
    required this.entryUuid,
    required this.entryDate,
    this.memo,
    this.merchantName,
    required this.personUuid,
    required this.accountUuid,
    required this.isReceivable,
    required this.originalMinor,
    required this.reconciledMinor,
    required this.currencyCode,
    this.dueDate,
  });

  int get remainingMinor => originalMinor - reconciledMinor;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is OpenReceivablePosting &&
          postingUuid == other.postingUuid &&
          entryUuid == other.entryUuid &&
          entryDate == other.entryDate &&
          memo == other.memo &&
          merchantName == other.merchantName &&
          personUuid == other.personUuid &&
          accountUuid == other.accountUuid &&
          isReceivable == other.isReceivable &&
          originalMinor == other.originalMinor &&
          reconciledMinor == other.reconciledMinor &&
          currencyCode == other.currencyCode &&
          dueDate == other.dueDate;

  @override
  int get hashCode => Object.hash(
        postingUuid,
        entryUuid,
        entryDate,
        memo,
        merchantName,
        personUuid,
        accountUuid,
        isReceivable,
        originalMinor,
        reconciledMinor,
        currencyCode,
        dueDate,
      );
}

/// Derived discretionary spend summary excluding `exclude_from_daily_gauge` tags,
/// tax/statutory accounts, and `SYS_ROUNDING`.
class DailySpendSummary {
  final String startDate;
  final String endDate;
  final String currencyCode;
  final int totalMinor;
  final Map<String, int> byDateMinor;
  final Map<String, int> byAccountUuidMinor;

  /// Discretionary expenses paid via a liability account (e.g. Credit Card
  /// swipes) during [startDate]..[endDate] (independent of [scope]).
  final int creditSpendMinor;

  /// Discretionary expenses paid from physical Cash accounts during
  /// [startDate]..[endDate].
  final int cashSpendMinor;

  /// Discretionary expenses paid from E-Wallet accounts during
  /// [startDate]..[endDate].
  final int eWalletSpendMinor;

  /// Discretionary expenses paid from Bank accounts during
  /// [startDate]..[endDate].
  final int bankSpendMinor;

  /// Principal payments from liquid assets toward liabilities (Credit Cards,
  /// BNPL, Loans) during [startDate]..[endDate] (always excluded from daily
  /// limit, surfaced in the companion status strip).
  final int debtPaymentsMinor;

  /// Scope applied when computing [totalMinor], [byDateMinor], and
  /// [byAccountUuidMinor].
  final DailySpendScope scope;

  const DailySpendSummary({
    required this.startDate,
    required this.endDate,
    required this.currencyCode,
    required this.totalMinor,
    this.byDateMinor = const {},
    this.byAccountUuidMinor = const {},
    this.creditSpendMinor = 0,
    this.cashSpendMinor = 0,
    this.eWalletSpendMinor = 0,
    this.bankSpendMinor = 0,
    this.debtPaymentsMinor = 0,
    this.scope = DailySpendScope.all,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DailySpendSummary &&
          startDate == other.startDate &&
          endDate == other.endDate &&
          currencyCode == other.currencyCode &&
          totalMinor == other.totalMinor &&
          _mapEquals(byDateMinor, other.byDateMinor) &&
          _mapEquals(byAccountUuidMinor, other.byAccountUuidMinor) &&
          creditSpendMinor == other.creditSpendMinor &&
          cashSpendMinor == other.cashSpendMinor &&
          eWalletSpendMinor == other.eWalletSpendMinor &&
          bankSpendMinor == other.bankSpendMinor &&
          debtPaymentsMinor == other.debtPaymentsMinor &&
          scope == other.scope;

  @override
  int get hashCode => Object.hash(
        startDate,
        endDate,
        currencyCode,
        totalMinor,
        Object.hashAll(byDateMinor.entries),
        Object.hashAll(byAccountUuidMinor.entries),
        creditSpendMinor,
        cashSpendMinor,
        eWalletSpendMinor,
        bankSpendMinor,
        debtPaymentsMinor,
        scope,
      );
}

enum MonthlyDueSource { posting, schedule }

/// Unified due item for a given month (from open dated postings or active schedules).
class MonthlyDueItem {
  final String id;
  final String title;
  final String dueDate;
  final int amountMinor;
  final String currencyCode;
  final MonthlyDueSource source;
  final String? scheduleUuid;
  final String? occurrenceUuid;
  final String? linkedEntryUuid;
  final int? sequence;
  final ScheduleTimingMode? timingMode;
  final String? postingUuid;
  final String? providerUuid;
  final String? merchantUuid;
  final String? accountUuid;
  final bool isPaid;
  final bool isSkipped;
  final int? remainingCycles;
  final bool isVariableAmount;
  final int? rollingAverageSampleCount;

  const MonthlyDueItem({
    required this.id,
    required this.title,
    required this.dueDate,
    required this.amountMinor,
    required this.currencyCode,
    required this.source,
    this.scheduleUuid,
    this.occurrenceUuid,
    this.linkedEntryUuid,
    this.sequence,
    this.timingMode,
    this.postingUuid,
    this.providerUuid,
    this.merchantUuid,
    this.accountUuid,
    this.isPaid = false,
    this.isSkipped = false,
    this.remainingCycles,
    this.isVariableAmount = false,
    this.rollingAverageSampleCount,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MonthlyDueItem &&
          id == other.id &&
          title == other.title &&
          dueDate == other.dueDate &&
          amountMinor == other.amountMinor &&
          currencyCode == other.currencyCode &&
          source == other.source &&
          scheduleUuid == other.scheduleUuid &&
          occurrenceUuid == other.occurrenceUuid &&
          linkedEntryUuid == other.linkedEntryUuid &&
          sequence == other.sequence &&
          timingMode == other.timingMode &&
          postingUuid == other.postingUuid &&
          providerUuid == other.providerUuid &&
          merchantUuid == other.merchantUuid &&
          accountUuid == other.accountUuid &&
          isPaid == other.isPaid &&
          isSkipped == other.isSkipped &&
          remainingCycles == other.remainingCycles &&
          isVariableAmount == other.isVariableAmount &&
          rollingAverageSampleCount == other.rollingAverageSampleCount;

  @override
  int get hashCode => Object.hashAll([
        id,
        title,
        dueDate,
        amountMinor,
        currencyCode,
        source,
        scheduleUuid,
        occurrenceUuid,
        linkedEntryUuid,
        sequence,
        timingMode,
        postingUuid,
        providerUuid,
        merchantUuid,
        accountUuid,
        isPaid,
        isSkipped,
        remainingCycles,
        isVariableAmount,
        rollingAverageSampleCount,
      ]);
}

/// Philippine Tax & Statutory year-to-date rollup derived from `accounts.tax_tag`.
class TaxYtdSummary {
  final int year;
  final String currencyCode;
  final int taxableIncomeMinor;
  final int nonTaxableIncomeMinor;
  final int withholdingTaxMinor;
  final int statutoryDeductionsMinor;

  const TaxYtdSummary({
    required this.year,
    required this.currencyCode,
    this.taxableIncomeMinor = 0,
    this.nonTaxableIncomeMinor = 0,
    this.withholdingTaxMinor = 0,
    this.statutoryDeductionsMinor = 0,
  });

  int get grossIncomeMinor => taxableIncomeMinor + nonTaxableIncomeMinor;
  int get totalDeductionsMinor => withholdingTaxMinor + statutoryDeductionsMinor;
  int get netTakeHomeMinor => grossIncomeMinor - totalDeductionsMinor;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TaxYtdSummary &&
          year == other.year &&
          currencyCode == other.currencyCode &&
          taxableIncomeMinor == other.taxableIncomeMinor &&
          nonTaxableIncomeMinor == other.nonTaxableIncomeMinor &&
          withholdingTaxMinor == other.withholdingTaxMinor &&
          statutoryDeductionsMinor == other.statutoryDeductionsMinor;

  @override
  int get hashCode => Object.hash(
        year,
        currencyCode,
        taxableIncomeMinor,
        nonTaxableIncomeMinor,
        withholdingTaxMinor,
        statutoryDeductionsMinor,
      );
}

/// Full journal entry hydration for detail sheets and activity feeds.
class EntryWithDetails {
  final LedgerEntry entry;
  final List<LedgerPosting> postings;
  final List<ReceiptItem> receiptItems;
  final List<Attachment> attachments;
  final String? merchantName;

  const EntryWithDetails({
    required this.entry,
    required this.postings,
    this.receiptItems = const [],
    this.attachments = const [],
    this.merchantName,
  });

  int get totalDebitMinor =>
      postings.fold(0, (sum, p) => sum + p.debitMinor);

  /// Returns true when this entry is a card, BNPL, or loan principal repayment
  /// (a transfer that credits at least one non-system asset wallet and debits
  /// at least one non-system liability account).
  bool isDebtPayment(Map<String, LedgerAccount> accountsById) {
    if (entry.kind != EntryKind.transfer) return false;
    var hasAssetCredit = false;
    var hasLiabilityDebit = false;
    for (final p in postings) {
      final acc = accountsById[p.accountUuid];
      if (acc == null || acc.isSystem) continue;
      if (acc.nature == AccountNature.asset && p.creditMinor > 0) {
        hasAssetCredit = true;
      } else if (acc.nature == AccountNature.liability && p.debitMinor > 0) {
        hasLiabilityDebit = true;
      }
    }
    return hasAssetCredit && hasLiabilityDebit;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is EntryWithDetails &&
          entry == other.entry &&
          merchantName == other.merchantName &&
          postings.length == other.postings.length &&
          receiptItems.length == other.receiptItems.length &&
          attachments.length == other.attachments.length;

  @override
  int get hashCode => Object.hash(
        entry,
        merchantName,
        Object.hashAll(postings),
        Object.hashAll(receiptItems),
        Object.hashAll(attachments),
      );
}

bool _fxMapEquals(Map<String, double> a, Map<String, double> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (final entry in a.entries) {
    if (b[entry.key] != entry.value) return false;
  }
  return true;
}

/// Non-ledger local app preferences stored outside the 20 Drift tables.
/// Saved 1-tap quick-log expense preset (e.g., "PUV Fare · ₱15 · Cash").
class QuickExpenseTemplate {
  final String id;
  final String label;
  final int amountMinor;
  final String currencyCode;
  final String? paymentAccountUuid;
  final String? expenseAccountUuid;
  final String? memo;

  const QuickExpenseTemplate({
    required this.id,
    required this.label,
    this.amountMinor = 0,
    this.currencyCode = 'PHP',
    this.paymentAccountUuid,
    this.expenseAccountUuid,
    this.memo,
  });

  Map<String, Object?> toJson() => {
        'id': id,
        'label': label,
        'amountMinor': amountMinor,
        'currencyCode': currencyCode,
        if (paymentAccountUuid != null) 'paymentAccountUuid': paymentAccountUuid,
        if (expenseAccountUuid != null) 'expenseAccountUuid': expenseAccountUuid,
        if (memo != null && memo!.isNotEmpty) 'memo': memo,
      };

  factory QuickExpenseTemplate.fromJson(Map<String, dynamic> json) =>
      QuickExpenseTemplate(
        id: (json['id'] as String?) ?? '',
        label: (json['label'] as String?) ?? '',
        amountMinor: (json['amountMinor'] as num?)?.toInt() ?? 0,
        currencyCode: (json['currencyCode'] as String?) ?? 'PHP',
        paymentAccountUuid: json['paymentAccountUuid'] as String?,
        expenseAccountUuid: json['expenseAccountUuid'] as String?,
        memo: json['memo'] as String?,
      );

  static String encodeList(List<QuickExpenseTemplate> items) =>
      jsonEncode([for (final item in items) item.toJson()]);

  static List<QuickExpenseTemplate> decodeList(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return [
        for (final entry in decoded)
          if (entry is Map)
            QuickExpenseTemplate.fromJson(Map<String, dynamic>.from(entry)),
      ];
    } catch (_) {
      return const [];
    }
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is QuickExpenseTemplate &&
          id == other.id &&
          label == other.label &&
          amountMinor == other.amountMinor &&
          currencyCode == other.currencyCode &&
          paymentAccountUuid == other.paymentAccountUuid &&
          expenseAccountUuid == other.expenseAccountUuid &&
          memo == other.memo;

  @override
  int get hashCode => Object.hash(
        id,
        label,
        amountMinor,
        currencyCode,
        paymentAccountUuid,
        expenseAccountUuid,
        memo,
      );
}

bool _quickTemplateListEquals(
  List<QuickExpenseTemplate> a,
  List<QuickExpenseTemplate> b,
) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

class AppPreferences {
  final AppThemePreference themeMode;

  /// Daily discretionary spend gauge target in minor units (default ₱500.00).
  final int dailySpendLimitMinor;

  /// Effective-dated history of daily spend limits (`YYYY-MM-DD` -> minor units)
  /// so past days are evaluated against the limit that was active on that date.
  final Map<String, int> dailyLimitHistory;
  final String appDisplayName;
  final String activeCurrencyCode;
  final bool notificationCaptureEnabled;
  final int? lastStatusBarScanEpochMs;

  /// Cached or user-edited FX rates keyed by `'FROM->TO'` (e.g. `'USD->PHP': 58.50`).
  final Map<String, double> fxRates;

  /// Epoch milliseconds when [fxRates] were last fetched or edited.
  final int? fxRatesUpdatedEpochMs;

  /// ISO weekday (`DateTime.monday` = 1 .. `DateTime.sunday` = 7) that starts
  /// the user's week (default Monday).
  final int weekStartDay;

  /// Last payment wallet used when logging an expense or refund.
  final String? lastUsedPaymentAccountUuid;

  /// Saved 1-tap quick-log expense presets (e.g., cash-only PUV fares).
  final List<QuickExpenseTemplate> quickExpenseTemplates;

  /// Controls whether the Home Daily Spending gauge and HyperIsland count
  /// Cash + Credit swipes (`all`, default) or Cash & E-Wallet only (`liquidOnly`).
  final DailySpendScope dailySpendScope;

  /// Default reporting lens for Daily, Weekly, and Monthly reports
  /// (`cashFlow` by default).
  final ReportLedgerLens defaultReportLens;

  /// Whether the user has completed (or auto-bypassed) the First-Time Setup
  /// onboarding wizard.
  final bool hasCompletedOnboarding;

  /// Optional per-ISO-weekday (`1 = Mon .. 7 = Sun`) daily discretionary spend
  /// budgets in minor units (e.g. `1: 0` and `6: 0` for silent Mon/Sat days).
  /// When empty, falls back to the active Cash Forecast scenario / flat daily
  /// limit.
  final Map<int, int> weekdayBudgetCapsMinor;

  /// Local hour of day (`0..23`, default `5` = 5:00 AM) when the daily
  /// projection-based limit suggestion cycle resets and recalculates.
  /// Keeps midnight–4:59 AM OT spending on the previous check-in cycle.
  final int dailyLimitResetHour;

  /// Budget-cycle ISO date (`YYYY-MM-DD`, computed using [dailyLimitResetHour])
  /// on which the user last confirmed (`Accept`, `Adjust`, or `Keep`) their
  /// daily limit, ensuring the prompt appears at most once per day.
  final String? lastDailyLimitConfirmedCycleDate;

  /// Explicit per-day approved/actual daily limits (`YYYY-MM-DD` -> minor units)
  /// representing **Variable 3 (Actual Limit for the Day)**.
  ///
  /// When a date is present here, it takes precedence over Variable 1 (User
  /// Limit: [weekdayBudgetCapsMinor] / [dailySpendLimitMinor]) for that exact
  /// day — and is logged/used for the Home gauge, widgets, and Overspend Report.
  /// When absent, the day automatically falls back to Variable 1 (User Limit).
  final Map<String, int> approvedDailyLimitsByDate;

  const AppPreferences({
    this.themeMode = AppThemePreference.system,
    this.dailySpendLimitMinor = 50000,
    this.dailyLimitHistory = const {},
    this.appDisplayName = 'Red Cracker',
    this.activeCurrencyCode = 'PHP',
    this.notificationCaptureEnabled = true,
    this.lastStatusBarScanEpochMs,
    this.fxRates = const {},
    this.fxRatesUpdatedEpochMs,
    this.weekStartDay = DateTime.monday,
    this.lastUsedPaymentAccountUuid,
    this.quickExpenseTemplates = const [],
    this.dailySpendScope = DailySpendScope.all,
    this.defaultReportLens = ReportLedgerLens.cashFlow,
    this.hasCompletedOnboarding = false,
    this.weekdayBudgetCapsMinor = const {},
    this.dailyLimitResetHour = 5,
    this.lastDailyLimitConfirmedCycleDate,
    this.approvedDailyLimitsByDate = const {},
  });

  /// **Variable 1 (User Limit)** for [date]: resolves the user's configured
  /// baseline limit for that weekday (`weekdayBudgetCapsMinor[date.weekday]`)
  /// when per-weekday limits are set, or [dailySpendLimitMinor] otherwise.
  /// Never overwritten by daily suggestion approvals.
  int userDailyLimitForDate(DateTime date) {
    if (weekdayBudgetCapsMinor.isNotEmpty) {
      return weekdayBudgetCapsMinor[date.weekday] ?? 0;
    }
    return dailySpendLimitMinor;
  }

  /// **Variable 3 (Actual Limit for the Day)** for [date]: returns the
  /// explicitly approved limit for that date if present in
  /// [approvedDailyLimitsByDate], otherwise falls back to **Variable 1
  /// (User Limit)** ([userDailyLimitForDate]).
  ///
  /// When [useBudgetCycleOffset] is true (default), respects
  /// [dailyLimitResetHour] (e.g. 5:00 AM) when matching today's approved cycle.
  int actualDailyLimitForDate(DateTime date, {bool useBudgetCycleOffset = false}) {
    final target = useBudgetCycleOffset && date.hour < dailyLimitResetHour
        ? DateTime(date.year, date.month, date.day - 1)
        : DateTime(date.year, date.month, date.day);
    final iso =
        '${target.year.toString().padLeft(4, '0')}-${target.month.toString().padLeft(2, '0')}-${target.day.toString().padLeft(2, '0')}';
    return dailyLimitForDate(iso);
  }

  /// Resolves the **Actual Daily Limit (Variable 3)** in minor units effective
  /// on [isoDate] (`YYYY-MM-DD`):
  /// 1. Explicit per-day approved limit ([approvedDailyLimitsByDate])
  /// 2. Per-weekday User Limit ([weekdayBudgetCapsMinor]) if configured
  /// 3. Effective-dated flat User Limit history ([dailyLimitHistory] /
  ///    [dailySpendLimitMinor]).
  int dailyLimitForDate(String isoDate) {
    return resolveDailyLimitForDate(
      isoDate: isoDate,
      currentLimitMinor: dailySpendLimitMinor,
      history: dailyLimitHistory,
      weekdayBudgetCapsMinor: weekdayBudgetCapsMinor,
      approvedDailyLimitsByDate: approvedDailyLimitsByDate,
    );
  }

  /// Updates [dailySpendLimitMinor] and records an effective-dated entry in
  /// [dailyLimitHistory] for [effectiveDate] (defaults to today).
  ///
  /// When [dailyLimitHistory] is empty and the limit is changing, seeds the
  /// previous limit at `'1970-01-01'` so past days before [effectiveDate]
  /// retain the old limit instead of retroactively using the new one.
  AppPreferences withDailySpendLimit(
    int newLimitMinor, {
    DateTime? effectiveDate,
  }) {
    final safeMinor = newLimitMinor < 0 ? 0 : newLimitMinor;
    final dt = effectiveDate ?? DateTime.now();
    final iso =
        '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
    final nextHistory = Map<String, int>.from(dailyLimitHistory);
    if (nextHistory.isEmpty && dailySpendLimitMinor != safeMinor) {
      nextHistory['1970-01-01'] = dailySpendLimitMinor;
    }
    nextHistory[iso] = safeMinor;
    return copyWith(
      dailySpendLimitMinor: safeMinor,
      dailyLimitHistory: Map<String, int>.unmodifiable(nextHistory),
    );
  }

  AppPreferences copyWith({
    AppThemePreference? themeMode,
    int? dailySpendLimitMinor,
    Map<String, int>? dailyLimitHistory,
    String? appDisplayName,
    String? activeCurrencyCode,
    bool? notificationCaptureEnabled,
    int? lastStatusBarScanEpochMs,
    bool clearLastStatusBarScanEpochMs = false,
    Map<String, double>? fxRates,
    int? fxRatesUpdatedEpochMs,
    bool clearFxRatesUpdatedEpochMs = false,
    int? weekStartDay,
    String? lastUsedPaymentAccountUuid,
    bool clearLastUsedPaymentAccountUuid = false,
    List<QuickExpenseTemplate>? quickExpenseTemplates,
    DailySpendScope? dailySpendScope,
    ReportLedgerLens? defaultReportLens,
    bool? hasCompletedOnboarding,
    Map<int, int>? weekdayBudgetCapsMinor,
    int? dailyLimitResetHour,
    String? lastDailyLimitConfirmedCycleDate,
    bool clearLastDailyLimitConfirmedCycleDate = false,
    Map<String, int>? approvedDailyLimitsByDate,
  }) {
    return AppPreferences(
      themeMode: themeMode ?? this.themeMode,
      dailySpendLimitMinor: dailySpendLimitMinor ?? this.dailySpendLimitMinor,
      dailyLimitHistory: dailyLimitHistory ?? this.dailyLimitHistory,
      appDisplayName: appDisplayName ?? this.appDisplayName,
      activeCurrencyCode: activeCurrencyCode ?? this.activeCurrencyCode,
      notificationCaptureEnabled:
          notificationCaptureEnabled ?? this.notificationCaptureEnabled,
      lastStatusBarScanEpochMs: clearLastStatusBarScanEpochMs
          ? null
          : (lastStatusBarScanEpochMs ?? this.lastStatusBarScanEpochMs),
      fxRates: fxRates ?? this.fxRates,
      fxRatesUpdatedEpochMs: clearFxRatesUpdatedEpochMs
          ? null
          : (fxRatesUpdatedEpochMs ?? this.fxRatesUpdatedEpochMs),
      weekStartDay: weekStartDay ?? this.weekStartDay,
      lastUsedPaymentAccountUuid: clearLastUsedPaymentAccountUuid
          ? null
          : (lastUsedPaymentAccountUuid ?? this.lastUsedPaymentAccountUuid),
      quickExpenseTemplates:
          quickExpenseTemplates ?? this.quickExpenseTemplates,
      dailySpendScope: dailySpendScope ?? this.dailySpendScope,
      defaultReportLens: defaultReportLens ?? this.defaultReportLens,
      hasCompletedOnboarding:
          hasCompletedOnboarding ?? this.hasCompletedOnboarding,
      weekdayBudgetCapsMinor:
          weekdayBudgetCapsMinor ?? this.weekdayBudgetCapsMinor,
      dailyLimitResetHour:
          (dailyLimitResetHour ?? this.dailyLimitResetHour).clamp(0, 23),
      lastDailyLimitConfirmedCycleDate: clearLastDailyLimitConfirmedCycleDate
          ? null
          : (lastDailyLimitConfirmedCycleDate ??
              this.lastDailyLimitConfirmedCycleDate),
      approvedDailyLimitsByDate:
          approvedDailyLimitsByDate ?? this.approvedDailyLimitsByDate,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppPreferences &&
          themeMode == other.themeMode &&
          dailySpendLimitMinor == other.dailySpendLimitMinor &&
          _mapEquals(dailyLimitHistory, other.dailyLimitHistory) &&
          appDisplayName == other.appDisplayName &&
          activeCurrencyCode == other.activeCurrencyCode &&
          notificationCaptureEnabled == other.notificationCaptureEnabled &&
          lastStatusBarScanEpochMs == other.lastStatusBarScanEpochMs &&
          _fxMapEquals(fxRates, other.fxRates) &&
          fxRatesUpdatedEpochMs == other.fxRatesUpdatedEpochMs &&
          weekStartDay == other.weekStartDay &&
          lastUsedPaymentAccountUuid == other.lastUsedPaymentAccountUuid &&
          _quickTemplateListEquals(
            quickExpenseTemplates,
            other.quickExpenseTemplates,
          ) &&
          dailySpendScope == other.dailySpendScope &&
          defaultReportLens == other.defaultReportLens &&
          hasCompletedOnboarding == other.hasCompletedOnboarding &&
          _intMapEquals(weekdayBudgetCapsMinor, other.weekdayBudgetCapsMinor) &&
          dailyLimitResetHour == other.dailyLimitResetHour &&
          lastDailyLimitConfirmedCycleDate ==
              other.lastDailyLimitConfirmedCycleDate &&
          _mapEquals(
            approvedDailyLimitsByDate,
            other.approvedDailyLimitsByDate,
          );

  @override
  int get hashCode => Object.hash(
        themeMode,
        dailySpendLimitMinor,
        Object.hashAll(
          dailyLimitHistory.entries.map((e) => Object.hash(e.key, e.value)),
        ),
        appDisplayName,
        activeCurrencyCode,
        notificationCaptureEnabled,
        lastStatusBarScanEpochMs,
        Object.hashAll(
          fxRates.entries.map((e) => Object.hash(e.key, e.value)),
        ),
        fxRatesUpdatedEpochMs,
        weekStartDay,
        lastUsedPaymentAccountUuid,
        Object.hashAll(quickExpenseTemplates),
        dailySpendScope,
        defaultReportLens,
        hasCompletedOnboarding,
        Object.hashAll(
          weekdayBudgetCapsMinor.entries
              .map((e) => Object.hash(e.key, e.value)),
        ),
        dailyLimitResetHour,
        lastDailyLimitConfirmedCycleDate,
        Object.hashAll(
          approvedDailyLimitsByDate.entries
              .map((e) => Object.hash(e.key, e.value)),
        ),
      );
}

bool _intMapEquals(Map<int, int> a, Map<int, int> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (final entry in a.entries) {
    if (b[entry.key] != entry.value) return false;
  }
  return true;
}

DateTime? _tryParseIsoDateSimple(String isoDate) {
  final parts = isoDate.split('-');
  if (parts.length != 3) return null;
  final y = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  final d = int.tryParse(parts[2]);
  if (y == null || m == null || d == null) return null;
  return DateTime(y, m, d);
}

/// Resolves the **Actual Daily Limit (Variable 3)** in minor units effective on
/// [isoDate] (`YYYY-MM-DD`):
/// 1. Explicit per-day approved/logged limit ([approvedDailyLimitsByDate])
/// 2. Per-weekday User Limit ([weekdayBudgetCapsMinor]) if configured
/// 3. Effective-dated flat User Limit history ([history] / [currentLimitMinor]).
int resolveDailyLimitForDate({
  required String isoDate,
  required int currentLimitMinor,
  Map<String, int> history = const {},
  Map<int, int> weekdayBudgetCapsMinor = const {},
  Map<String, int> approvedDailyLimitsByDate = const {},
}) {
  final approved = approvedDailyLimitsByDate[isoDate];
  if (approved != null) return approved;

  if (weekdayBudgetCapsMinor.isNotEmpty) {
    final dt = _tryParseIsoDateSimple(isoDate);
    if (dt != null) {
      return weekdayBudgetCapsMinor[dt.weekday] ?? 0;
    }
  }

  if (history.isEmpty) return currentLimitMinor;
  String? bestDate;
  int? bestLimit;
  String? earliestDate;
  int? earliestLimit;
  for (final entry in history.entries) {
    final key = entry.key;
    final val = entry.value;
    if (earliestDate == null || key.compareTo(earliestDate) < 0) {
      earliestDate = key;
      earliestLimit = val;
    }
    if (key.compareTo(isoDate) <= 0 &&
        (bestDate == null || key.compareTo(bestDate) > 0)) {
      bestDate = key;
      bestLimit = val;
    }
  }
  return bestLimit ?? earliestLimit ?? currentLimitMinor;
}
