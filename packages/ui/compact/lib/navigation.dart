// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Named tab indices for [CompactShell]'s floating HyperGlass dock.
abstract final class CompactTabs {
  static const int home = 0;
  static const int finance = 1;
  static const int transactions = 2;
  static const int people = 3;
  static const int manage = 4;
}

class CompactTabController extends Notifier<int> {
  @override
  int build() => CompactTabs.home;

  void selectTab(int index) => state = index;
}

final compactTabProvider = NotifierProvider<CompactTabController, int>(
  CompactTabController.new,
);
