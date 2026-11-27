import 'package:flutter/material.dart';

enum CategoryType {
  expense,
  income,
  both;

  static CategoryType fromString(String? raw) {
    switch (raw) {
      case 'income':
        return CategoryType.income;
      case 'both':
        return CategoryType.both;
      default:
        return CategoryType.expense;
    }
  }
}

/// Spending or income category used across receipts, items, and transactions.
class FinanceCategory {
  final String categoryId;
  String name;
  String iconKey;
  int colorValue;
  CategoryType type;
  final bool isBuiltIn;
  bool archived;

  FinanceCategory({
    required this.categoryId,
    required this.name,
    required this.iconKey,
    required this.colorValue,
    this.type = CategoryType.expense,
    this.isBuiltIn = false,
    this.archived = false,
  });

  Color get color => Color(colorValue);

  IconData get icon => iconForKey(iconKey);

  bool matchesType(CategoryType requested) {
    if (requested == CategoryType.both) return true;
    return type == CategoryType.both || type == requested;
  }

  Map<String, dynamic> toMap() => {
        'categoryId': categoryId,
        'name': name,
        'iconKey': iconKey,
        'colorValue': colorValue,
        'type': type.name,
        'isBuiltIn': isBuiltIn,
        'archived': archived,
      };

  factory FinanceCategory.fromMap(Map<String, dynamic> map) => FinanceCategory(
        categoryId: map['categoryId'] as String,
        name: map['name'] as String,
        iconKey: map['iconKey'] as String? ?? 'category',
        colorValue: (map['colorValue'] as num?)?.toInt() ?? 0xFF607D8B,
        type: CategoryType.fromString(map['type'] as String?),
        isBuiltIn: map['isBuiltIn'] as bool? ?? false,
        archived: map['archived'] as bool? ?? false,
      );

  // Built-in category IDs
  static const String foodDiningId = 'food_dining';
  static const String groceriesId = 'groceries';
  static const String coffeeSnacksId = 'coffee_snacks';
  static const String transportId = 'transport';
  static const String shoppingId = 'shopping';
  static const String billsUtilitiesId = 'bills_utilities';
  static const String entertainmentId = 'entertainment';
  static const String healthId = 'health';
  static const String salaryId = 'salary';
  static const String freelanceId = 'freelance';
  static const String otherId = 'other';

  static List<FinanceCategory> builtInDefaults() => [
        FinanceCategory(
          categoryId: foodDiningId,
          name: 'Food & Dining',
          iconKey: 'restaurant',
          colorValue: 0xFFE65100,
          type: CategoryType.expense,
          isBuiltIn: true,
        ),
        FinanceCategory(
          categoryId: groceriesId,
          name: 'Groceries',
          iconKey: 'shopping_cart',
          colorValue: 0xFF2E7D32,
          type: CategoryType.expense,
          isBuiltIn: true,
        ),
        FinanceCategory(
          categoryId: coffeeSnacksId,
          name: 'Coffee & Snacks',
          iconKey: 'local_cafe',
          colorValue: 0xFF6D4C41,
          type: CategoryType.expense,
          isBuiltIn: true,
        ),
        FinanceCategory(
          categoryId: transportId,
          name: 'Transport',
          iconKey: 'directions_car',
          colorValue: 0xFF1565C0,
          type: CategoryType.expense,
          isBuiltIn: true,
        ),
        FinanceCategory(
          categoryId: shoppingId,
          name: 'Shopping',
          iconKey: 'shopping_bag',
          colorValue: 0xFF8E24AA,
          type: CategoryType.expense,
          isBuiltIn: true,
        ),
        FinanceCategory(
          categoryId: billsUtilitiesId,
          name: 'Bills & Utilities',
          iconKey: 'bolt',
          colorValue: 0xFFF9A825,
          type: CategoryType.expense,
          isBuiltIn: true,
        ),
        FinanceCategory(
          categoryId: entertainmentId,
          name: 'Entertainment',
          iconKey: 'movie',
          colorValue: 0xFFC2185B,
          type: CategoryType.expense,
          isBuiltIn: true,
        ),
        FinanceCategory(
          categoryId: healthId,
          name: 'Health',
          iconKey: 'medical_services',
          colorValue: 0xFFD32F2F,
          type: CategoryType.expense,
          isBuiltIn: true,
        ),
        FinanceCategory(
          categoryId: salaryId,
          name: 'Salary',
          iconKey: 'payments',
          colorValue: 0xFF00796B,
          type: CategoryType.income,
          isBuiltIn: true,
        ),
        FinanceCategory(
          categoryId: freelanceId,
          name: 'Freelance & Bonus',
          iconKey: 'work',
          colorValue: 0xFF00838F,
          type: CategoryType.income,
          isBuiltIn: true,
        ),
        FinanceCategory(
          categoryId: otherId,
          name: 'Other',
          iconKey: 'category',
          colorValue: 0xFF546E7A,
          type: CategoryType.both,
          isBuiltIn: true,
        ),
      ];

