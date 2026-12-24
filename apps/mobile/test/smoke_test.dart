// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_mobile/db/app_db.dart';
import 'package:butterfly_mobile/main.dart';
import 'package:butterfly_ui_compact/compact_ui.dart';
import 'package:butterfly_ui_wide/wide_ui.dart';
import 'package:drift/drift.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  testWidgets('Mobile compact viewport renders CompactShell and Masterdata Hub',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({
      'butterfly.pref.has_completed_onboarding': true,
    });
    final prefs = await SharedPreferences.getInstance();
    final db = AppDatabase.inMemory();
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: buildMobileRepositoryOverrides(db: db, prefs: prefs),
        child: const ButterflyMobileApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(CompactShell), findsOneWidget);
    expect(find.byType(WideShell), findsNothing);
    expect(find.text('Manage'), findsOneWidget);

    await tester.tap(find.text('Manage'));
    await tester.pumpAndSettle();

    expect(find.byType(CompactManageHub), findsOneWidget);
    expect(find.text('Wallets & Cards'), findsOneWidget);
    expect(find.text('Categories'), findsOneWidget);
    expect(find.text('Banks & E-Wallets'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('Mobile tablet viewport renders WideShell and Master-Detail Hub',
      (tester) async {
    tester.view.physicalSize = const Size(1024, 768);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({
      'butterfly.pref.has_completed_onboarding': true,
    });
    final prefs = await SharedPreferences.getInstance();
    final db = AppDatabase.inMemory();
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: buildMobileRepositoryOverrides(db: db, prefs: prefs),
        child: const ButterflyMobileApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(WideShell), findsOneWidget);
    expect(find.byType(CompactShell), findsNothing);
    expect(find.byType(WideFloatingNavBar), findsOneWidget);

    await tester.tap(find.byIcon(Icons.tune_outlined));
    await tester.pumpAndSettle();

    expect(find.byType(WideManageHub), findsOneWidget);
    expect(find.text('Wallets & Cards'), findsWidgets);
    expect(find.text('Categories'), findsWidgets);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
