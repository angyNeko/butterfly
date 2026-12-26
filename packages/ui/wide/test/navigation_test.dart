// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_theme/theme.dart';
import 'package:butterfly_ui_wide/wide_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('WideFloatingNavBar renders all 5 destinations and dispatches taps',
      (tester) async {
    int? tappedIndex;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: WideFloatingNavBar(
            currentIndex: 0,
            onSelectTab: (idx) => tappedIndex = idx,
          ),
        ),
      ),
    );

    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Finance'), findsOneWidget);
    expect(find.text('Transactions'), findsOneWidget);
    expect(find.text('People'), findsOneWidget);
    expect(find.text('Manage'), findsOneWidget);

    await tester.tap(find.text('Finance'));
    await tester.pump();
    expect(tappedIndex, 1);
  });
}
