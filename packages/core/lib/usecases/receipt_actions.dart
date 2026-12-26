// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:riverpod/riverpod.dart';

import '../models/entity_models.dart';
import '../models/enums.dart';
import '../models/ledger_exceptions.dart';
import '../models/ledger_models.dart';
import '../models/sync_meta.dart';
import '../repos/providers.dart';
import '../repos/repositories.dart';
import '../utils/merchant_matcher.dart';
import '../utils/uuid_v7.dart';

/// Attachment metadata produced by receipt OCR / image capture.
class ReceiptAttachmentDraft {
  final String relativePath;
  final String sha256;
  final String mimeType;

  const ReceiptAttachmentDraft({
    required this.relativePath,
    required this.sha256,
    this.mimeType = 'image/jpeg',
  });
}

/// Form input collected by compact and wide receipt editors before persisting.
class ReceiptSaveDraft {
  final String date;
  final List<Person> people;
  final String? payerPersonUuid;
  final String? paymentAccountUuid;
  final String currencyCode;
  final List<ReceiptItemDraft> items;
  final String? selectedMerchantUuid;
  final String? newMerchantName;
  final String? rawSourceName;
  final String? memo;
  final String? existingEntryUuid;
  final String? linkedExpenseUuid;
  final String? linkedExpenseExternalRef;
  final Set<String> linkedStagedEventUuids;
  final Set<String> unlinkedStagedEventUuids;
  final ReceiptAttachmentDraft? attachment;

  const ReceiptSaveDraft({
    required this.date,
    required this.people,
    required this.payerPersonUuid,
    this.paymentAccountUuid,
    required this.currencyCode,
    required this.items,
    this.selectedMerchantUuid,
    this.newMerchantName,
    this.rawSourceName,
    this.memo,
    this.existingEntryUuid,
    this.linkedExpenseUuid,
    this.linkedExpenseExternalRef,
    this.linkedStagedEventUuids = const {},
    this.unlinkedStagedEventUuids = const {},
    this.attachment,
  });
}

/// Outcome of [ReceiptActions.saveReceipt].
class ReceiptSaveResult {
  final String? entryUuid;
  final String? resolvedMerchantUuid;
  final String? error;

  const ReceiptSaveResult.success({
    required String this.entryUuid,
    this.resolvedMerchantUuid,
  }) : error = null;

  const ReceiptSaveResult.failure(String this.error)
      : entryUuid = null,
        resolvedMerchantUuid = null;

  bool get isSuccess => error == null;
}

/// Shared receipt persistence use-case for compact and wide editors.
///
/// Validates payer/items, resolves or auto-creates the merchant/alias, voids
/// any superseded receipt or linked full-amount expense, posts the split
/// receipt, relinks/updates staged notification events, and persists any OCR
/// image attachment.
class ReceiptActions {
  final LedgerRepository ledger;
  final MerchantRepository merchants;
  final StagedEventRepository stagedEvents;
  final AttachmentRepository attachments;
  final DateTime Function() clock;

  const ReceiptActions({
    required this.ledger,
    required this.merchants,
    required this.stagedEvents,
    required this.attachments,
    this.clock = DateTime.now,
  });

