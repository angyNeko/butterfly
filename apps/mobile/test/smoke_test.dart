// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_mobile/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Phase 0 workspace bootstrap renders', (tester) async {
    await tester.pumpWidget(const ButterflyMobileBootstrapApp());
    expect(
      find.text('Butterfly Mobile — Phase 0 Workspace Ready'),
      findsOneWidget,
    );
  });
}
