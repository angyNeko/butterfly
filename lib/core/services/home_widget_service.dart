// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../features/accounts/controllers/accounts_controller.dart';
import '../../features/accounts/models/account_model.dart';
import '../../features/dashboard/controllers/dashboard_controller.dart';
import '../../features/dashboard/models/dashboard_summary.dart';
import '../../features/installments/controllers/installments_controller.dart';
import '../../features/installments/models/installment_plan_model.dart';
import '../../features/recurring/controllers/recurring_controller.dart';
import '../../features/recurring/models/recurring_rule_model.dart';
import '../../features/settings/controllers/settings_controller.dart';
import '../../features/settings/models/settings_state.dart';
import '../utils/money_format.dart';

/// Deep-link actions dispatched by Android / HyperOS home screen widgets.
abstract final class HomeWidgetActions {
  static const String openHome = 'open_home';
  static const String openFinance = 'open_finance';
  static const String scanReceipt = 'scan_receipt';
  static const String addTransaction = 'add_transaction';
}

/// Bridges Flutter state to Android / HyperOS compact stackable Home Screen
/// Widgets (`2x2` Daily Spend Gauge, `2x2` Owed & Wallets, `2x1`/`1x2` Mini)
/// via `com.angyorg.butterfly/widgets`.
class HomeWidgetService {
  static const MethodChannel channel = MethodChannel(
    'com.angyorg.butterfly/widgets',
  );

  static void Function(String action)? _onWidgetAction;
  static bool _handlerRegistered = false;

  static String _compactMoney(double amount, String currency) {
    final abs = amount.abs();
    final sign = amount < 0 ? '-' : '';
    if (abs >= 100000) {
      return '$sign$currency${(abs / 1000).toStringAsFixed(0)}k';
    }
    if (abs >= 1000) {
      final k = abs / 1000;
      final txt = k == k.roundToDouble()
          ? k.toStringAsFixed(0)
          : k.toStringAsFixed(1);
      return '$sign$currency${txt}k';
    }
    if (abs == abs.roundToDouble()) {
      return '$sign$currency${abs.toStringAsFixed(0)}';
    }
    return '$sign$currency${abs.toStringAsFixed(2)}';
  }

