// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:butterfly_core/core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

/// Deep-link actions dispatched by Android / HyperOS Home Screen Widgets.
abstract final class MobileHomeWidgetActions {
  static const String openHome = 'open_home';
  static const String openFinance = 'open_finance';
  static const String openPeople = 'open_people';
  static const String scanReceipt = 'scan_receipt';
  static const String addTransaction = 'add_transaction';
  static const String openNotifications = 'open_notifications';
  static const String openUpdates = 'open_updates';
  static const String openLanSync = 'open_lan_sync';
}

/// Bridges Butterfly's reactive Drift ledger streams to Android's
/// `WidgetDataStore.kt` (Bento Dashboard, Wallets, Daily Spend Mini, Daily Spending).
class MobileHomeWidgetBridge {
  static const MethodChannel _channel = MethodChannel(
    'com.angyorg.butterfly/widgets',
  );

  static void Function(String action)? _onWidgetAction;
  static bool _handlerRegistered = false;

  static String _compactMoney(double amount, String symbol) {
    final abs = amount.abs();
    final sign = amount < 0 ? '-' : '';
    if (abs >= 100000) {
      return '$sign$symbol${(abs / 1000).toStringAsFixed(0)}k';
    }
    if (abs >= 1000) {
      final k = abs / 1000;
      final fixed = k.toStringAsFixed(1);
      final txt =
          fixed.endsWith('.0') ? fixed.substring(0, fixed.length - 2) : fixed;
      return '$sign$symbol${txt}k';
    }
    if (abs == abs.roundToDouble()) {
      return '$sign$symbol${abs.toStringAsFixed(0)}';
    }
    return '$sign$symbol${abs.toStringAsFixed(2)}';
  }

  static int _parseHexColor(String? hex, {int fallback = 0xFF4C9AFF}) {
    if (hex == null || hex.isEmpty) return fallback;
    final clean = hex.replaceFirst('#', '');
    final parsed = int.tryParse(clean, radix: 16);
    if (parsed == null) return fallback;
    return clean.length <= 6 ? (0xFF000000 | parsed) : parsed;
  }

  static String _isoDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Resolves the active cycle's daily limit for Home Screen Widgets &
  /// HyperIsland: prefers the persisted `daily_budget_days` row for
  /// [DailyBudgetDateKey.activeIso] + active display currency, falling back to
  /// `AppPreferences.actualDailyLimitForDate` only when no row exists.
  static int resolveDailySpendLimitMinor({
    DailyBudgetDay? activeCycleBudget,
    int? todayBudgetLimitOverrideMinor,
    required AppPreferences prefs,
    required DateTime now,
  }) {
    if (activeCycleBudget?.budgetMinor != null) {
      return activeCycleBudget!.budgetMinor!;
    }
    if (todayBudgetLimitOverrideMinor != null) {
      return todayBudgetLimitOverrideMinor;
    }
    return prefs.actualDailyLimitForDate(
      now,
      useBudgetCycleOffset: true,
    );
  }

