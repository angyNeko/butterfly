// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'sembast_service.dart';

/// Global provider for the initialized Sembast database service.
final dbProvider = Provider<SembastService>((ref) {
  throw UnimplementedError('SembastService has not been initialized');
});

/// Runtime app display name resolved from Android `app_name` (e.g.
/// `Red Cracker` or `Red Cracker (Dev)`).
final appNameProvider = Provider<String>((ref) => 'Red Cracker');

/// Monotonic counter bumped whenever any controller mutates persisted data.
/// Feature controllers watch this so all screens stay in sync without
/// cross-feature imports or manual `.then((_) => setState(() {}))` callbacks.
class DataRevisionNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final dataRevisionProvider = NotifierProvider<DataRevisionNotifier, int>(
  DataRevisionNotifier.new,
);
