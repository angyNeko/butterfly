// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

const List<Color> _avatarPalette = [
  Colors.teal,
  Colors.indigo,
  Colors.deepOrange,
  Colors.pink,
  Colors.purple,
  Colors.blue,
  Colors.cyan,
  Colors.amber,
  Colors.green,
];

/// Deterministic avatar accent color derived from a person's display name.
Color avatarColorForName(String name) {
  return _avatarPalette[name.hashCode.abs() % _avatarPalette.length];
}
