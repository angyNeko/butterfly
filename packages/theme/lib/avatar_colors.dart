// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

const List<Color> butterflyAccentPalette = [
  Color(0xFF2563EB), // Azure
  Color(0xFF00B14F), // Maya Emerald
  Color(0xFF00D4C8), // GoTyme Teal
  Color(0xFF007DFE), // GCash Blue
  Color(0xFFF97316), // Tangerine
  Color(0xFFEC4899), // Pink
  Color(0xFF8B5CF6), // Violet
  Color(0xFF10B981), // Green
  Color(0xFFEF4444), // Red
  Color(0xFFEAB308), // Gold
  Color(0xFF6366F1), // Indigo
  Color(0xFF64748B), // Slate
];

/// Deterministic avatar accent color derived from a person's display name.
Color avatarColorForName(String name) {
  return butterflyAccentPalette[
      name.hashCode.abs() % butterflyAccentPalette.length];
}

/// Parses `#RRGGBB` or `#AARRGGBB` hex strings cleanly, returning [fallback]
/// when null or malformed.
Color colorFromHex(String? hex, {Color fallback = const Color(0xFF2563EB)}) {
  if (hex == null || hex.trim().isEmpty) return fallback;
  var cleaned = hex.trim().replaceFirst('#', '');
  if (cleaned.length == 6) {
    cleaned = 'FF$cleaned';
  }
  if (cleaned.length != 8) return fallback;
  final parsed = int.tryParse(cleaned, radix: 16);
  return parsed == null ? fallback : Color(parsed);
}

/// Formats a [Color] as uppercase `#RRGGBB`.
String colorToHex(Color color) {
  final rgb = color.toARGB32() & 0x00FFFFFF;
  return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
}

/// Maps persisted string icon keys from `accounts.icon_key` / `providers.icon_key`
/// to Material rounded icons.
IconData iconForKey(String? key) {
  return switch (key) {
    'payments' => Icons.payments_rounded,
    'work' => Icons.work_rounded,
    'card_giftcard' => Icons.card_giftcard_rounded,
    'savings' => Icons.savings_rounded,
    'restaurant' => Icons.restaurant_rounded,
    'shopping_cart' => Icons.shopping_cart_rounded,
    'directions_car' => Icons.directions_car_rounded,
    'shopping_bag' => Icons.shopping_bag_rounded,
    'receipt_long' => Icons.receipt_long_rounded,
    'movie' => Icons.movie_rounded,
    'medical_services' => Icons.medical_services_rounded,
    'spa' => Icons.spa_rounded,
    'account_balance' => Icons.account_balance_rounded,
    'credit_card' => Icons.credit_card_rounded,
    'shield' => Icons.shield_rounded,
    'health_and_safety' => Icons.health_and_safety_rounded,
    'home_work' => Icons.home_work_rounded,
    'category' => Icons.category_rounded,
    _ => Icons.account_balance_wallet_rounded,
  };
}
