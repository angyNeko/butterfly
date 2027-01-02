// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import '../money/money.dart';
import '../utils/emv_qr_codec.dart';
import 'enums.dart';
import 'sync_meta.dart';

bool _stringListEquals(List<String> a, List<String> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Table 1: `currencies`.
class CurrencyRecord {
  final String uuid;
  final String code;
  final String symbol;
  final int minorUnitFactor;
  final bool isDefault;
  final bool active;
  final SyncMeta sync;

  const CurrencyRecord({
    required this.uuid,
    required this.code,
    required this.symbol,
    this.minorUnitFactor = 100,
    this.isDefault = false,
    this.active = true,
    this.sync = const SyncMeta(),
  });

  CurrencySpec toSpec() => CurrencySpec(
        code: code,
        symbol: symbol,
        minorUnitFactor: minorUnitFactor,
      );

  CurrencyRecord copyWith({
    String? uuid,
    String? code,
    String? symbol,
    int? minorUnitFactor,
    bool? isDefault,
    bool? active,
    SyncMeta? sync,
  }) {
    return CurrencyRecord(
      uuid: uuid ?? this.uuid,
      code: code ?? this.code,
      symbol: symbol ?? this.symbol,
      minorUnitFactor: minorUnitFactor ?? this.minorUnitFactor,
      isDefault: isDefault ?? this.isDefault,
      active: active ?? this.active,
      sync: sync ?? this.sync,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CurrencyRecord &&
          uuid == other.uuid &&
          code == other.code &&
          symbol == other.symbol &&
          minorUnitFactor == other.minorUnitFactor &&
          isDefault == other.isDefault &&
          active == other.active &&
          sync == other.sync;

  @override
  int get hashCode =>
      Object.hash(uuid, code, symbol, minorUnitFactor, isDefault, active, sync);
}

/// Liquid money bucket for segregating spendable asset balances into
/// Cash, E-Wallet, and Bank totals.
enum LiquidMoneyBucket { cash, eWallet, bank }

/// Table 2: `account_groups`.
class AccountGroup {
  final String uuid;
  final String name;
  final AccountNature nature;
  final int sortOrder;
  final SyncMeta sync;

  const AccountGroup({
    required this.uuid,
    required this.name,
    required this.nature,
    this.sortOrder = 0,
    this.sync = const SyncMeta(),
  });

  /// Maps this group to its [LiquidMoneyBucket] (`cash`, `eWallet`, or `bank`),
  /// or `null` if this group is not a liquid money group.
  LiquidMoneyBucket? get liquidMoneyBucket {
    if (nature != AccountNature.asset) return null;
    final lower = name.trim().toLowerCase();
    if (lower == 'cash') return LiquidMoneyBucket.cash;
    if (lower == 'e-wallet' ||
        lower == 'ewallet' ||
        lower == 'wallet' ||
        lower == 'wallets') {
      return LiquidMoneyBucket.eWallet;
    }
    if (lower == 'bank' || lower == 'banks') return LiquidMoneyBucket.bank;
    return null;
  }

  /// Whether this group holds liquid money (physical Cash, E-Wallet, or Bank)
  /// counted toward the spendable Wallets & Cards balance.
  bool get isLiquidMoneyGroup => liquidMoneyBucket != null;

  /// Whether this group holds revolving credit cards (as opposed to standalone
  /// BNPL / Loans or Payables).
  bool get isCreditCardGroup {
    if (nature != AccountNature.liability) return false;
    final lower = name.trim().toLowerCase();
    return lower == 'credit card' ||
        lower == 'credit cards' ||
        lower.contains('credit card');
  }

  /// Whether this group holds general payables (e.g. friends / bills AP).
  bool get isPayableGroup {
    if (nature != AccountNature.liability) return false;
    final lower = name.trim().toLowerCase();
    return lower == 'payable' ||
        lower == 'payables' ||
        lower.contains('payable');
  }

  /// Whether this group holds standalone BNPL, credit-line, or loan liabilities.
  bool get isBnplOrLoanGroup =>
      nature == AccountNature.liability &&
      !isCreditCardGroup &&
      !isPayableGroup;

  AccountGroup copyWith({
    String? uuid,
    String? name,
    AccountNature? nature,
    int? sortOrder,
    SyncMeta? sync,
  }) {
    return AccountGroup(
      uuid: uuid ?? this.uuid,
      name: name ?? this.name,
      nature: nature ?? this.nature,
      sortOrder: sortOrder ?? this.sortOrder,
      sync: sync ?? this.sync,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AccountGroup &&
          uuid == other.uuid &&
          name == other.name &&
          nature == other.nature &&
          sortOrder == other.sortOrder &&
          sync == other.sync;

  @override
  int get hashCode => Object.hash(uuid, name, nature, sortOrder, sync);
}

/// Table 3: `accounts` (unified Chart of Accounts).
class LedgerAccount {
  final String uuid;
  final String? parentUuid;
  final String? providerUuid;
  final String accountGroupUuid;
  final String currencyCode;
  final String? code;
  final String name;
  final AccountNature nature;
  final AccountSubtype? accountSubtype;
  final TaxTag taxTag;
  final int? creditLimitMinor;
  final int? statementDay;
  final int? dueDay;

  /// Optional fixed/default interest or service fee rate in basis points
  /// (100 bps = 1.00%, e.g. 500 = 5%, 699 = 6.99%) for credit lines / BNPL.
  final int? interestRateBps;
  final String? iconKey;
  final String? colorHex;
  final String? lastFourDigits;
  final List<String> matchKeywords;

  /// Whether this wallet has an uploaded receiving QR image stored lazily in
  /// `account_qr_images`. Kept as a lightweight flag so high-frequency account
  /// streams and sync payloads never carry image blobs inline.
  final bool hasQrImage;

  /// Optional decoded raw EMVCo / QR Ph payload extracted from the uploaded
  /// receiving QR image so collection receipts can dynamically pre-fill the
  /// exact amount due (Tag 54 + recalculated CRC-16).
  final String? qrPayload;

  /// Optional receiving account holder name displayed under the wallet QR.
  final String? qrAccountName;

  /// Optional receiving account / mobile number displayed under the wallet QR.
  final String? qrAccountNumber;

  final bool showOnHome;
  final int sortOrder;
  final bool isSystem;
  final bool archived;
  final SyncMeta sync;

  const LedgerAccount({
    required this.uuid,
    this.parentUuid,
    this.providerUuid,
    required this.accountGroupUuid,
    required this.currencyCode,
    this.code,
    required this.name,
    required this.nature,
    this.accountSubtype,
    this.taxTag = TaxTag.none,
    this.creditLimitMinor,
    this.statementDay,
    this.dueDay,
    this.interestRateBps,
    this.iconKey,
    this.colorHex,
    this.lastFourDigits,
    this.matchKeywords = const [],
    this.hasQrImage = false,
    this.qrPayload,
    this.qrAccountName,
    this.qrAccountNumber,
    this.showOnHome = true,
    this.sortOrder = 0,
    this.isSystem = false,
    this.archived = false,
    this.sync = const SyncMeta(),
  });

  /// Effective behavioral subtype, falling back to [AccountSubtype.defaultForNature]
  /// when not explicitly populated.
  AccountSubtype get effectiveSubtype =>
      accountSubtype ?? AccountSubtype.defaultForNature(nature);

  bool get isCreditCard =>
      nature == AccountNature.liability && creditLimitMinor != null;

  EmvQrPayload? get parsedEmvQr => EmvQrPayload.tryParse(qrPayload);

  bool get hasEmvQrPayload => parsedEmvQr != null;

  double? get interestRatePercent =>
      interestRateBps == null ? null : interestRateBps! / 100.0;

  LedgerAccount copyWith({
    String? uuid,
    String? parentUuid,
    bool clearParentUuid = false,
    String? providerUuid,
    bool clearProviderUuid = false,
    String? accountGroupUuid,
    String? currencyCode,
    String? code,
    bool clearCode = false,
    String? name,
    AccountNature? nature,
    TaxTag? taxTag,
    int? creditLimitMinor,
    bool clearCreditLimitMinor = false,
    int? statementDay,
    bool clearStatementDay = false,
    int? dueDay,
    bool clearDueDay = false,
    int? interestRateBps,
    bool clearInterestRateBps = false,
    String? iconKey,
    bool clearIconKey = false,
    String? colorHex,
    bool clearColorHex = false,
    String? lastFourDigits,
    bool clearLastFourDigits = false,
    List<String>? matchKeywords,
    bool? hasQrImage,
    String? qrPayload,
    bool clearQrPayload = false,
    String? qrAccountName,
    bool clearQrAccountName = false,
    String? qrAccountNumber,
    bool clearQrAccountNumber = false,
    bool? showOnHome,
    int? sortOrder,
    bool? isSystem,
    bool? archived,
    SyncMeta? sync,
  }) {
    return LedgerAccount(
      uuid: uuid ?? this.uuid,
      parentUuid: clearParentUuid ? null : (parentUuid ?? this.parentUuid),
      providerUuid:
          clearProviderUuid ? null : (providerUuid ?? this.providerUuid),
      accountGroupUuid: accountGroupUuid ?? this.accountGroupUuid,
      currencyCode: currencyCode ?? this.currencyCode,
      code: clearCode ? null : (code ?? this.code),
      name: name ?? this.name,
      nature: nature ?? this.nature,
      taxTag: taxTag ?? this.taxTag,
      creditLimitMinor: clearCreditLimitMinor
          ? null
          : (creditLimitMinor ?? this.creditLimitMinor),
      statementDay:
          clearStatementDay ? null : (statementDay ?? this.statementDay),
      dueDay: clearDueDay ? null : (dueDay ?? this.dueDay),
      interestRateBps: clearInterestRateBps
          ? null
          : (interestRateBps ?? this.interestRateBps),
      iconKey: clearIconKey ? null : (iconKey ?? this.iconKey),
      colorHex: clearColorHex ? null : (colorHex ?? this.colorHex),
      lastFourDigits:
          clearLastFourDigits ? null : (lastFourDigits ?? this.lastFourDigits),
      matchKeywords: matchKeywords ?? this.matchKeywords,
      hasQrImage: hasQrImage ?? this.hasQrImage,
      qrPayload: clearQrPayload ? null : (qrPayload ?? this.qrPayload),
      qrAccountName:
          clearQrAccountName ? null : (qrAccountName ?? this.qrAccountName),
      qrAccountNumber: clearQrAccountNumber
          ? null
          : (qrAccountNumber ?? this.qrAccountNumber),
      showOnHome: showOnHome ?? this.showOnHome,
      sortOrder: sortOrder ?? this.sortOrder,
      isSystem: isSystem ?? this.isSystem,
      archived: archived ?? this.archived,
      sync: sync ?? this.sync,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LedgerAccount &&
          uuid == other.uuid &&
          parentUuid == other.parentUuid &&
          providerUuid == other.providerUuid &&
          accountGroupUuid == other.accountGroupUuid &&
          currencyCode == other.currencyCode &&
          code == other.code &&
          name == other.name &&
          nature == other.nature &&
          taxTag == other.taxTag &&
          creditLimitMinor == other.creditLimitMinor &&
          statementDay == other.statementDay &&
          dueDay == other.dueDay &&
          interestRateBps == other.interestRateBps &&
          iconKey == other.iconKey &&
          colorHex == other.colorHex &&
          lastFourDigits == other.lastFourDigits &&
          _stringListEquals(matchKeywords, other.matchKeywords) &&
          hasQrImage == other.hasQrImage &&
          qrPayload == other.qrPayload &&
          qrAccountName == other.qrAccountName &&
          qrAccountNumber == other.qrAccountNumber &&
          showOnHome == other.showOnHome &&
          sortOrder == other.sortOrder &&
          isSystem == other.isSystem &&
          archived == other.archived &&
          sync == other.sync;

  @override
  int get hashCode => Object.hashAll([
        uuid,
        parentUuid,
        providerUuid,
        accountGroupUuid,
        currencyCode,
        code,
        name,
        nature,
        taxTag,
        creditLimitMinor,
        statementDay,
        dueDay,
        interestRateBps,
        iconKey,
        colorHex,
        lastFourDigits,
        ...matchKeywords,
        hasQrImage,
        qrPayload,
        qrAccountName,
        qrAccountNumber,
        showOnHome,
        sortOrder,
        isSystem,
        archived,
        sync,
      ]);
}

/// Table 4: `ledger_tags`.
class LedgerTag {
  final String uuid;
  final String name;
  final TagScope scope;
  final String? colorHex;
  final bool excludeFromDailyGauge;
  final bool isTaxDeductible;
  final bool active;
  final SyncMeta sync;

  const LedgerTag({
    required this.uuid,
    required this.name,
    this.scope = TagScope.posting,
    this.colorHex,
    this.excludeFromDailyGauge = false,
    this.isTaxDeductible = false,
    this.active = true,
    this.sync = const SyncMeta(),
  });

  LedgerTag copyWith({
    String? uuid,
    String? name,
    TagScope? scope,
    String? colorHex,
    bool clearColorHex = false,
    bool? excludeFromDailyGauge,
    bool? isTaxDeductible,
    bool? active,
    SyncMeta? sync,
  }) {
    return LedgerTag(
      uuid: uuid ?? this.uuid,
      name: name ?? this.name,
      scope: scope ?? this.scope,
      colorHex: clearColorHex ? null : (colorHex ?? this.colorHex),
      excludeFromDailyGauge:
          excludeFromDailyGauge ?? this.excludeFromDailyGauge,
      isTaxDeductible: isTaxDeductible ?? this.isTaxDeductible,
      active: active ?? this.active,
      sync: sync ?? this.sync,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LedgerTag &&
          uuid == other.uuid &&
          name == other.name &&
          scope == other.scope &&
          colorHex == other.colorHex &&
          excludeFromDailyGauge == other.excludeFromDailyGauge &&
          isTaxDeductible == other.isTaxDeductible &&
          active == other.active &&
          sync == other.sync;

  @override
  int get hashCode => Object.hash(
        uuid,
        name,
        scope,
        colorHex,
        excludeFromDailyGauge,
        isTaxDeductible,
        active,
        sync,
      );
}

/// Table 6: `schedule_cadences`.
class ScheduleCadence {
  final String uuid;
  final String name;
  final CadenceIntervalUnit intervalUnit;
  final int intervalCount;
  final String? dayOfMonthSpec;
  final bool active;
  final SyncMeta sync;

  const ScheduleCadence({
    required this.uuid,
    required this.name,
    required this.intervalUnit,
    this.intervalCount = 1,
    this.dayOfMonthSpec,
    this.active = true,
    this.sync = const SyncMeta(),
  });

  ScheduleCadence copyWith({
    String? uuid,
    String? name,
    CadenceIntervalUnit? intervalUnit,
    int? intervalCount,
    String? dayOfMonthSpec,
    bool clearDayOfMonthSpec = false,
    bool? active,
    SyncMeta? sync,
  }) {
    return ScheduleCadence(
      uuid: uuid ?? this.uuid,
      name: name ?? this.name,
      intervalUnit: intervalUnit ?? this.intervalUnit,
      intervalCount: intervalCount ?? this.intervalCount,
      dayOfMonthSpec:
          clearDayOfMonthSpec ? null : (dayOfMonthSpec ?? this.dayOfMonthSpec),
      active: active ?? this.active,
      sync: sync ?? this.sync,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ScheduleCadence &&
          uuid == other.uuid &&
          name == other.name &&
          intervalUnit == other.intervalUnit &&
          intervalCount == other.intervalCount &&
          dayOfMonthSpec == other.dayOfMonthSpec &&
          active == other.active &&
          sync == other.sync;

  @override
  int get hashCode => Object.hash(
        uuid,
        name,
        intervalUnit,
        intervalCount,
        dayOfMonthSpec,
        active,
        sync,
      );
}

/// Returns the [LiquidMoneyBucket] (`cash`, `eWallet`, or `bank`) for
/// [account], or `null` if the account is not an active liquid money account.
LiquidMoneyBucket? liquidMoneyBucketForAccount(
  LedgerAccount account,
  Map<String, AccountGroup> groupById,
) {
  if (account.isSystem || account.archived) return null;
  if (account.nature != AccountNature.asset) return null;
  final group = groupById[account.accountGroupUuid];
  return group?.liquidMoneyBucket;
}

/// Returns `true` if [account] holds liquid money (physical Cash, E-Wallet,
/// or Bank) that should be counted in the Wallets & Cards balance total.
bool isLiquidMoneyAccount(
  LedgerAccount account,
  Map<String, AccountGroup> groupById,
) {
  if (account.isSystem || account.archived) return false;
  if (account.nature != AccountNature.asset) return false;
  if (groupById.isEmpty) return true;
  final group = groupById[account.accountGroupUuid];
  return group != null && group.isLiquidMoneyGroup;
}

/// Returns `true` if [account] is an active revolving Credit Card liability
/// (strictly excluding standalone BNPL / Loan and Payable liabilities).
///
/// Prefers explicit [LedgerAccount.accountSubtype] so moving an account across
/// UI [AccountGroup]s never alters engine behavior.
bool isRevolvingCreditCardAccount(
  LedgerAccount account,
  Map<String, AccountGroup> groupById,
) {
  if (account.isSystem || account.archived) return false;
  if (account.nature != AccountNature.liability) return false;
  if (account.accountSubtype != null) {
    return account.accountSubtype == AccountSubtype.creditCard;
  }
  final group = groupById[account.accountGroupUuid];
  if (group == null) return false;
  return group.isCreditCardGroup;
}

/// Returns `true` if [account] is an active standalone BNPL, credit-line, or
/// loan liability (excluding revolving Credit Cards and system/user Payables).
///
/// Prefers explicit [LedgerAccount.accountSubtype] so moving an account across
/// UI [AccountGroup]s never alters engine behavior.
bool isBnplOrLoanAccount(
  LedgerAccount account,
  Map<String, AccountGroup> groupById,
) {
  if (account.isSystem || account.archived) return false;
  if (account.nature != AccountNature.liability) return false;
  if (account.accountSubtype != null) {
    return account.accountSubtype == AccountSubtype.creditLine ||
        account.accountSubtype == AccountSubtype.installmentLoan;
  }
  final group = groupById[account.accountGroupUuid];
  if (group == null) return false;
  return group.isBnplOrLoanGroup;
}