  /// Builds the exact JSON payload expected by `WidgetDataStore.kt` and
  /// `HyperIslandManager.kt`.
  static String buildSnapshotJson({
    required List<AccountBalance> accountBalances,
    List<AccountGroup> accountGroups = const [],
    required DailySpendSummary last7DaysSummary,
    required DailySpendSummary monthSummary,
    required List<PersonBalance> peopleBalances,
    required List<MonthlyDueItem> monthlyDues,
    List<MonthlyDueItem> nextMonthDues = const [],
    required AppPreferences prefs,
    required CurrencySpec currencySpec,
    DailyBudgetDay? activeCycleBudget,
    int? todayBudgetLimitOverrideMinor,
    DateTime? now,
  }) {
    final refNow = now ?? DateTime.now();
    final activeCycleDate = DailyBudgetDateKey.activeDate(
      refNow,
      resetHour: prefs.dailyLimitResetHour,
    );
    final activeCycleIso = DailyBudgetDateKey.calendarIso(activeCycleDate);
    final activeRange = DailyBudgetDateKey.activeSpendRange(
      refNow,
      resetHour: prefs.dailyLimitResetHour,
    );
    final todayDate = DateTime(refNow.year, refNow.month, refNow.day);
    final todayIso = _isoDate(todayDate);
    final dueWindowEndIso = _isoDate(todayDate.add(const Duration(days: 5)));

    // Sum active cycle spend (`[activeCycleIso .. todayIso]`): equals `todayIso`
    // after `resetHour`, and includes both yesterday + 12:00 AM–4:59 AM today
    // before `resetHour` without mutating posted ledger dates.
    var todayMinor = 0;
    for (final entry in last7DaysSummary.byDateMinor.entries) {
      if (entry.key.compareTo(activeRange.startDate) >= 0 &&
          entry.key.compareTo(activeRange.endDate) <= 0) {
        todayMinor += entry.value;
      }
    }
    final todayAmount = todayMinor / currencySpec.minorUnitFactor;
    final actualLimitMinor = resolveDailySpendLimitMinor(
      activeCycleBudget: activeCycleBudget,
      todayBudgetLimitOverrideMinor: todayBudgetLimitOverrideMinor,
      prefs: prefs,
      now: refNow,
    );
    final safeLimitMinor = actualLimitMinor;
    final safeLimit = safeLimitMinor / currencySpec.minorUnitFactor;
    final ratio = todayMinor <= 0
        ? 0.0
        : (safeLimitMinor <= 0 ? 1.0 : todayMinor / safeLimitMinor);
    final dailyPercent = (ratio * 100).round();
    final isOver = todayMinor > safeLimitMinor;
    final delta = (safeLimit - todayAmount).abs();
    final sym = currencySpec.symbol;

    final dailyStatusText = isOver
        ? 'Over ${_compactMoney(delta, sym)}'
        : ratio >= 0.70
            ? '${_compactMoney(delta, sym)} left!'
            : '${_compactMoney(delta, sym)} left';

    final groupById = {for (final g in accountGroups) g.uuid: g};
    final targetCcy = currencySpec.code.toUpperCase();
    var ccOwedMinor = 0;
    var ccLimitMinor = 0;
    var liquidTotalMinor = 0;
    var assetWalletCount = 0;
    var cardCount = 0;
    final walletBalances = <AccountBalance>[];
    for (final ab in accountBalances) {
      if (ab.account.isSystem || ab.account.archived) continue;
      if (ab.account.nature == AccountNature.asset) {
        walletBalances.add(ab);
        assetWalletCount++;
        if (isLiquidMoneyAccount(ab.account, groupById) &&
            ab.account.currencyCode.toUpperCase() == targetCcy) {
          liquidTotalMinor += ab.balanceMinor;
        }
      } else if (ab.account.nature == AccountNature.liability) {
        walletBalances.add(ab);
        cardCount++;
        if (ab.balanceMinor > 0) ccOwedMinor += ab.balanceMinor;
        if ((ab.account.creditLimitMinor ?? 0) > 0) {
          ccLimitMinor += ab.account.creditLimitMinor!;
        }
      }
    }

    var toCollectMinor = 0;
    var youOweMinor = 0;
    var toCollectCount = 0;
    var toRepayCount = 0;
    for (final pb in peopleBalances) {
      if (pb.netMinor > 0) {
        toCollectMinor += pb.netMinor;
        toCollectCount++;
      }
      if (pb.netMinor < 0) {
        youOweMinor += -pb.netMinor;
        toRepayCount++;
      }
    }

    final totalOwedMinor = ccOwedMinor + youOweMinor;
    final monthlyDueMinor = monthlyDues
        .where(
          (item) =>
              !item.isPaid &&
              !item.isSkipped &&
              item.currencyCode.toUpperCase() == targetCcy,
        )
        .fold<int>(
          0,
          (sum, item) => sum + item.amountMinor,
        );

    // Unpaid, unskipped bills overdue this month or due within the next 5 days
    // (matching Finance's upcoming dues summary).
    final thisMonthDueIds = {for (final item in monthlyDues) item.id};
    final seenDueIds = <String>{};
    var dueSoonMinor = 0;
    var dueSoonCount = 0;
    for (final item in [...monthlyDues, ...nextMonthDues]) {
      if (item.isPaid || item.isSkipped) continue;
      if (item.currencyCode.toUpperCase() != targetCcy) continue;
      final isOverdueThisMonth =
          item.dueDate.compareTo(todayIso) < 0 &&
          thisMonthDueIds.contains(item.id);
      final isUpcoming =
          item.dueDate.compareTo(todayIso) >= 0 &&
          item.dueDate.compareTo(dueWindowEndIso) <= 0;
      if (!isOverdueThisMonth && !isUpcoming) continue;
      if (!seenDueIds.add(item.id)) continue;
      dueSoonMinor += item.amountMinor;
      dueSoonCount++;
    }

    final ccUtilPct = ccLimitMinor > 0
        ? ((ccOwedMinor / ccLimitMinor).clamp(0.0, 1.0) * 100).round()
        : 0;

    final pinned = walletBalances.where((b) => b.account.showOnHome).toList();
    final displayWallets = (pinned.isNotEmpty ? pinned : walletBalances)
      ..sort((a, b) => a.account.sortOrder.compareTo(b.account.sortOrder));

    // Build 7-day bar array ending today.
    final last7Points = <Map<String, dynamic>>[];
    var sevenDayTotalMinor = 0;
    for (var offset = 6; offset >= 0; offset--) {
      final d = refNow.subtract(Duration(days: offset));
      final iso = _isoDate(d);
      final dayMinor = last7DaysSummary.byDateMinor[iso] ?? 0;
      sevenDayTotalMinor += dayMinor;
      last7Points.add({
        'label': DateFormat.E().format(d).substring(0, 1),
        'amount': double.parse(
          (dayMinor / currencySpec.minorUnitFactor).toStringAsFixed(2),
        ),
        'isToday': offset == 0,
      });
    }
    final avgMinor = (sevenDayTotalMinor / 7).round();

    final payload = <String, dynamic>{
      'snapshotDate': todayIso,
      'budgetCycleDate': activeCycleIso,
      'snapshotMonth':
          '${refNow.year.toString().padLeft(4, '0')}-${refNow.month.toString().padLeft(2, '0')}',
      'currencySymbol': sym,
      'todayAmount': double.parse(todayAmount.toStringAsFixed(2)),
      'todayFormatted':
          Money(todayMinor, currencySpec.code).format(currencySpec),
      'todayCompact': _compactMoney(todayAmount, sym),
      'dailyLimit': double.parse(safeLimit.toStringAsFixed(2)),
      'dailyLimitFormatted':
          Money(safeLimitMinor, currencySpec.code).format(currencySpec),
      'dailyLimitCompact': _compactMoney(safeLimit, sym),
      'dailyRatio': double.parse(ratio.toStringAsFixed(4)),
      'dailyPercent': dailyPercent,
      'isOverLimit': isOver,
      'dailyStatusText': dailyStatusText,
      'liquidTotal': double.parse(
        (liquidTotalMinor / currencySpec.minorUnitFactor).toStringAsFixed(2),
      ),
      'liquidTotalFormatted':
          Money(liquidTotalMinor, currencySpec.code).format(currencySpec),
      'liquidTotalCompact':
          _compactMoney(liquidTotalMinor / currencySpec.minorUnitFactor, sym),
      'assetWalletCount': assetWalletCount,
      'cardCount': cardCount,
      'totalOwed': double.parse(
        (totalOwedMinor / currencySpec.minorUnitFactor).toStringAsFixed(2),
      ),
      'totalOwedFormatted':
          Money(totalOwedMinor, currencySpec.code).format(currencySpec),
      'totalOwedCompact':
          _compactMoney(totalOwedMinor / currencySpec.minorUnitFactor, sym),
      'monthlyDue': double.parse(
        (monthlyDueMinor / currencySpec.minorUnitFactor).toStringAsFixed(2),
      ),
      'monthlyDueFormatted':
          Money(monthlyDueMinor, currencySpec.code).format(currencySpec),
      'monthlyDueCompact':
          _compactMoney(monthlyDueMinor / currencySpec.minorUnitFactor, sym),
      'dueSoonMinor': dueSoonMinor,
      'dueSoonCount': dueSoonCount,
      'dueSoonFormatted':
          Money(dueSoonMinor, currencySpec.code).format(currencySpec),
      'dueSoonCompact':
          _compactMoney(dueSoonMinor / currencySpec.minorUnitFactor, sym),
      'toCollectMinor': toCollectMinor,
      'toCollectCount': toCollectCount,
      'toCollectFormatted':
          Money(toCollectMinor, currencySpec.code).format(currencySpec),
      'toCollectCompact':
          _compactMoney(toCollectMinor / currencySpec.minorUnitFactor, sym),
      'youOweMinor': youOweMinor,
      'toRepayCount': toRepayCount,
      'youOweFormatted':
          Money(youOweMinor, currencySpec.code).format(currencySpec),
      'youOweCompact':
          _compactMoney(youOweMinor / currencySpec.minorUnitFactor, sym),
      'ccUtilizationPercent': ccUtilPct,
      'monthLabel': DateFormat.MMM().format(refNow),
      'monthFormatted': Money(monthSummary.totalMinor, currencySpec.code)
          .format(currencySpec),
      'monthCompact': _compactMoney(
        monthSummary.totalMinor / currencySpec.minorUnitFactor,
        sym,
      ),
      'avgFormatted': Money(avgMinor, currencySpec.code).format(currencySpec),
      'avgCompact':
          _compactMoney(avgMinor / currencySpec.minorUnitFactor, sym),
      'last7Days': last7Points,
      'accounts': [
        for (final ab in displayWallets.take(4))
          () {
            final isCc = ab.account.nature == AccountNature.liability;
            final limitMinor = ab.account.creditLimitMinor;
            final hasLimit = isCc && limitMinor != null && limitMinor > 0;
            final availMinor = hasLimit
                ? (limitMinor - ab.balanceMinor).clamp(0, limitMinor * 2)
                : null;
            final utilPct = hasLimit
                ? ((ab.balanceMinor / limitMinor).clamp(0.0, 1.0) * 100).round()
                : 0;
            final amtDouble =
                ab.balanceMinor / currencySpec.minorUnitFactor;
            return {
              'name': (ab.account.lastFourDigits ?? '').isNotEmpty
                  ? '${ab.account.name} •${ab.account.lastFourDigits}'
                  : ab.account.name,
              'amountText': availMinor != null
                  ? 'Avail ${_compactMoney(availMinor / currencySpec.minorUnitFactor, sym)}'
                  : _compactMoney(amtDouble, sym),
              'isCreditCard': isCc,
              'hasLimit': hasLimit,
              'utilizationPercent': utilPct,
              'colorValue': _parseHexColor(ab.account.colorHex),
            };
          }(),
      ],
    };

    return jsonEncode(payload);
  }