  /// Maps raw AI or user-provided category labels to a known built-in slug.
  static String? normalizeCategorySlug(String? raw) {
    if (raw == null) return null;
    final clean = raw.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
    if (clean.isEmpty) return null;

    const knownIds = {
      foodDiningId,
      groceriesId,
      coffeeSnacksId,
      transportId,
      shoppingId,
      billsUtilitiesId,
      entertainmentId,
      healthId,
      salaryId,
      freelanceId,
      otherId,
    };
    if (knownIds.contains(clean)) return clean;

    if (clean.contains('grocer') || clean.contains('supermarket') || clean.contains('mart')) {
      return groceriesId;
    }
    if (clean.contains('coffee') || clean.contains('cafe') || clean.contains('snack') || clean.contains('bakery')) {
      return coffeeSnacksId;
    }
    if (clean.contains('food') || clean.contains('dining') || clean.contains('restaurant') || clean.contains('meal')) {
      return foodDiningId;
    }
    if (clean.contains('transport') || clean.contains('fuel') || clean.contains('gas') || clean.contains('ride') || clean.contains('parking')) {
      return transportId;
    }
    if (clean.contains('shop') || clean.contains('retail') || clean.contains('cloth') || clean.contains('tech')) {
      return shoppingId;
    }
    if (clean.contains('bill') || clean.contains('util') || clean.contains('electric') || clean.contains('internet') || clean.contains('rent')) {
      return billsUtilitiesId;
    }
    if (clean.contains('entertain') || clean.contains('movie') || clean.contains('game') || clean.contains('music')) {
      return entertainmentId;
    }
    if (clean.contains('health') || clean.contains('pharm') || clean.contains('med') || clean.contains('clinic')) {
      return healthId;
    }
    if (clean.contains('salary') || clean.contains('payroll')) {
      return salaryId;
    }
    if (clean.contains('freelance') || clean.contains('bonus') || clean.contains('income')) {
      return freelanceId;
    }
    return otherId;
  }

  static const List<String> selectableIconKeys = [
    'restaurant',
    'shopping_cart',
    'local_cafe',
    'directions_car',
    'shopping_bag',
    'bolt',
    'movie',
    'medical_services',
    'payments',
    'work',
    'home',
    'flight',
    'pets',
    'school',
    'fitness_center',
    'subscriptions',
    'card_giftcard',
    'category',
  ];

  static const List<int> selectableColors = [
    0xFF00796B,
    0xFFE65100,
    0xFF2E7D32,
    0xFF1565C0,
    0xFF8E24AA,
    0xFFC2185B,
    0xFFD32F2F,
    0xFFF9A825,
    0xFF6D4C41,
    0xFF546E7A,
  ];

  static IconData iconForKey(String key) {
    switch (key) {
      case 'restaurant':
        return Icons.restaurant_outlined;
      case 'shopping_cart':
        return Icons.shopping_cart_outlined;
      case 'local_cafe':
        return Icons.local_cafe_outlined;
      case 'directions_car':
        return Icons.directions_car_outlined;
      case 'shopping_bag':
        return Icons.shopping_bag_outlined;
      case 'bolt':
        return Icons.bolt_outlined;
      case 'movie':
        return Icons.movie_outlined;
      case 'medical_services':
        return Icons.medical_services_outlined;
      case 'payments':
        return Icons.payments_outlined;
      case 'work':
        return Icons.work_outline;
      case 'home':
        return Icons.home_outlined;
      case 'flight':
        return Icons.flight_outlined;
      case 'pets':
        return Icons.pets_outlined;
      case 'school':
        return Icons.school_outlined;
      case 'fitness_center':
        return Icons.fitness_center_outlined;
      case 'subscriptions':
        return Icons.subscriptions_outlined;
      case 'card_giftcard':
        return Icons.card_giftcard_outlined;
      default:
        return Icons.category_outlined;
    }
  }
}