  Future<ReceiptSaveResult> saveReceipt(ReceiptSaveDraft draft) async {
    if (draft.items.isEmpty) {
      return const ReceiptSaveResult.failure(
        'Add at least one receipt item.',
      );
    }
    if (draft.payerPersonUuid == null || draft.people.isEmpty) {
      return const ReceiptSaveResult.failure(
        'Select who paid the receipt.',
      );
    }
    final self =
        draft.people.where((p) => p.isSelf).firstOrNull ?? draft.people.first;
    final isSelfPayer = draft.payerPersonUuid == self.uuid;
    if (isSelfPayer && draft.paymentAccountUuid == null) {
      return const ReceiptSaveResult.failure(
        'Select the payment account you used.',
      );
    }

    for (final item in draft.items) {
      if (item.lineTotalMinor <= 0) {
        return ReceiptSaveResult.failure(
          'Item "${item.name}" must have an amount greater than 0.',
        );
      }
      if (item.assigneePersonUuids.isEmpty) {
        return ReceiptSaveResult.failure(
          'Assign at least one person to "${item.name}".',
        );
      }
      if (item.expenseAccountUuid.trim().isEmpty) {
        return ReceiptSaveResult.failure(
          'Select an expense category for "${item.name}".',
        );
      }
    }

    try {
      final trimmedMemo = draft.memo?.trim();
      final memo =
          (trimmedMemo == null || trimmedMemo.isEmpty) ? null : trimmedMemo;
      final resolvedMerchantUuid = await resolveOrCreateReceiptMerchant(
        merchantRepo: merchants,
        selectedMerchantUuid: draft.selectedMerchantUuid,
        newMerchantName:
            draft.selectedMerchantUuid == kAutoCreateMerchantSentinel
                ? draft.newMerchantName
                : null,
        rawSourceName: draft.rawSourceName,
        defaultExpenseAccountUuid:
            dominantReceiptExpenseAccountUuid(draft.items),
        defaultPaymentAccountUuid:
            isSelfPayer ? draft.paymentAccountUuid : null,
      );

      final toVoidAndRelink = <String>{
        if (draft.existingEntryUuid != null) draft.existingEntryUuid!,
        if (draft.linkedExpenseUuid != null) draft.linkedExpenseUuid!,
      };

      final externalRef = draft.linkedExpenseExternalRef ??
          (draft.linkedStagedEventUuids.isNotEmpty
              ? 'notif:${draft.linkedStagedEventUuids.first}'
              : null);

      // Post the replacement receipt FIRST so a validation or DB error never
      // leaves superseded entries voided without a replacement.
      final newEntryUuid = await ledger.postReceipt(
        date: draft.date,
        payerPersonUuid: draft.payerPersonUuid!,
        paymentAccountUuid: isSelfPayer ? draft.paymentAccountUuid : null,
        currencyCode: draft.currencyCode,
        items: draft.items,
        merchantUuid: resolvedMerchantUuid,
        memo: memo,
        externalRef: externalRef,
      );

      for (final oldUuid in toVoidAndRelink) {
        await ledger.voidAndRepost(oldUuid);
        await stagedEvents.relinkEntry(oldUuid, newEntryUuid);
      }
      for (final evUuid in draft.linkedStagedEventUuids) {
        await stagedEvents.updateStatus(
          evUuid,
          StagedEventStatus.confirmed,
          linkedEntryUuid: newEntryUuid,
        );
      }
      for (final evUuid in draft.unlinkedStagedEventUuids) {
        if (!draft.linkedStagedEventUuids.contains(evUuid)) {
          await stagedEvents.updateStatus(
            evUuid,
            StagedEventStatus.pending,
            linkedEntryUuid: null,
          );
        }
      }

      final att = draft.attachment;
      if (att != null) {
        await attachments.upsert(
          Attachment(
            uuid: newUuidV7(),
            entryUuid: newEntryUuid,
            mimeType: att.mimeType,
            relativePath: att.relativePath,
            sha256: att.sha256,
            sync: SyncMeta(
              updatedAt: clock().millisecondsSinceEpoch,
            ),
          ),
        );
      }

      return ReceiptSaveResult.success(
        entryUuid: newEntryUuid,
        resolvedMerchantUuid: resolvedMerchantUuid,
      );
    } on LedgerException catch (e) {
      return ReceiptSaveResult.failure(e.message);
    } catch (e) {
      return ReceiptSaveResult.failure(
        e.toString().replaceFirst('Bad state: ', ''),
      );
    }
  }
}

final receiptActionsProvider = Provider<ReceiptActions>(
  (ref) => ReceiptActions(
    ledger: ref.watch(ledgerRepositoryProvider),
    merchants: ref.watch(merchantRepositoryProvider),
    stagedEvents: ref.watch(stagedEventRepositoryProvider),
    attachments: ref.watch(attachmentRepositoryProvider),
  ),
);
