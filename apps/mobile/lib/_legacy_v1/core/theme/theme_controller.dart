// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/database_provider.dart';

class ThemeController extends Notifier<ThemeMode> {
  static const _settingKey = 'theme_mode';

  @override
  ThemeMode build() {
    loadTheme();
    return ThemeMode.system;
  }

  Future<void> loadTheme() async {
    final db = ref.read(dbProvider);
    final saved = await db.getSetting(_settingKey);
    if (saved != null) {
      state = _fromString(saved);
    }
  }

  Future<void> setTheme(ThemeMode mode) async {
    state = mode;
    final db = ref.read(dbProvider);
    await db.saveSetting(_settingKey, mode.name);
  }

  static ThemeMode _fromString(String value) {
    return ThemeMode.values.firstWhere(
      (mode) => mode.name == value,
      orElse: () => ThemeMode.system,
    );
  }
}

final themeControllerProvider = NotifierProvider<ThemeController, ThemeMode>(
  ThemeController.new,
);