  static Future<bool> updateWidgetSnapshot(String json) async {
    if (!Platform.isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>(
            'updateWidgetSnapshot',
            {'json': json},
          ) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static void setOnWidgetAction(void Function(String action) callback) {
    _onWidgetAction = callback;
    if (!_handlerRegistered) {
      _handlerRegistered = true;
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'onWidgetAction') {
          final action = call.arguments as String?;
          if (action != null && action.isNotEmpty) {
            _onWidgetAction?.call(action);
          }
        }
      });
    }
  }

  static void clearOnWidgetAction() {
    _onWidgetAction = null;
  }

  static Future<String?> consumePendingWidgetAction() async {
    if (!Platform.isAndroid) return null;
    try {
      final action = await _channel.invokeMethod<String>(
        'consumePendingWidgetAction',
      );
      return (action != null && action.isNotEmpty) ? action : null;
    } catch (_) {
      return null;
    }
  }
}

/// Reactive provider watched in `ButterflyMobileApp` to push live Drift totals
/// to Android Home Screen Widgets and HyperIsland whenever balances, spend,
/// budgets, or dues change.
final mobileHomeWidgetSyncProvider = Provider<void>((ref) {
  final caps = ref.watch(platformCapabilitiesProvider);
  final hyperIslandSupported =
      ref.watch(hyperIslandBridgeProvider).isSupported;
  if (!caps.supportsHomeWidgets && !hyperIslandSupported) return;

  // Watch the local calendar & budget-cycle dates so midnight / 5:00 AM
  // rollover immediately recomputes DateRanges and pushes a fresh snapshot.
  ref.watch(currentLocalDateProvider);
  ref.watch(currentBudgetCycleDateProvider);

  final now = DateTime.now();
  String fmt(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  final last7Range = DateRange(
    startDate: fmt(now.subtract(const Duration(days: 6))),
    endDate: fmt(now),
  );
  final monthRange = DateRange(
    startDate: fmt(DateTime(now.year, now.month, 1)),
    endDate: fmt(DateTime(now.year, now.month + 1, 0)),
  );
  final fiveDaysAhead = now.add(const Duration(days: 5));
  final crossesMonth = fiveDaysAhead.month != now.month;

  final balances = ref.watch(accountBalancesProvider).asData?.value;
  final accountGroups =
      ref.watch(accountGroupsProvider).asData?.value ?? const [];
  final last7 = ref.watch(dailySpendProvider(last7Range)).asData?.value;
  final monthSpend = ref.watch(dailySpendProvider(monthRange)).asData?.value;
  final people = ref.watch(peopleBalancesProvider).asData?.value ?? const [];
  final dues = ref
          .watch(monthlyDuesProvider((year: now.year, month: now.month)))
          .asData
          ?.value ??
      const [];
  final nextDues = crossesMonth
      ? (ref
              .watch(
                monthlyDuesProvider(
                  (year: fiveDaysAhead.year, month: fiveDaysAhead.month),
                ),
              )
              .asData
              ?.value ??
          const <MonthlyDueItem>[])
      : const <MonthlyDueItem>[];
  final prefs =
      ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();
  final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
  final activeCycleIso = DailyBudgetDateKey.activeIso(
    now,
    resetHour: prefs.dailyLimitResetHour,
  );
  final todayBudgetAsync = ref.watch(
    dailyBudgetMapProvider(
      DateRange(startDate: activeCycleIso, endDate: activeCycleIso),
    ),
  );
  // Wait for `daily_budget_days` to finish initial load so HyperIsland and
  // widgets never flash a stale legacy SharedPreferences limit on cold start.
  if (todayBudgetAsync.isLoading && !todayBudgetAsync.hasValue) return;
  final todayBudgetDay = todayBudgetAsync.asData?.value[activeCycleIso];

  if (balances == null || last7 == null || monthSpend == null) return;

  final spec = currencies
          .where((c) => c.code == prefs.activeCurrencyCode)
          .firstOrNull
          ?.toSpec() ??
      CurrencySpec.php;

  final json = MobileHomeWidgetBridge.buildSnapshotJson(
    accountBalances: balances,
    accountGroups: accountGroups,
    last7DaysSummary: last7,
    monthSummary: monthSpend,
    peopleBalances: people,
    monthlyDues: dues,
    nextMonthDues: nextDues,
    prefs: prefs,
    currencySpec: spec,
    activeCycleBudget: todayBudgetDay,
    now: now,
  );
  MobileHomeWidgetBridge.updateWidgetSnapshot(json);
});
