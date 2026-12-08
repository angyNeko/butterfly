# Butterfly Feature Templates (Model, Controller & Views)

Copy-paste starter templates matching Butterfly's v2 monorepo conventions:
- **Models & Contracts**: `packages/core/lib/` (pure Dart, zero Flutter/Drift imports)
- **Compact Views (<840dp)**: `packages/ui/compact/lib/`
- **Wide Views (>=840dp)**: `packages/ui/wide/lib/`

---

## 1. Model Template (`packages/core/lib/models/<feature>_models.dart`)

```dart
// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'sync_meta.dart';

/// Immutable domain model for <Feature>.
/// Always store money in integer minor units (e.g. centavos: ₱100.00 = 10000).
class ExampleRecord {
  final String uuid;
  final String name;
  final int amountMinor;
  final String currencyCode;
  final String? notes;
  final bool active;
  final SyncMeta sync;

  const ExampleRecord({
    required this.uuid,
    required this.name,
    required this.amountMinor,
    this.currencyCode = 'PHP',
    this.notes,
    this.active = true,
    this.sync = const SyncMeta(),
  });

  ExampleRecord copyWith({
    String? uuid,
    String? name,
    int? amountMinor,
    String? currencyCode,
    String? notes,
    bool clearNotes = false,
    bool? active,
    SyncMeta? sync,
  }) {
    return ExampleRecord(
      uuid: uuid ?? this.uuid,
      name: name ?? this.name,
      amountMinor: amountMinor ?? this.amountMinor,
      currencyCode: currencyCode ?? this.currencyCode,
      notes: clearNotes ? null : (notes ?? this.notes),
      active: active ?? this.active,
      sync: sync ?? this.sync,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ExampleRecord &&
          uuid == other.uuid &&
          name == other.name &&
          amountMinor == other.amountMinor &&
          currencyCode == other.currencyCode &&
          notes == other.notes &&
          active == other.active &&
          sync == other.sync;

  @override
  int get hashCode => Object.hash(
        uuid,
        name,
        amountMinor,
        currencyCode,
        notes,
        active,
        sync,
      );
}
```

---

## 2. Controller & Repository Template (`packages/core/lib/repos/`)

### Repository Contract (`repositories.dart`)

```dart
abstract class ExampleRepository {
  Stream<List<ExampleRecord>> watchAll({bool includeInactive = false});
  Future<ExampleRecord?> getByUuid(String uuid);
  Future<void> upsert(ExampleRecord record);
  Future<void> softDelete(String uuid);
}
```

### Riverpod Providers & Controller (`providers.dart` or `<feature>_controller.dart`)

```dart
// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:riverpod/riverpod.dart';

import '../models/example_models.dart';
import '../utils/uuid_v7.dart';
import 'repositories.dart';

/// Overridden in ProviderScope by apps/mobile (Drift) and apps/web (Mock).
final exampleRepositoryProvider = Provider<ExampleRepository>(
  (ref) => throw UnimplementedError(
    'exampleRepositoryProvider must be overridden in ProviderScope.',
  ),
);

/// Reactive stream of all active records.
final examplesProvider = StreamProvider<List<ExampleRecord>>(
  (ref) => ref.watch(exampleRepositoryProvider).watchAll(),
);

/// UI filter/action state managed by a Riverpod Notifier controller.
class ExampleViewState {
  final String searchQuery;
  final bool showInactive;
  final bool isSaving;
  final String? errorMessage;

  const ExampleViewState({
    this.searchQuery = '',
    this.showInactive = false,
    this.isSaving = false,
    this.errorMessage,
  });

  ExampleViewState copyWith({
    String? searchQuery,
    bool? showInactive,
    bool? isSaving,
    String? errorMessage,
    bool clearError = false,
  }) {
    return ExampleViewState(
      searchQuery: searchQuery ?? this.searchQuery,
      showInactive: showInactive ?? this.showInactive,
      isSaving: isSaving ?? this.isSaving,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class ExampleController extends Notifier<ExampleViewState> {
  @override
  ExampleViewState build() => const ExampleViewState();

  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query, clearError: true);
  }

  void toggleShowInactive(bool value) {
    state = state.copyWith(showInactive: value);
  }

  Future<bool> saveRecord({
    String? existingUuid,
    required String name,
    required int amountMinor,
    required String currencyCode,
    String? notes,
  }) async {
    if (state.isSaving) return false;
    state = state.copyWith(isSaving: true, clearError: true);
    try {
      final record = ExampleRecord(
        uuid: existingUuid ?? newUuidV7(),
        name: name.trim(),
        amountMinor: amountMinor,
        currencyCode: currencyCode.toUpperCase(),
        notes: notes?.trim().isEmpty == true ? null : notes?.trim(),
      );
      await ref.read(exampleRepositoryProvider).upsert(record);
      state = state.copyWith(isSaving: false);
      return true;
    } catch (e) {
      state = state.copyWith(isSaving: false, errorMessage: e.toString());
      return false;
    }
  }

  Future<void> deleteRecord(String uuid) async {
    await ref.read(exampleRepositoryProvider).softDelete(uuid);
  }
}

final exampleControllerProvider =
    NotifierProvider<ExampleController, ExampleViewState>(
  ExampleController.new,
);
```

