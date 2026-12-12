// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:test/test.dart';

class _Call {
  final Symbol name;
  final List<Object?> positional;
  final Map<Symbol, Object?> named;
  _Call(this.name, this.positional, this.named);
}

class _LedgerRepo implements LedgerRepository {
  final List<_Call> calls = [];
  String nextEntryUuid = 'entry-new';
  Object? throwOnPost;

  @override
  dynamic noSuchMethod(Invocation i) {
    calls.add(_Call(i.memberName, i.positionalArguments, i.namedArguments));
    if (i.memberName == #postReceipt) {
      if (throwOnPost != null) return Future<String>.error(throwOnPost!);
      return Future<String>.value(nextEntryUuid);
    }
    if (i.memberName == #voidAndRepost) {
      return Future<String>.value('void-entry');
    }
    return Future<void>.value();
  }
}

class _MerchantRepo implements MerchantRepository {
  final List<_Call> calls = [];
  final List<Merchant> merchants = [];
  final List<MerchantAlias> aliases = [];

  @override
  Stream<List<Merchant>> watchAll({bool includeArchived = false}) =>
      Stream.value(List.of(merchants));

  @override
  Stream<List<MerchantAlias>> watchAliases({String? merchantUuid}) =>
      Stream.value(List.of(aliases));

  @override
  Future<Merchant?> getByUuid(String uuid) async =>
      merchants.where((m) => m.uuid == uuid).firstOrNull;

  @override
  Future<MerchantAlias?> resolveByRawPattern(String rawPattern) async => null;

