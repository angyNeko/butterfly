// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget child) => MaterialApp(
      theme: AppTheme.lightTheme,
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

void main() {
  testWidgets('CreditDueSettlementSelector renders match badge and partial split toggle',
      (tester) async {
    CreditDueSettlementCandidate? picked;
    var split = true;
    const cand = CreditDueSettlementCandidate(
      scheduleUuid: 's-1',
      scheduleName: 'BillEase Installment',
      scheduleKind: ScheduleKind.installment,
      occurrenceUuid: 'occ-1',
      sequence: 4,
      dueDate: '2027-01-15',
      amountMinor: 103804,
      principalMinor: 103804,
      currencyCode: 'PHP',
      isCloseAmountMatch: true,
    );

    await tester.pumpWidget(
      _wrap(
        CreditDueSettlementSelector(
          candidates: const [cand],
          selected: cand,
          isRevolvingCreditCard: false,
          paymentAmountMinor: 50000,
          spec: CurrencySpec.php,
          splitRemaining: split,
          onSelected: (c) => picked = c,
          onSplitRemainingChanged: (v) => split = v,
        ),
      ),
    );

    expect(find.text('Settle Scheduled Due'), findsOneWidget);
    expect(find.text('Balance payment only'), findsOneWidget);
    expect(find.text('BillEase Installment (#4)'), findsOneWidget);
    expect(find.text('Match'), findsOneWidget);
    expect(find.textContaining('Keep remaining'), findsOneWidget);

    await tester.tap(find.text('Balance payment only'));
    await tester.pump();
    expect(picked, isNull);
  });

  testWidgets('ExistingDebtPaymentLinkBanner invokes callback on Link tap',
      (tester) async {
    UnlinkedPostedDebtPayment? linked;
    const payment = UnlinkedPostedDebtPayment(
      entryUuid: 'e-1',
      date: '2026-12-24',
      principalMinor: 300000,
      totalOutflowMinor: 300000,
      currencyCode: 'PHP',
      fromWalletUuid: 'w-1',
      fromWalletName: 'Maya Wallet',
      liabilityAccountUuid: 'loan-laz',
      memo: 'Lazada',
    );

    await tester.pumpWidget(
      _wrap(
        ExistingDebtPaymentLinkBanner(
          unlinkedPayments: const [payment],
          dueAmountMinor: 694253,
          spec: CurrencySpec.php,
          onLinkPayment: (p) => linked = p,
        ),
      ),
    );

    expect(find.text('Already logged? Link existing payment'), findsOneWidget);
    expect(find.text('Link Partial'), findsOneWidget);
    await tester.tap(find.text('Link Partial'));
    await tester.pump();
    expect(linked?.entryUuid, 'e-1');
  });

  testWidgets('CreditScheduleDriftBanner shows un-capped badge and triggers Reconcile',
      (tester) async {
    CreditScheduleDriftItem? reconciled;
    const item = CreditScheduleDriftItem(
      liabilityAccountUuid: 'loan-hc',
      liabilityAccountName: 'Home Credit',
      ledgerBalanceMinor: 0,
      scheduledUnpaidPrincipalMinor: 4075400,
      excessScheduledPrincipalMinor: 4075400,
    );

    await tester.pumpWidget(
      _wrap(
        CreditScheduleDriftBanner(
          items: const [item],
          spec: CurrencySpec.php,
          onReconcile: (i) => reconciled = i,
        ),
      ),
    );

    expect(find.text('Schedule vs. balance mismatch (1 item)'), findsOneWidget);
    expect(find.text('Forecast un-capped'), findsOneWidget);
    await tester.tap(find.text('Reconcile'));
    await tester.pump();
    expect(reconciled?.liabilityAccountName, 'Home Credit');
  });
}