  /// Builds the compact JSON payload consumed by `DailySpendingWidgetProvider`
  /// (`2x2`), `WalletsWidgetProvider` (`2x2`), and `DailySpendMiniWidgetProvider`
  /// (`2x1` / `1x2`).
  static String buildSnapshotJson({
    required DashboardSummary dashboard,
    required List<AccountBalance> accounts,
    required String defaultCurrency,
    double dailyLimit = SettingsState.defaultDailySpendLimit,
    List<InstallmentPlan> installments = const [],
    List<RecurringRule> recurringRules = const [],
    DateTime? now,
  }) {
    final refNow = now ?? DateTime.now();
    final cur = dashboard.primaryCurrency.isNotEmpty
        ? dashboard.primaryCurrency
        : defaultCurrency;
    final safeLimit = dailyLimit > 0
        ? dailyLimit
        : SettingsState.defaultDailySpendLimit;
    final todayAmount = dashboard.todaySpending.amountFor(cur);
    final ratio = (todayAmount / safeLimit).clamp(0.0, 2.0);
    final dailyPercent = (ratio * 100).round();
    final isOver = todayAmount > safeLimit + 0.005;
    final delta = (safeLimit - todayAmount).abs();

    final dailyStatusText = isOver
        ? 'Over ${_compactMoney(delta, cur)}'
        : ratio >= 0.70
        ? '${_compactMoney(delta, cur)} left!'
        : '${_compactMoney(delta, cur)} left';

    var ccOwed = 0.0;
    var ccUsed = 0.0;
    var ccLimit = 0.0;
    for (final bal in accounts) {
      if (!bal.isCreditCard) continue;
      ccOwed += bal.amountOwed;
      ccUsed += bal.creditUsed;
      if (bal.creditLimit != null && bal.creditLimit! > 0) {
        ccLimit += bal.creditLimit!;
      }
    }
    final splitsYouOwe = dashboard.youOweTotal.amountFor(defaultCurrency);
    final totalOwed = ccOwed + splitsYouOwe;
    final toCollect = dashboard.grandTotal.amountFor(defaultCurrency);
    final ccUtilPct = ccLimit > 0
        ? ((ccUsed / ccLimit).clamp(0.0, 1.0) * 100).round()
        : 0;

    final monthlyDueSummary = MonthlyDueSummary.compute(
      installmentPlans: installments,
      recurringRules: recurringRules,
      splitsYouOwe: splitsYouOwe,
      currency: defaultCurrency,
      now: refNow,
    );
    final monthlyDue = monthlyDueSummary.remainingDue;

    // Respect user's Home visibility & custom drag-reorder when configured.
    final pinned = accounts.where((b) => b.account.showOnHome).toList();
    final sourceList = pinned.isNotEmpty ? pinned : accounts;
    final hasCustomOrder = sourceList.any((b) => b.account.sortOrder != null);
    final orderedAccounts = List<AccountBalance>.from(sourceList);
    if (!hasCustomOrder) {
      orderedAccounts.sort((a, b) {
        if (a.account.isDefault != b.account.isDefault) {
          return a.account.isDefault ? 1 : -1;
        }
        if (a.isCreditCard != b.isCreditCard) {
          return a.isCreditCard ? -1 : 1;
        }
        return a.account.name.toLowerCase().compareTo(
          b.account.name.toLowerCase(),
        );
      });
    }

    final payload = <String, dynamic>{
      'todayAmount': double.parse(todayAmount.toStringAsFixed(2)),
      'todayFormatted': dashboard.todaySpending.format(defaultCurrency),
      'todayCompact': _compactMoney(todayAmount, cur),
      'dailyLimit': double.parse(safeLimit.toStringAsFixed(2)),
      'dailyLimitFormatted': formatMoney(safeLimit, cur),
      'dailyLimitCompact': _compactMoney(safeLimit, cur),
      'dailyRatio': double.parse(ratio.toStringAsFixed(4)),
      'dailyPercent': dailyPercent,
      'isOverLimit': isOver,
      'dailyStatusText': dailyStatusText,
      'totalOwed': double.parse(totalOwed.toStringAsFixed(2)),
      'totalOwedFormatted': formatMoney(totalOwed, defaultCurrency),
      'totalOwedCompact': _compactMoney(totalOwed, defaultCurrency),
      'monthlyDue': double.parse(monthlyDue.toStringAsFixed(2)),
      'monthlyDueFormatted': formatMoney(monthlyDue, defaultCurrency),
      'monthlyDueCompact': _compactMoney(monthlyDue, defaultCurrency),
      'toCollectFormatted': dashboard.grandTotal.format(defaultCurrency),
      'toCollectCompact': _compactMoney(toCollect, defaultCurrency),
      'ccUtilizationPercent': ccUtilPct,
      'monthLabel': DateFormat.MMM().format(refNow),
      'monthFormatted': dashboard.thisMonthSpending.format(defaultCurrency),
      'avgFormatted': formatMoney(
        dashboard.sevenDayAverage,
        dashboard.primaryCurrency,
      ),
      'last7Days': [
        for (final pt in dashboard.last7Days)
          {
            'label': DateFormat.E().format(pt.date).substring(0, 1),
            'amount': double.parse(pt.amount.toStringAsFixed(2)),
            'isToday': pt.isToday,
          },
      ],
      'accounts': [
        for (final bal in orderedAccounts.take(4))
          {
            'name':
                bal.account.lastFourDigits != null &&
                    bal.account.lastFourDigits!.isNotEmpty
                ? '${bal.account.name} •${bal.account.lastFourDigits}'
                : bal.account.name,
            'amountText': bal.availableCredit != null
                ? 'Avail ${_compactMoney(bal.availableCredit!, bal.account.currency)}'
                : _compactMoney(
                    bal.isCreditCard ? bal.amountOwed : bal.currentBalance,
                    bal.account.currency,
                  ),
            'isCreditCard': bal.isCreditCard,
            'hasLimit': bal.availableCredit != null,
            'utilizationPercent': (bal.utilizationFraction * 100).round(),
            'colorValue': bal.account.colorValue,
          },
      ],
    };
    return jsonEncode(payload);
  }

  /// Pushes the latest snapshot JSON to Android SharedPreferences and triggers
  /// an immediate refresh of all placed home screen widgets.
  static Future<bool> updateWidgetSnapshot(String json) async {
    if (!Platform.isAndroid) return false;
    try {
      final result = await channel.invokeMethod<bool>('updateWidgetSnapshot', {
        'json': json,
      });
      return result ?? false;
    } catch (_) {
      return false;
    }
  }

  static void setOnWidgetAction(void Function(String action) callback) {
    _onWidgetAction = callback;
    if (!_handlerRegistered) {
      _handlerRegistered = true;
      channel.setMethodCallHandler((call) async {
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
      final action = await channel.invokeMethod<String>(
        'consumePendingWidgetAction',
      );
      return (action != null && action.isNotEmpty) ? action : null;
    } catch (_) {
      return null;
    }
  }
}

/// Watches dashboard spending, daily limit, monthly bills, & live account
/// balances and automatically pushes fresh snapshots to Android / HyperOS widgets.
final homeWidgetSyncProvider = Provider<void>((ref) {
  final dashAsync = ref.watch(dashboardControllerProvider);
  final accountsAsync = ref.watch(accountsControllerProvider);
  final installmentsAsync = ref.watch(installmentsControllerProvider);
  final recurringAsync = ref.watch(recurringControllerProvider);
  final defaultCurrency = ref.watch(currencyProvider);
  final dailyLimit = ref.watch(dailySpendLimitProvider);

  final dash = dashAsync.asData?.value;
  final accounts = accountsAsync.asData?.value;
  if (dash == null || accounts == null) return;

  final json = HomeWidgetService.buildSnapshotJson(
    dashboard: dash,
    accounts: accounts,
    defaultCurrency: defaultCurrency,
    dailyLimit: dailyLimit,
    installments: installmentsAsync.asData?.value ?? const [],
    recurringRules: recurringAsync.asData?.value ?? const [],
  );
  HomeWidgetService.updateWidgetSnapshot(json);
});