  @override
  Future<void> upsert(Merchant merchant) async {
    calls.add(_Call(#upsert, [merchant], const {}));
    merchants.removeWhere((m) => m.uuid == merchant.uuid);
    merchants.add(merchant);
  }

  @override
  Future<void> upsertAlias(MerchantAlias alias) async {
    calls.add(_Call(#upsertAlias, [alias], const {}));
    aliases.add(alias);
  }

  @override
  dynamic noSuchMethod(Invocation i) {
    calls.add(_Call(i.memberName, i.positionalArguments, i.namedArguments));
    return Future<void>.value();
  }
}

class _StagedEventRepo implements StagedEventRepository {
  final List<_Call> calls = [];

  @override
  dynamic noSuchMethod(Invocation i) {
    calls.add(_Call(i.memberName, i.positionalArguments, i.namedArguments));
    return Future<void>.value();
  }
}

class _AttachmentRepo implements AttachmentRepository {
  final List<Attachment> upserted = [];

  @override
  Future<void> upsert(Attachment attachment) async {
    upserted.add(attachment);
  }

  @override
  dynamic noSuchMethod(Invocation i) => Future<void>.value();
}

const _self = Person(uuid: 'p-self', name: 'Me', isSelf: true);
const _friend = Person(uuid: 'p-friend', name: 'Alex');

ReceiptItemDraft _item({
  String name = 'Coffee',
  int total = 15000,
  String expense = 'exp-food',
}) =>
    ReceiptItemDraft(
      name: name,
      qty: 1,
      unitPriceMinor: total,
      lineTotalMinor: total,
      expenseAccountUuid: expense,
      assigneePersonUuids: const ['p-self'],
    );

void main() {
  late _LedgerRepo ledger;
  late _MerchantRepo merchants;
  late _StagedEventRepo staged;
  late _AttachmentRepo attachments;
  late ReceiptActions actions;

  setUp(() {
    ledger = _LedgerRepo();
    merchants = _MerchantRepo();
    staged = _StagedEventRepo();
    attachments = _AttachmentRepo();
    actions = ReceiptActions(
      ledger: ledger,
      merchants: merchants,
      stagedEvents: staged,
      attachments: attachments,
      clock: () => DateTime.utc(2026, 4, 15, 12, 0),
    );
  });

  test('rejects empty items, missing payer, or self payer without payment account',
      () async {
    final empty = await actions.saveReceipt(
      const ReceiptSaveDraft(
        date: '2026-04-15',
        people: [_self],
        payerPersonUuid: 'p-self',
        paymentAccountUuid: 'acc-1',
        currencyCode: 'PHP',
        items: [],
      ),
    );
    expect(empty.isSuccess, isFalse);
    expect(empty.error, contains('item'));

    final noPayer = await actions.saveReceipt(
      ReceiptSaveDraft(
        date: '2026-04-15',
        people: const [_self],
        payerPersonUuid: null,
        paymentAccountUuid: 'acc-1',
        currencyCode: 'PHP',
        items: [_item()],
      ),
    );
    expect(noPayer.isSuccess, isFalse);
    expect(noPayer.error, contains('paid'));

    final noAccount = await actions.saveReceipt(
      ReceiptSaveDraft(
        date: '2026-04-15',
        people: const [_self, _friend],
        payerPersonUuid: 'p-self',
        paymentAccountUuid: null,
        currencyCode: 'PHP',
        items: [_item()],
      ),
    );
    expect(noAccount.isSuccess, isFalse);
    expect(noAccount.error, contains('payment account'));
    expect(ledger.calls, isEmpty);
  });

  test('non-self payer succeeds without paymentAccountUuid and clears it',
      () async {
    final result = await actions.saveReceipt(
      ReceiptSaveDraft(
        date: '2026-04-15',
        people: const [_self, _friend],
        payerPersonUuid: 'p-friend',
        paymentAccountUuid: 'acc-should-be-ignored',
        currencyCode: 'PHP',
        items: [_item()],
        memo: '  lunch split  ',
      ),
    );
    expect(result.isSuccess, isTrue);
    expect(result.entryUuid, 'entry-new');
    final post = ledger.calls.single;
    expect(post.name, #postReceipt);
    expect(post.named[#paymentAccountUuid], isNull);
    expect(post.named[#memo], 'lunch split');
  });

  test(
      'auto-creates merchant, voids & relinks old/linked entries, updates staged events, and saves attachment',
      () async {
    final result = await actions.saveReceipt(
      ReceiptSaveDraft(
        date: '2026-04-15',
        people: const [_self, _friend],
        payerPersonUuid: 'p-self',
        paymentAccountUuid: 'acc-card',
        currencyCode: 'PHP',
        items: [
          _item(name: 'Latte', total: 20000, expense: 'exp-coffee'),
          _item(name: 'Cake', total: 50000, expense: 'exp-dining'),
        ],
        selectedMerchantUuid: kAutoCreateMerchantSentinel,
        newMerchantName: 'Cafe Luna',
        rawSourceName: 'CAFE LUNA INC',
        existingEntryUuid: 'old-rcpt',
        linkedExpenseUuid: 'old-exp',
        linkedStagedEventUuids: const {'ev-1', 'ev-2'},
        unlinkedStagedEventUuids: const {'ev-2', 'ev-3'},
        attachment: const ReceiptAttachmentDraft(
          relativePath: 'receipts/r1.jpg',
          sha256: 'abc123',
        ),
      ),
    );

    expect(result.isSuccess, isTrue, reason: result.error);
    expect(result.entryUuid, 'entry-new');
    expect(result.resolvedMerchantUuid, isNotNull);
    expect(merchants.merchants.single.name, 'Cafe Luna');
    expect(
      merchants.merchants.single.defaultExpenseAccountUuid,
      'exp-dining',
    );
    expect(
      merchants.aliases.any((a) => a.defaultAccountUuid == 'acc-card'),
      isTrue,
    );

    // Voided both superseded entries before posting.
    final voidCalls = ledger.calls
        .where((c) => c.name == #voidAndRepost)
        .map((c) => c.positional.single)
        .toList();
    expect(voidCalls, ['old-rcpt', 'old-exp']);

    final postCall = ledger.calls.singleWhere((c) => c.name == #postReceipt);
    expect(postCall.named[#externalRef], 'notif:ev-1');
    expect(postCall.named[#merchantUuid], result.resolvedMerchantUuid);

    // Relinked both voided entries to newEntryUuid.
    final relinks = staged.calls.where((c) => c.name == #relinkEntry).toList();
    expect(relinks.map((c) => c.positional), [
      ['old-rcpt', 'entry-new'],
      ['old-exp', 'entry-new'],
    ]);

    // Confirmed ev-1 & ev-2; reset only ev-3 (not ev-2) back to pending.
    final statusUpdates =
        staged.calls.where((c) => c.name == #updateStatus).toList();
    expect(statusUpdates, hasLength(3));
    expect(statusUpdates[0].positional, ['ev-1', StagedEventStatus.confirmed]);
    expect(statusUpdates[0].named[#linkedEntryUuid], 'entry-new');
    expect(statusUpdates[1].positional, ['ev-2', StagedEventStatus.confirmed]);
    expect(statusUpdates[2].positional, ['ev-3', StagedEventStatus.pending]);
    expect(statusUpdates[2].named[#linkedEntryUuid], isNull);

    // Persisted attachment with clock timestamp.
    expect(attachments.upserted, hasLength(1));
    expect(attachments.upserted.single.entryUuid, 'entry-new');
    expect(attachments.upserted.single.relativePath, 'receipts/r1.jpg');
    expect(
      attachments.upserted.single.sync.updatedAt,
      DateTime.utc(2026, 4, 15, 12, 0).millisecondsSinceEpoch,
    );
  });

  test('returns failure message on LedgerException', () async {
    ledger.throwOnPost = const LedgerException('Unbalanced split');
    final result = await actions.saveReceipt(
      ReceiptSaveDraft(
        date: '2026-04-15',
        people: const [_self],
        payerPersonUuid: 'p-self',
        paymentAccountUuid: 'acc-1',
        currencyCode: 'PHP',
        items: [_item()],
      ),
    );
    expect(result.isSuccess, isFalse);
    expect(result.error, 'Unbalanced split');
  });
}
