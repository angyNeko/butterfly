// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/foundation.dart';

import '../services/ota_update_service.dart';

enum UpdateInstallPhase { prompt, downloading, installing, done, error }

class UpdateInstallState {
  final UpdateInstallPhase phase;
  final int receivedBytes;
  final int totalBytes;
  final String? error;

  const UpdateInstallState({
    this.phase = UpdateInstallPhase.prompt,
    this.receivedBytes = 0,
    this.totalBytes = -1,
    this.error,
  });

  double? get progress =>
      totalBytes > 0 ? (receivedBytes / totalBytes).clamp(0.0, 1.0) : null;

  UpdateInstallState copyWith({
    UpdateInstallPhase? phase,
    int? receivedBytes,
    int? totalBytes,
    String? error,
  }) {
    return UpdateInstallState(
      phase: phase ?? this.phase,
      receivedBytes: receivedBytes ?? this.receivedBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      error: error,
    );
  }
}

/// Controller driving the APK download & installation workflow for a [ReleaseInfo].
class UpdateController extends ChangeNotifier {
  final ReleaseInfo release;
  UpdateInstallState _state;

  UpdateController(this.release)
    : _state = UpdateInstallState(totalBytes: release.apkSizeBytes ?? -1);

  UpdateInstallState get state => _state;

  Future<bool> startUpdate() async {
    _emit(
      UpdateInstallState(
        phase: UpdateInstallPhase.downloading,
        receivedBytes: 0,
        totalBytes: release.apkSizeBytes ?? -1,
      ),
    );

    try {
      if (!await OtaUpdateService.canInstallPackages()) {
        final granted = await OtaUpdateService.requestInstallPermission();
        if (!granted) {
          _emit(
            _state.copyWith(
              phase: UpdateInstallPhase.error,
              error: 'Please allow installing updates from this app in Android settings, then try again.',
            ),
          );
          return false;
        }
      }

      final apkFile = await OtaUpdateService.downloadApk(
        release,
        onProgress: (received, total) {
          _emit(
            _state.copyWith(
              receivedBytes: received,
              totalBytes: total > 0 ? total : _state.totalBytes,
            ),
          );
        },
      );

      _emit(_state.copyWith(phase: UpdateInstallPhase.installing));
      await OtaUpdateService.installApk(apkFile.path);
      _emit(_state.copyWith(phase: UpdateInstallPhase.done));
      return true;
    } catch (e) {
      _emit(
        _state.copyWith(
          phase: UpdateInstallPhase.error,
          error: e.toString().replaceFirst('Exception: ', ''),
        ),
      );
      return false;
    }
  }

  void _emit(UpdateInstallState next) {
    _state = next;
    notifyListeners();
  }
}
