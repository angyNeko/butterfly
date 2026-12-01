// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/foundation.dart';

import '../config/app_storage.dart';
import '../database/sembast_service.dart';

enum StorageGateStatus { checking, needsAccess, ready, error }

class StorageGateState {
  final StorageGateStatus status;
  final SembastService? db;
  final String? error;
  final String location;
  final String appName;
  final bool busy;

  const StorageGateState({
    this.status = StorageGateStatus.checking,
    this.db,
    this.error,
    this.location = 'Documents',
    this.appName = 'This app',
    this.busy = false,
  });

  StorageGateState copyWith({
    StorageGateStatus? status,
    SembastService? db,
    String? error,
    String? location,
    String? appName,
    bool? busy,
  }) {
    return StorageGateState(
      status: status ?? this.status,
      db: db ?? this.db,
      error: error,
      location: location ?? this.location,
      appName: appName ?? this.appName,
      busy: busy ?? this.busy,
    );
  }
}

/// Controller for verifying/requesting Documents folder access and opening Sembast.
class StorageGateController extends ChangeNotifier {
  StorageGateState _state = const StorageGateState();
  StorageGateState get state => _state;

  Future<void> initialize() async {
    _loadMetadata();
    await openIfAllowed();
  }

  Future<void> _loadMetadata() async {
    final location = await AppStorage.displayLocation();
    final appName = await AppStorage.appName();
    _emit(
      _state.copyWith(
        location: location,
        appName: appName.isNotEmpty ? appName : _state.appName,
        error: _state.error,
      ),
    );
  }

  Future<void> openIfAllowed() async {
    try {
      if (!await AppStorage.hasAccess()) {
        _emit(_state.copyWith(status: StorageGateStatus.needsAccess));
        return;
      }
      final db = await SembastService.create();
      _emit(_state.copyWith(status: StorageGateStatus.ready, db: db));
    } catch (e) {
      _emit(
        _state.copyWith(status: StorageGateStatus.error, error: e.toString()),
      );
    }
  }

  Future<void> retry() async {
    _emit(_state.copyWith(status: StorageGateStatus.checking));
    await openIfAllowed();
  }

  /// Requests OS storage access. Returns `true` if granted.
  Future<bool> requestAccess() async {
    _emit(_state.copyWith(busy: true, error: _state.error));
    try {
      final granted = await AppStorage.requestAccess();
      if (granted) {
        await openIfAllowed();
      }
      return granted;
    } finally {
      _emit(_state.copyWith(busy: false, error: _state.error));
    }
  }

  void _emit(StorageGateState next) {
    _state = next;
    notifyListeners();
  }
}
