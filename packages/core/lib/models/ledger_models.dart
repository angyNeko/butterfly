// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'enums.dart';
import 'ledger_exceptions.dart';
import 'sync_meta.dart';

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Table 14: `entries` (journal header).
class LedgerEntry {
  final String uuid;

  /// ISO calendar date `YYYY-MM-DD`.
  final String date;
  final EntryKind kind;
  final EntryStatus status;
  final String? merchantUuid;
  final String? memo;
  final String? externalRef;
  final String? reversedEntryUuid;
  final SyncMeta sync;

  const LedgerEntry({
    required this.uuid,
    required this.date,
    required this.kind,
    this.status = EntryStatus.draft,
    this.merchantUuid,
    this.memo,
    this.externalRef,
    this.reversedEntryUuid,
    this.sync = const SyncMeta(),
  });

  LedgerEntry copyWith({
    String? uuid,
    String? date,
    EntryKind? kind,
    EntryStatus? status,
    String? merchantUuid,
    bool clearMerchantUuid = false,
    String? memo,
    bool clearMemo = false,
    String? externalRef,
    bool clearExternalRef = false,
    String? reversedEntryUuid,
    bool clearReversedEntryUuid = false,
    SyncMeta? sync,
  }) {
    return LedgerEntry(
      uuid: uuid ?? this.uuid,
      date: date ?? this.date,
      kind: kind ?? this.kind,
      status: status ?? this.status,
      merchantUuid:
          clearMerchantUuid ? null : (merchantUuid ?? this.merchantUuid),
      memo: clearMemo ? null : (memo ?? this.memo),
      externalRef: clearExternalRef ? null : (externalRef ?? this.externalRef),
      reversedEntryUuid: clearReversedEntryUuid
          ? null
          : (reversedEntryUuid ?? this.reversedEntryUuid),
      sync: sync ?? this.sync,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LedgerEntry &&
          uuid == other.uuid &&
          date == other.date &&
          kind == other.kind &&
          status == other.status &&
          merchantUuid == other.merchantUuid &&
          memo == other.memo &&
          externalRef == other.externalRef &&
          reversedEntryUuid == other.reversedEntryUuid &&
          sync == other.sync;

  @override
  int get hashCode => Object.hash(
        uuid,
        date,
        kind,
        status,
        merchantUuid,
        memo,
        externalRef,
        reversedEntryUuid,
        sync,
      );
}

/// Table 15: `postings` (immutable Debit/Credit ledger line).
class LedgerPosting {
  final String uuid;
  final String entryUuid;
  final String accountUuid;
  final String? personUuid;
  final int debitMinor;
  final int creditMinor;
  final String currencyCode;

  /// Optional ISO `YYYY-MM-DD` due date for open bills/installments.
  final String? dueDate;

  /// Attached `ledger_tags.uuid` values via `posting_tags`.
  final List<String> tagUuids;
  final SyncMeta sync;

  const LedgerPosting({
    required this.uuid,
    required this.entryUuid,
    required this.accountUuid,
    this.personUuid,
    this.debitMinor = 0,
    this.creditMinor = 0,
    required this.currencyCode,
    this.dueDate,
    this.tagUuids = const [],
    this.sync = const SyncMeta(),
  });

  int get signedDebitMinusCredit => debitMinor - creditMinor;
  int get amountMinor => debitMinor > 0 ? debitMinor : creditMinor;
  bool get isDebit => debitMinor > 0;
  bool get isCredit => creditMinor > 0;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LedgerPosting &&
          uuid == other.uuid &&
          entryUuid == other.entryUuid &&
          accountUuid == other.accountUuid &&
          personUuid == other.personUuid &&
          debitMinor == other.debitMinor &&
          creditMinor == other.creditMinor &&
          currencyCode == other.currencyCode &&
          dueDate == other.dueDate &&
          _listEquals(tagUuids, other.tagUuids) &&
          sync == other.sync;

  @override
  int get hashCode => Object.hash(
        uuid,
        entryUuid,
        accountUuid,
        personUuid,
        debitMinor,
        creditMinor,
        currencyCode,
        dueDate,
        Object.hashAll(tagUuids),
        sync,
      );
}

/// Table 16: `reconciliations` (links payment postings to open AR/AP postings).
class Reconciliation {
  final String uuid;
  final String debitPostingUuid;
  final String creditPostingUuid;
  final int amountMinor;
  final int reconciledAt;
  final SyncMeta sync;

  const Reconciliation({
    required this.uuid,
    required this.debitPostingUuid,
    required this.creditPostingUuid,
    required this.amountMinor,
    required this.reconciledAt,
    this.sync = const SyncMeta(),
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Reconciliation &&
          uuid == other.uuid &&
          debitPostingUuid == other.debitPostingUuid &&
          creditPostingUuid == other.creditPostingUuid &&
          amountMinor == other.amountMinor &&
          reconciledAt == other.reconciledAt &&
          sync == other.sync;

  @override
  int get hashCode => Object.hash(
        uuid,
        debitPostingUuid,
        creditPostingUuid,
        amountMinor,
        reconciledAt,
        sync,
      );
}

/// Table 17: `receipt_items` (+ `receipt_item_assignees` for shared items).
///
/// Operational OCR/UI breakdown only. Graphs and balances NEVER query this
/// table directly — they always query `postings`.
class ReceiptItem {
  final String uuid;
  final String entryUuid;
  final String name;
  final double qty;
  final int unitPriceMinor;
  final int lineTotalMinor;
  final String expenseAccountUuid;

  /// One or more `people.uuid` assigned to split this item.
  final List<String> assigneePersonUuids;

  /// Optional bundle / set-meal sub-items printed beneath the item on the receipt.
  final List<String> components;
  final SyncMeta sync;

  const ReceiptItem({
    required this.uuid,
    required this.entryUuid,
    required this.name,
    this.qty = 1.0,
    required this.unitPriceMinor,
    required this.lineTotalMinor,
    required this.expenseAccountUuid,
    required this.assigneePersonUuids,
    this.components = const [],
    this.sync = const SyncMeta(),
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReceiptItem &&
          uuid == other.uuid &&
          entryUuid == other.entryUuid &&
          name == other.name &&
          qty == other.qty &&
          unitPriceMinor == other.unitPriceMinor &&
          lineTotalMinor == other.lineTotalMinor &&
          expenseAccountUuid == other.expenseAccountUuid &&
          _listEquals(assigneePersonUuids, other.assigneePersonUuids) &&
          _listEquals(components, other.components) &&
          sync == other.sync;

  @override
  int get hashCode => Object.hash(
        uuid,
        entryUuid,
        name,
        qty,
        unitPriceMinor,
        lineTotalMinor,
        expenseAccountUuid,
        Object.hashAll(assigneePersonUuids),
        Object.hashAll(components),
        sync,
      );
}

/// Table 18: `attachments` (receipt photos & payslip PDFs in app-private storage).
class Attachment {
  final String uuid;
  final String entryUuid;
  final String mimeType;
  final String relativePath;
  final String sha256;
  final SyncMeta sync;

  const Attachment({
    required this.uuid,
    required this.entryUuid,
    required this.mimeType,
    required this.relativePath,
    required this.sha256,
    this.sync = const SyncMeta(),
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Attachment &&
          uuid == other.uuid &&
          entryUuid == other.entryUuid &&
          mimeType == other.mimeType &&
          relativePath == other.relativePath &&
          sha256 == other.sha256 &&
          sync == other.sync;

  @override
  int get hashCode =>
      Object.hash(uuid, entryUuid, mimeType, relativePath, sha256, sync);
}

/// Table 19: `schedules` (unified bills, installments/loans, and payslips).
class LedgerSchedule {
  final String uuid;
  final String name;
  final ScheduleKind kind;
  final ScheduleTimingMode timingMode;
  final String? cadenceUuid;
  final String? providerUuid;
  final String? merchantUuid;
  final String? accountUuid;

  /// ISO `YYYY-MM-DD`.
  final String nextRunDate;

  /// `null` for infinite recurring bills/payslips; integer for fixed-term or manual bills.
  final int? remainingCycles;
  final String templateJson;
  final bool active;
  final SyncMeta sync;

  const LedgerSchedule({
    required this.uuid,
    required this.name,
    required this.kind,
    this.timingMode = ScheduleTimingMode.staticTiming,
    this.cadenceUuid,
    this.providerUuid,
    this.merchantUuid,
    this.accountUuid,
    required this.nextRunDate,
    this.remainingCycles,
    required this.templateJson,
    this.active = true,
    this.sync = const SyncMeta(),
  });

  LedgerSchedule copyWith({
    String? uuid,
    String? name,
    ScheduleKind? kind,
    ScheduleTimingMode? timingMode,
    String? cadenceUuid,
    bool clearCadenceUuid = false,
    String? providerUuid,
    bool clearProviderUuid = false,
    String? merchantUuid,
    bool clearMerchantUuid = false,
    String? accountUuid,
    bool clearAccountUuid = false,
    String? nextRunDate,
    int? remainingCycles,
    bool clearRemainingCycles = false,
    String? templateJson,
    bool? active,
    SyncMeta? sync,
  }) {
    return LedgerSchedule(
      uuid: uuid ?? this.uuid,
      name: name ?? this.name,
      kind: kind ?? this.kind,
      timingMode: timingMode ?? this.timingMode,
      cadenceUuid:
          clearCadenceUuid ? null : (cadenceUuid ?? this.cadenceUuid),
      providerUuid:
          clearProviderUuid ? null : (providerUuid ?? this.providerUuid),
      merchantUuid:
          clearMerchantUuid ? null : (merchantUuid ?? this.merchantUuid),
      accountUuid: clearAccountUuid ? null : (accountUuid ?? this.accountUuid),
      nextRunDate: nextRunDate ?? this.nextRunDate,
      remainingCycles: clearRemainingCycles
          ? null
          : (remainingCycles ?? this.remainingCycles),
      templateJson: templateJson ?? this.templateJson,
      active: active ?? this.active,
      sync: sync ?? this.sync,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LedgerSchedule &&
          uuid == other.uuid &&
          name == other.name &&
          kind == other.kind &&
          timingMode == other.timingMode &&
          cadenceUuid == other.cadenceUuid &&
          providerUuid == other.providerUuid &&
          merchantUuid == other.merchantUuid &&
          accountUuid == other.accountUuid &&
          nextRunDate == other.nextRunDate &&
          remainingCycles == other.remainingCycles &&
          templateJson == other.templateJson &&
          active == other.active &&
          sync == other.sync;

  @override
  int get hashCode => Object.hash(
        uuid,
        name,
        kind,
        timingMode,
        cadenceUuid,
        providerUuid,
        merchantUuid,
        accountUuid,
        nextRunDate,
        remainingCycles,
        templateJson,
        active,
        sync,
      );
}

/// Table 21: `schedule_occurrences` (child payment lines for a [LedgerSchedule]).
///
/// Unpaid/skipped lines do **not** touch `entries` or `postings`. Only when
/// marked paid is a balanced [LedgerEntry] created and linked via [linkedEntryUuid].
class ScheduleOccurrence {
  final String uuid;
  final String scheduleUuid;
  final int sequence;

  /// ISO `YYYY-MM-DD`.
  final String dueDate;
  final int amountMinor;

  /// Optional integer principal slice of [amountMinor]. When `null`, defaults
  /// to `amountMinor - effectiveInterestMinor - effectiveFeeMinor` (0% loan).
  final int? principalMinor;

  /// Optional integer interest slice of [amountMinor]. Defaults to `0`.
  final int? interestMinor;

  /// Optional integer service/processing fee slice of [amountMinor]. Defaults to `0`.
  final int? feeMinor;
  final String currencyCode;
  final ScheduleOccurrenceStatus status;

  /// ISO `YYYY-MM-DD` when marked paid.
  final String? paidDate;
  final String? linkedEntryUuid;
  final String? memo;
  final SyncMeta sync;

  const ScheduleOccurrence({
    required this.uuid,
    required this.scheduleUuid,
    required this.sequence,
    required this.dueDate,
    required this.amountMinor,
    this.principalMinor,
    this.interestMinor,
    this.feeMinor,
    required this.currencyCode,
    this.status = ScheduleOccurrenceStatus.unpaid,
    this.paidDate,
    this.linkedEntryUuid,
    this.memo,
    this.sync = const SyncMeta(),
  });

  bool get isPaid => status == ScheduleOccurrenceStatus.paid;
  bool get isSkipped => status == ScheduleOccurrenceStatus.skipped;

  /// Effective interest portion in minor units (`0` when unspecified).
  int get effectiveInterestMinor => interestMinor ?? 0;

  /// Effective fee portion in minor units (`0` when unspecified).
  int get effectiveFeeMinor => feeMinor ?? 0;

  /// Effective principal portion in minor units (`amountMinor` when 0% / unspecified).
  int get effectivePrincipalMinor =>
      principalMinor ??
      (amountMinor - effectiveInterestMinor - effectiveFeeMinor);

  /// Combined interest + fee finance charge portion in minor units.
  int get effectiveFinanceChargeMinor =>
      effectiveInterestMinor + effectiveFeeMinor;

  /// Validates that all split components are non-negative and sum to [amountMinor].
  void validateSplit() {
    validateOccurrenceSplit(
      amountMinor: amountMinor,
      principalMinor: principalMinor,
      interestMinor: interestMinor,
      feeMinor: feeMinor,
    );
  }

  ScheduleOccurrence copyWith({
    String? uuid,
    String? scheduleUuid,
    int? sequence,
    String? dueDate,
    int? amountMinor,
    int? principalMinor,
    bool clearPrincipalMinor = false,
    int? interestMinor,
    bool clearInterestMinor = false,
    int? feeMinor,
    bool clearFeeMinor = false,
    String? currencyCode,
    ScheduleOccurrenceStatus? status,
    String? paidDate,
    bool clearPaidDate = false,
    String? linkedEntryUuid,
    bool clearLinkedEntryUuid = false,
    String? memo,
    bool clearMemo = false,
    SyncMeta? sync,
  }) {
    return ScheduleOccurrence(
      uuid: uuid ?? this.uuid,
      scheduleUuid: scheduleUuid ?? this.scheduleUuid,
      sequence: sequence ?? this.sequence,
      dueDate: dueDate ?? this.dueDate,
      amountMinor: amountMinor ?? this.amountMinor,
      principalMinor: clearPrincipalMinor
          ? null
          : (principalMinor ?? this.principalMinor),
      interestMinor:
          clearInterestMinor ? null : (interestMinor ?? this.interestMinor),
      feeMinor: clearFeeMinor ? null : (feeMinor ?? this.feeMinor),
      currencyCode: currencyCode ?? this.currencyCode,
      status: status ?? this.status,
      paidDate: clearPaidDate ? null : (paidDate ?? this.paidDate),
      linkedEntryUuid: clearLinkedEntryUuid
          ? null
          : (linkedEntryUuid ?? this.linkedEntryUuid),
      memo: clearMemo ? null : (memo ?? this.memo),
      sync: sync ?? this.sync,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ScheduleOccurrence &&
          uuid == other.uuid &&
          scheduleUuid == other.scheduleUuid &&
          sequence == other.sequence &&
          dueDate == other.dueDate &&
          amountMinor == other.amountMinor &&
          principalMinor == other.principalMinor &&
          interestMinor == other.interestMinor &&
          feeMinor == other.feeMinor &&
          currencyCode == other.currencyCode &&
          status == other.status &&
          paidDate == other.paidDate &&
          linkedEntryUuid == other.linkedEntryUuid &&
          memo == other.memo &&
          sync == other.sync;

  @override
  int get hashCode => Object.hash(
        uuid,
        scheduleUuid,
        sequence,
        dueDate,
        amountMinor,
        principalMinor,
        interestMinor,
        feeMinor,
        currencyCode,
        status,
        paidDate,
        linkedEntryUuid,
        memo,
        sync,
      );
}

/// Validates principal/interest/fee split invariants for a [ScheduleOccurrence]
/// or [ScheduleOccurrenceDraft].
void validateOccurrenceSplit({
  required int amountMinor,
  int? principalMinor,
  int? interestMinor,
  int? feeMinor,
}) {
  if (amountMinor <= 0) {
    throw const InvalidPostingException(
      'Occurrence amount must be positive.',
    );
  }
  final interest = interestMinor ?? 0;
  final fee = feeMinor ?? 0;
  final principal = principalMinor ?? (amountMinor - interest - fee);
  if (principal < 0 || interest < 0 || fee < 0) {
    throw const InvalidPostingException(
      'Principal, interest, and fee amounts must be non-negative.',
    );
  }
  if (principal + interest + fee != amountMinor) {
    throw InvalidPostingException(
      'Installment split mismatch: principal ($principal) + interest ($interest) '
      '+ fee ($fee) must equal amount ($amountMinor).',
    );
  }
}

/// Unpersisted child occurrence line submitted via `ScheduleRepository.upsertWithOccurrences`.
class ScheduleOccurrenceDraft {
  final String? uuid;
  final int sequence;
  final String dueDate;
  final int amountMinor;
  final int? principalMinor;
  final int? interestMinor;
  final int? feeMinor;
  final String currencyCode;
  final ScheduleOccurrenceStatus status;
  final String? paidDate;
  final String? linkedEntryUuid;
  final String? memo;

  const ScheduleOccurrenceDraft({
    this.uuid,
    required this.sequence,
    required this.dueDate,
    required this.amountMinor,
    this.principalMinor,
    this.interestMinor,
    this.feeMinor,
    required this.currencyCode,
    this.status = ScheduleOccurrenceStatus.unpaid,
    this.paidDate,
    this.linkedEntryUuid,
    this.memo,
  });

  int get effectiveInterestMinor => interestMinor ?? 0;
  int get effectiveFeeMinor => feeMinor ?? 0;
  int get effectivePrincipalMinor =>
      principalMinor ??
      (amountMinor - effectiveInterestMinor - effectiveFeeMinor);
  int get effectiveFinanceChargeMinor =>
      effectiveInterestMinor + effectiveFeeMinor;

  void validateSplit() {
    validateOccurrenceSplit(
      amountMinor: amountMinor,
      principalMinor: principalMinor,
      interestMinor: interestMinor,
      feeMinor: feeMinor,
    );
  }

  factory ScheduleOccurrenceDraft.fromOccurrence(ScheduleOccurrence occ) =>
      ScheduleOccurrenceDraft(
        uuid: occ.uuid,
        sequence: occ.sequence,
        dueDate: occ.dueDate,
        amountMinor: occ.amountMinor,
        principalMinor: occ.principalMinor,
        interestMinor: occ.interestMinor,
        feeMinor: occ.feeMinor,
        currencyCode: occ.currencyCode,
        status: occ.status,
        paidDate: occ.paidDate,
        linkedEntryUuid: occ.linkedEntryUuid,
        memo: occ.memo,
      );

  ScheduleOccurrenceDraft copyWith({
    String? uuid,
    int? sequence,
    String? dueDate,
    int? amountMinor,
    int? principalMinor,
    bool clearPrincipalMinor = false,
    int? interestMinor,
    bool clearInterestMinor = false,
    int? feeMinor,
    bool clearFeeMinor = false,
    String? currencyCode,
    ScheduleOccurrenceStatus? status,
    String? paidDate,
    String? linkedEntryUuid,
    String? memo,
  }) {
    return ScheduleOccurrenceDraft(
      uuid: uuid ?? this.uuid,
      sequence: sequence ?? this.sequence,
      dueDate: dueDate ?? this.dueDate,
      amountMinor: amountMinor ?? this.amountMinor,
      principalMinor: clearPrincipalMinor
          ? null
          : (principalMinor ?? this.principalMinor),
      interestMinor:
          clearInterestMinor ? null : (interestMinor ?? this.interestMinor),
      feeMinor: clearFeeMinor ? null : (feeMinor ?? this.feeMinor),
      currencyCode: currencyCode ?? this.currencyCode,
      status: status ?? this.status,
      paidDate: paidDate ?? this.paidDate,
      linkedEntryUuid: linkedEntryUuid ?? this.linkedEntryUuid,
      memo: memo ?? this.memo,
    );
  }
}

/// Candidate legacy entry where a liability balance was posted against
/// `SYS_ROUNDING` instead of `SYS_OPENING_EQUITY` (or an expense/asset).
class SysRoundingLoanRepairCandidate {
  final String entryUuid;
  final String date;
  final String liabilityAccountUuid;
  final String liabilityAccountName;
  final int amountMinor;
  final String currencyCode;
  final String? memo;

  const SysRoundingLoanRepairCandidate({
    required this.entryUuid,
    required this.date,
    required this.liabilityAccountUuid,
    required this.liabilityAccountName,
    required this.amountMinor,
    required this.currencyCode,
    this.memo,
  });
}

/// Result of inspecting or executing `LedgerRepository.repairSysRoundingLoanEntries`.
class SysRoundingLoanRepairResult {
  final bool dryRun;
  final List<SysRoundingLoanRepairCandidate> candidates;
  final List<String> repairedEntryUuids;
  final List<String> replacementEntryUuids;

  const SysRoundingLoanRepairResult({
    required this.dryRun,
    required this.candidates,
    this.repairedEntryUuids = const [],
    this.replacementEntryUuids = const [],
  });

  int get candidateCount => candidates.length;
  int get repairedCount => repairedEntryUuids.length;
}

/// Table 20: `staged_events` (local-only Android notification inbox).
class StagedEvent {
  final String uuid;
  final int receivedAt;
  final String androidPackage;
  final String rawTitle;
  final String rawBody;
  final int? parsedAmountMinor;
  final String? parsedCurrency;
  final String? resolvedProviderUuid;
  final String? resolvedMerchantUuid;
  final String dedupeHash;

  /// Android `StatusBarNotification.key` for idempotent status-bar rescans.
  final String? notificationKey;
  final StagedEventStatus status;
  final String? linkedEntryUuid;

  const StagedEvent({
    required this.uuid,
    required this.receivedAt,
    required this.androidPackage,
    required this.rawTitle,
    required this.rawBody,
    this.parsedAmountMinor,
    this.parsedCurrency,
    this.resolvedProviderUuid,
    this.resolvedMerchantUuid,
    required this.dedupeHash,
    this.notificationKey,
    this.status = StagedEventStatus.pending,
    this.linkedEntryUuid,
  });

  StagedEvent copyWith({
    String? uuid,
    int? receivedAt,
    String? androidPackage,
    String? rawTitle,
    String? rawBody,
    int? parsedAmountMinor,
    bool clearParsedAmountMinor = false,
    String? parsedCurrency,
    bool clearParsedCurrency = false,
    String? resolvedProviderUuid,
    bool clearResolvedProviderUuid = false,
    String? resolvedMerchantUuid,
    bool clearResolvedMerchantUuid = false,
    String? dedupeHash,
    String? notificationKey,
    bool clearNotificationKey = false,
    StagedEventStatus? status,
    String? linkedEntryUuid,
    bool clearLinkedEntryUuid = false,
  }) {
    return StagedEvent(
      uuid: uuid ?? this.uuid,
      receivedAt: receivedAt ?? this.receivedAt,
      androidPackage: androidPackage ?? this.androidPackage,
      rawTitle: rawTitle ?? this.rawTitle,
      rawBody: rawBody ?? this.rawBody,
      parsedAmountMinor: clearParsedAmountMinor
          ? null
          : (parsedAmountMinor ?? this.parsedAmountMinor),
      parsedCurrency:
          clearParsedCurrency ? null : (parsedCurrency ?? this.parsedCurrency),
      resolvedProviderUuid: clearResolvedProviderUuid
          ? null
          : (resolvedProviderUuid ?? this.resolvedProviderUuid),
      resolvedMerchantUuid: clearResolvedMerchantUuid
          ? null
          : (resolvedMerchantUuid ?? this.resolvedMerchantUuid),
      dedupeHash: dedupeHash ?? this.dedupeHash,
      notificationKey: clearNotificationKey
          ? null
          : (notificationKey ?? this.notificationKey),
      status: status ?? this.status,
      linkedEntryUuid: clearLinkedEntryUuid
          ? null
          : (linkedEntryUuid ?? this.linkedEntryUuid),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StagedEvent &&
          uuid == other.uuid &&
          receivedAt == other.receivedAt &&
          androidPackage == other.androidPackage &&
          rawTitle == other.rawTitle &&
          rawBody == other.rawBody &&
          parsedAmountMinor == other.parsedAmountMinor &&
          parsedCurrency == other.parsedCurrency &&
          resolvedProviderUuid == other.resolvedProviderUuid &&
          resolvedMerchantUuid == other.resolvedMerchantUuid &&
          dedupeHash == other.dedupeHash &&
          notificationKey == other.notificationKey &&
          status == other.status &&
          linkedEntryUuid == other.linkedEntryUuid;

  @override
  int get hashCode => Object.hash(
        uuid,
        receivedAt,
        androidPackage,
        rawTitle,
        rawBody,
        parsedAmountMinor,
        parsedCurrency,
        resolvedProviderUuid,
        resolvedMerchantUuid,
        dedupeHash,
        notificationKey,
        status,
        linkedEntryUuid,
      );
}

/// Unpersisted posting line submitted to `LedgerRepository.postEntry` / `saveDraft`.
class PostingDraft {
  final String accountUuid;
  final String? personUuid;
  final int debitMinor;
  final int creditMinor;
  final String currencyCode;
  final String? dueDate;
  final List<String> tagUuids;

  const PostingDraft({
    required this.accountUuid,
    this.personUuid,
    this.debitMinor = 0,
    this.creditMinor = 0,
    required this.currencyCode,
    this.dueDate,
    this.tagUuids = const [],
  });

  const PostingDraft.debit({
    required this.accountUuid,
    required int amountMinor,
    required this.currencyCode,
    this.personUuid,
    this.dueDate,
    this.tagUuids = const [],
  })  : debitMinor = amountMinor,
        creditMinor = 0;

  const PostingDraft.credit({
    required this.accountUuid,
    required int amountMinor,
    required this.currencyCode,
    this.personUuid,
    this.dueDate,
    this.tagUuids = const [],
  })  : debitMinor = 0,
        creditMinor = amountMinor;
}

/// Unpersisted receipt line item submitted along with a receipt `EntryDraft`.
class ReceiptItemDraft {
  final String name;
  final double qty;
  final int unitPriceMinor;
  final int lineTotalMinor;
  final String expenseAccountUuid;
  final List<String> assigneePersonUuids;
  final List<String> components;

  const ReceiptItemDraft({
    required this.name,
    this.qty = 1.0,
    required this.unitPriceMinor,
    required this.lineTotalMinor,
    required this.expenseAccountUuid,
    required this.assigneePersonUuids,
    this.components = const [],
  });
}

/// Unpersisted journal entry bundle submitted to `LedgerRepository`.
class EntryDraft {
  /// Optional existing draft UUID when updating/posting an existing draft.
  final String? uuid;
  final String date;
  final EntryKind kind;
  final String? merchantUuid;
  final String? memo;
  final String? externalRef;
  final List<PostingDraft> postings;
  final List<ReceiptItemDraft> receiptItems;

  const EntryDraft({
    this.uuid,
    required this.date,
    required this.kind,
    this.merchantUuid,
    this.memo,
    this.externalRef,
    required this.postings,
    this.receiptItems = const [],
  });
}

/// Request to reconcile an open debit posting against a credit posting.
class ReconciliationRequest {
  final String debitPostingUuid;
  final String creditPostingUuid;
  final int amountMinor;
  final int? reconciledAt;

  const ReconciliationRequest({
    required this.debitPostingUuid,
    required this.creditPostingUuid,
    required this.amountMinor,
    this.reconciledAt,
  });
}

/// One wallet/bank leg used when reconciling a balance via
/// [BalanceReconciliationReason.transfer] (e.g. a split credit card payment
/// funded by both a wallet and a savings account).
class ReconciliationTransferLeg {
  final String accountUuid;
  final int amountMinor;

  const ReconciliationTransferLeg({
    required this.accountUuid,
    required this.amountMinor,
  });
}

/// Inclusive ISO date range (`YYYY-MM-DD`).
class DateRange {
  final String startDate;
  final String endDate;

  const DateRange({required this.startDate, required this.endDate});

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DateRange &&
          startDate == other.startDate &&
          endDate == other.endDate;

  @override
  int get hashCode => Object.hash(startDate, endDate);
}

/// Filter parameters for querying the ledger activity feed.
class ActivityFilter {
  final String? accountUuid;
  final String? personUuid;
  final String? tagUuid;
  final EntryKind? kind;
  final String? startDate;
  final String? endDate;
  final String? searchQuery;
  final bool includeVoid;
  final int? limit;

  const ActivityFilter({
    this.accountUuid,
    this.personUuid,
    this.tagUuid,
    this.kind,
    this.startDate,
    this.endDate,
    this.searchQuery,
    this.includeVoid = false,
    this.limit,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ActivityFilter &&
          accountUuid == other.accountUuid &&
          personUuid == other.personUuid &&
          tagUuid == other.tagUuid &&
          kind == other.kind &&
          startDate == other.startDate &&
          endDate == other.endDate &&
          searchQuery == other.searchQuery &&
          includeVoid == other.includeVoid &&
          limit == other.limit;

  @override
  int get hashCode => Object.hash(
        accountUuid,
        personUuid,
        tagUuid,
        kind,
        startDate,
        endDate,
        searchQuery,
        includeVoid,
        limit,
      );
}

/// 1:1 credit/loan behavioral profile (`credit_profiles`).
class CreditProfile {
  final String accountUuid;
  final int? creditLimitMinor;
  final int? statementDay;
  final int? dueDay;
  final int? interestRateBps;
  final CreditRepaymentMode repaymentMode;
  final SyncMeta sync;

  const CreditProfile({
    required this.accountUuid,
    this.creditLimitMinor,
    this.statementDay,
    this.dueDay,
    this.interestRateBps,
    this.repaymentMode = CreditRepaymentMode.hybrid,
    this.sync = const SyncMeta(),
  });

  CreditProfile copyWith({
    String? accountUuid,
    int? creditLimitMinor,
    int? statementDay,
    int? dueDay,
    int? interestRateBps,
    CreditRepaymentMode? repaymentMode,
    SyncMeta? sync,
  }) {
    return CreditProfile(
      accountUuid: accountUuid ?? this.accountUuid,
      creditLimitMinor: creditLimitMinor ?? this.creditLimitMinor,
      statementDay: statementDay ?? this.statementDay,
      dueDay: dueDay ?? this.dueDay,
      interestRateBps: interestRateBps ?? this.interestRateBps,
      repaymentMode: repaymentMode ?? this.repaymentMode,
      sync: sync ?? this.sync,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CreditProfile &&
          accountUuid == other.accountUuid &&
          creditLimitMinor == other.creditLimitMinor &&
          statementDay == other.statementDay &&
          dueDay == other.dueDay &&
          interestRateBps == other.interestRateBps &&
          repaymentMode == other.repaymentMode &&
          sync == other.sync;

  @override
  int get hashCode => Object.hash(
        accountUuid,
        creditLimitMinor,
        statementDay,
        dueDay,
        interestRateBps,
        repaymentMode,
        sync,
      );
}

/// Many-to-many allocation row (`occurrence_allocations`) linking payments or
/// manual settlements to an immutable [ScheduleOccurrence].
class OccurrenceAllocation {
  final String uuid;
  final String occurrenceUuid;
  final String? entryUuid;
  final OccurrenceAllocationKind allocationKind;
  final int principalMinor;
  final int interestMinor;
  final int feeMinor;
  final String allocatedAt;
  final SyncMeta sync;

  const OccurrenceAllocation({
    required this.uuid,
    required this.occurrenceUuid,
    this.entryUuid,
    this.allocationKind = OccurrenceAllocationKind.payment,
    this.principalMinor = 0,
    this.interestMinor = 0,
    this.feeMinor = 0,
    required this.allocatedAt,
    this.sync = const SyncMeta(),
  });

  int get totalMinor => principalMinor + interestMinor + feeMinor;

  OccurrenceAllocation copyWith({
    String? uuid,
    String? occurrenceUuid,
    String? entryUuid,
    OccurrenceAllocationKind? allocationKind,
    int? principalMinor,
    int? interestMinor,
    int? feeMinor,
    String? allocatedAt,
    SyncMeta? sync,
  }) {
    return OccurrenceAllocation(
      uuid: uuid ?? this.uuid,
      occurrenceUuid: occurrenceUuid ?? this.occurrenceUuid,
      entryUuid: entryUuid ?? this.entryUuid,
      allocationKind: allocationKind ?? this.allocationKind,
      principalMinor: principalMinor ?? this.principalMinor,
      interestMinor: interestMinor ?? this.interestMinor,
      feeMinor: feeMinor ?? this.feeMinor,
      allocatedAt: allocatedAt ?? this.allocatedAt,
      sync: sync ?? this.sync,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is OccurrenceAllocation &&
          uuid == other.uuid &&
          occurrenceUuid == other.occurrenceUuid &&
          entryUuid == other.entryUuid &&
          allocationKind == other.allocationKind &&
          principalMinor == other.principalMinor &&
          interestMinor == other.interestMinor &&
          feeMinor == other.feeMinor &&
          allocatedAt == other.allocatedAt &&
          sync == other.sync;

  @override
  int get hashCode => Object.hash(
        uuid,
        occurrenceUuid,
        entryUuid,
        allocationKind,
        principalMinor,
        interestMinor,
        feeMinor,
        allocatedAt,
        sync,
      );
}

/// Historical credit limit adjustment (`credit_limit_history`).
class CreditLimitHistoryEntry {
  final String uuid;
  final String accountUuid;
  final String effectiveDate;
  final int? previousLimitMinor;
  final int newLimitMinor;
  final CreditLimitChangeKind kind;
  final String? expiresOn;
  final String? notes;
  final SyncMeta sync;

  const CreditLimitHistoryEntry({
    required this.uuid,
    required this.accountUuid,
    required this.effectiveDate,
    this.previousLimitMinor,
    required this.newLimitMinor,
    this.kind = CreditLimitChangeKind.increase,
    this.expiresOn,
    this.notes,
    this.sync = const SyncMeta(),
  });

  int get deltaMinor => newLimitMinor - (previousLimitMinor ?? 0);

  CreditLimitHistoryEntry copyWith({
    String? uuid,
    String? accountUuid,
    String? effectiveDate,
    int? previousLimitMinor,
    int? newLimitMinor,
    CreditLimitChangeKind? kind,
    String? expiresOn,
    String? notes,
    SyncMeta? sync,
  }) {
    return CreditLimitHistoryEntry(
      uuid: uuid ?? this.uuid,
      accountUuid: accountUuid ?? this.accountUuid,
      effectiveDate: effectiveDate ?? this.effectiveDate,
      previousLimitMinor: previousLimitMinor ?? this.previousLimitMinor,
      newLimitMinor: newLimitMinor ?? this.newLimitMinor,
      kind: kind ?? this.kind,
      expiresOn: expiresOn ?? this.expiresOn,
      notes: notes ?? this.notes,
      sync: sync ?? this.sync,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CreditLimitHistoryEntry &&
          uuid == other.uuid &&
          accountUuid == other.accountUuid &&
          effectiveDate == other.effectiveDate &&
          previousLimitMinor == other.previousLimitMinor &&
          newLimitMinor == other.newLimitMinor &&
          kind == other.kind &&
          expiresOn == other.expiresOn &&
          notes == other.notes &&
          sync == other.sync;

  @override
  int get hashCode => Object.hash(
        uuid,
        accountUuid,
        effectiveDate,
        previousLimitMinor,
        newLimitMinor,
        kind,
        expiresOn,
        notes,
        sync,
      );
}