---

## 3. Compact View Template (`packages/ui/compact/lib/<feature>/compact_<feature>_view.dart`)

```dart
// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../shared/ui_helpers.dart';

class CompactExampleView extends ConsumerStatefulWidget {
  const CompactExampleView({super.key});

  @override
  ConsumerState<CompactExampleView> createState() => _CompactExampleViewState();
}

class _CompactExampleViewState extends ConsumerState<CompactExampleView> {
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final viewState = ref.watch(exampleControllerProvider);
    final controller = ref.read(exampleControllerProvider.notifier);
    final itemsAsync = ref.watch(examplesProvider);
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];

    final query = viewState.searchQuery.trim().toLowerCase();
    final items = (itemsAsync.asData?.value ?? const <ExampleRecord>[])
        .where((item) =>
            query.isEmpty || item.name.toLowerCase().contains(query))
        .toList(growable: false);

    return Scaffold(
      body: HyperAmbientCanvas(
        child: CustomScrollView(
          slivers: [
            HyperSliverAppBar(
              title: 'Examples',
              actions: [
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: HyperGlassIconButton(
                    icon: const Icon(Icons.add_rounded, size: 22),
                    tooltip: 'Add Example',
                    onPressed: () {
                      // Open editor bottom sheet
                    },
                  ),
                ),
              ],
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                16,
                8,
                16,
                HyperTokens.floatingNavClearance,
              ),
              sliver: SliverList.list(
                children: [
                  TextField(
                    controller: _searchCtrl,
                    onChanged: controller.setSearchQuery,
                    decoration: const InputDecoration(
                      hintText: 'Search...',
                      prefixIcon: Icon(Icons.search_rounded),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const HyperSectionLabel('ITEMS'),
                  if (itemsAsync.isLoading)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: CircularProgressIndicator(),
                      ),
                    )
                  else if (items.isEmpty)
                    HyperGlassCard(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        'No items yet.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  else
                    HyperGlassCard(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Column(
                        children: [
                          for (var i = 0; i < items.length; i++) ...[
                            if (i > 0) const Divider(height: 1),
                            ListTile(
                              title: Text(
                                items[i].name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: items[i].notes == null
                                  ? null
                                  : Text(items[i].notes!),
                              trailing: Text(
                                formatMinor(
                                  items[i].amountMinor,
                                  resolveCurrencySpec(
                                    currencies,
                                    items[i].currencyCode,
                                  ),
                                ),
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                              onTap: () {
                                // Open detail or editor sheet
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
```

---

## 4. Wide View Template (`packages/ui/wide/lib/<feature>/wide_<feature>_view.dart`)

```dart
// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../shared/wide_helpers.dart';

class WideExampleView extends ConsumerWidget {
  const WideExampleView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final items = ref.watch(examplesProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Examples',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                  ),
                ),
              ),
              FilledButton.icon(
                onPressed: () {
                  // Open wide dialog
                },
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('New Example'),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Expanded(
            child: HyperGlassCard(
              padding: const EdgeInsets.all(16),
              child: items.isEmpty
                  ? Center(
                      child: Text(
                        'No items yet.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  : ListView.separated(
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final item = items[index];
                        final spec = wideResolveCurrency(
                          currencies,
                          item.currencyCode,
                        );
                        return ListTile(
                          title: Text(
                            item.name,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: item.notes == null ? null : Text(item.notes!),
                          trailing: Text(
                            wideFormatMinor(item.amountMinor, spec),
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
```
