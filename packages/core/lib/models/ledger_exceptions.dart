// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

/// Base class for domain invariant violations thrown by [LedgerRepository]
/// and masterdata repositories.
class LedgerException implements Exception {
  final String message;
  const LedgerException(this.message);

  @override
  String toString() => '$runtimeType: $message';
}

/// Thrown when an entry's postings do not balance (`SUM(debit) != SUM(credit)`)
/// for one or more currencies.
class UnbalancedEntryException extends LedgerException {
  final String currencyCode;
  final int totalDebitMinor;
  final int totalCreditMinor;

  const UnbalancedEntryException({
    required this.currencyCode,
    required this.totalDebitMinor,
    required this.totalCreditMinor,
  }) : super(
          'Entry is unbalanced for $currencyCode: '
          'debit=$totalDebitMinor != credit=$totalCreditMinor',
        );
}

/// Thrown when a posting violates structural constraints (e.g. negative amount,
/// both debit & credit non-zero, fewer than 2 lines, or missing person on AR/AP).
class InvalidPostingException extends LedgerException {
  const InvalidPostingException(super.message);
}

/// Thrown when attempting to mutate or hard-delete a posted or voided entry.
class ImmutablePostedEntryException extends LedgerException {
  final String entryUuid;
  const ImmutablePostedEntryException(this.entryUuid)
      : super(
          'Entry $entryUuid is immutable once posted; use voidAndRepost instead.',
        );
}

/// Thrown when a reconciliation exceeds the remaining unreconciled balance of
/// either the debit or credit posting.
class OverReconciliationException extends LedgerException {
  final int requestedMinor;
  final int remainingMinor;

  const OverReconciliationException({
    required this.requestedMinor,
    required this.remainingMinor,
  }) : super(
          'Cannot reconcile $requestedMinor minor units; '
          'only $remainingMinor remaining.',
        );
}

/// Thrown when attempting to delete or archive a protected system record
/// (such as `Me` or `is_system = true` accounts).
class SystemRecordProtectedException extends LedgerException {
  const SystemRecordProtectedException(super.message);
}
