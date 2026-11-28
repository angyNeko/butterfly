import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/database_provider.dart';
import '../models/category_model.dart';

class CategoriesController extends AsyncNotifier<List<FinanceCategory>> {
  @override
  Future<List<FinanceCategory>> build() async {
    ref.watch(dataRevisionProvider);
    return ref.watch(dbProvider).getActiveCategories();
  }

  Future<FinanceCategory> addCategory({
    required String name,
    required String iconKey,
    required int colorValue,
    CategoryType type = CategoryType.expense,
  }) async {
    final clean = name.trim();
    final category = FinanceCategory(
      categoryId: const Uuid().v4(),
      name: clean,
      iconKey: iconKey,
      colorValue: colorValue,
      type: type,
    );
    await ref.read(dbProvider).saveCategory(category);
    ref.read(dataRevisionProvider.notifier).bump();
    return category;
  }

  Future<void> updateCategory(FinanceCategory category) async {
    await ref.read(dbProvider).saveCategory(category);
    ref.read(dataRevisionProvider.notifier).bump();
  }

  Future<void> archiveCategory(FinanceCategory category) async {
    await ref.read(dbProvider).archiveCategory(category);
    ref.read(dataRevisionProvider.notifier).bump();
  }
}

final categoriesControllerProvider =
    AsyncNotifierProvider<CategoriesController, List<FinanceCategory>>(
      CategoriesController.new,
    );

/// Map of all categories (including archived) by `categoryId` for fast lookup.
final categoriesMapProvider = FutureProvider<Map<String, FinanceCategory>>((
  ref,
) async {
  ref.watch(dataRevisionProvider);
  final all = await ref.watch(dbProvider).getAllCategories();
  return {for (final c in all) c.categoryId: c};
});
