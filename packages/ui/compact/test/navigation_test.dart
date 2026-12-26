// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_ui_compact/navigation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('CompactTabController defaults to Home and switches tabs cleanly', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(container.read(compactTabProvider), CompactTabs.home);
    container.read(compactTabProvider.notifier).selectTab(CompactTabs.finance);
    expect(container.read(compactTabProvider), CompactTabs.finance);
    container.read(compactTabProvider.notifier).selectTab(CompactTabs.manage);
    expect(container.read(compactTabProvider), CompactTabs.manage);
  });
}
