import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../main.dart';

// The modern Riverpod approach uses a Notifier class to manage state
class ThemeNotifier extends Notifier<ThemeMode> {
  static const _settingKey = 'theme_mode';

  @override
  ThemeMode build() {
    loadTheme();
    return ThemeMode.system; // Default to system theme until loaded
  }

  Future<void> loadTheme() async {
    final db = ref.read(dbProvider);
    final saved = await db.getSetting(_settingKey);
    if (saved != null) {
      state = _fromString(saved);
    }
  }

  Future<void> setTheme(ThemeMode mode) async {
    state = mode; // Updates the theme and rebuilds the app immediately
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

// Create the provider referencing your new class
final themeModeProvider = NotifierProvider<ThemeNotifier, ThemeMode>(ThemeNotifier.new);