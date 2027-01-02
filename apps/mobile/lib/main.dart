// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:butterfly_ui_compact/compact_ui.dart';
import 'package:butterfly_ui_wide/wide_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:shared_preferences/shared_preferences.dart';

import 'db/app_db.dart';
import 'db/seeder.dart';
import 'native/fx/fx_rate_service.dart';
import 'native/hyper_island/hyper_island_service.dart';
import 'native/media_share_service.dart';
import 'native/notifications/notification_capture_service.dart';
import 'native/ocr/gemini_ocr_service.dart';
import 'native/ota/ota_update_bridge_impl.dart';
import 'native/saf_backup_service.dart';
import 'native/widgets/home_widget_bridge.dart';
import 'repos/ai_config_repo.dart';
import 'repos/credit_v16_repos.dart';
import 'repos/daily_budget_repo.dart';
import 'repos/entity_repos.dart';
import 'repos/forecast_repo.dart';
import 'repos/ledger_repo.dart';
import 'repos/payslip_repo.dart';
import 'sync/mobile_lan_sync_service.dart';

const MethodChannel _configChannel = MethodChannel(
  'com.angyorg.butterfly/config',
);

/// Queries Android `BuildConfig.SUPPORTS_NOTIFICATION_CAPTURE` so the `auto`
/// flavor activates notification capture while `standard` keeps it completely
/// disabled.
Future<PlatformCapabilities> resolveRuntimeCapabilities() async {
  if (!Platform.isAndroid) return PlatformCapabilities.mobileStandard;
  try {
    final cfg = await _configChannel.invokeMapMethod<String, dynamic>(
      'getFlavorConfig',
    );
    final supportsNotif = cfg?['supportsNotificationCapture'] == true;
    return supportsNotif
        ? PlatformCapabilities.mobileAuto
        : PlatformCapabilities.mobileStandard;
  } catch (_) {
    return PlatformCapabilities.mobileStandard;
  }
}

/// Builds all Drift + SharedPreferences + Native Android Riverpod overrides.
List<Override> buildMobileRepositoryOverrides({
  required AppDatabase db,
  required SharedPreferences prefs,
  AppPreferencesRepository? preferencesRepo,
  PlatformCapabilities capabilities = PlatformCapabilities.mobileStandard,
  MobileNotificationCaptureService? notificationService,
  MobileLanSyncService? lanSyncService,
  HyperIslandBridgeContract? hyperIslandService,
}) {
  final prefsRepo =
      preferencesRepo ?? SharedPrefsAppPreferencesRepository(prefs);
  final ledgerRepo = DriftLedgerRepository(
    db,
    readBudgetResetHour: prefsRepo is SharedPrefsAppPreferencesRepository
        ? () => prefsRepo.currentDailyLimitResetHour
        : null,
    readDailySpendScope: prefsRepo is SharedPrefsAppPreferencesRepository
        ? () => prefsRepo.currentDailySpendScope
        : null,
  );
  final dailyBudgetRepo = DriftDailyBudgetRepository(db);
  final providerRepo = DriftProviderRepository(db);
  final merchantRepo = DriftMerchantRepository(db);
  final stagedRepo = DriftStagedEventRepository(db);
  final aiConfigRepo = DriftAiConfigRepository(db);
  final islandBridge = hyperIslandService ?? const MobileHyperIslandService();

  final notifBridge = notificationService ??
      MobileNotificationCaptureService(
        db: db,
        ledgerRepo: ledgerRepo,
        providerRepo: providerRepo,
        merchantRepo: merchantRepo,
        stagedEventRepo: stagedRepo,
        preferencesRepo: prefsRepo,
        hyperIslandBridge: islandBridge,
      );

  final backupService = SafBackupService(
    db: db,
    preferencesRepo: prefsRepo,
    prefs: prefs,
    onDatabaseRestored: capabilities.supportsNotificationCapture
        ? notifBridge.syncMonitoredPackagesFromDb
        : null,
  );

  return [
    platformCapabilitiesProvider.overrideWithValue(capabilities),
    currencyRepositoryProvider.overrideWithValue(DriftCurrencyRepository(db)),
    accountGroupRepositoryProvider.overrideWithValue(
      DriftAccountGroupRepository(db),
    ),
    accountRepositoryProvider.overrideWithValue(DriftAccountRepository(db)),
    creditProfileRepositoryProvider.overrideWithValue(
      DriftCreditProfileRepository(db),
    ),
    occurrenceAllocationRepositoryProvider.overrideWithValue(
      DriftOccurrenceAllocationRepository(db),
    ),
    creditLimitHistoryRepositoryProvider.overrideWithValue(
      DriftCreditLimitHistoryRepository(db),
    ),
    ledgerTagRepositoryProvider.overrideWithValue(DriftLedgerTagRepository(db)),
    scheduleCadenceRepositoryProvider.overrideWithValue(
      DriftScheduleCadenceRepository(db),
    ),
    personRepositoryProvider.overrideWithValue(DriftPersonRepository(db)),
    providerRepositoryProvider.overrideWithValue(providerRepo),
    merchantRepositoryProvider.overrideWithValue(merchantRepo),
    scheduleRepositoryProvider.overrideWithValue(DriftScheduleRepository(db)),
    stagedEventRepositoryProvider.overrideWithValue(stagedRepo),
    attachmentRepositoryProvider.overrideWithValue(
      DriftAttachmentRepository(db),
    ),
    appPreferencesRepositoryProvider.overrideWithValue(prefsRepo),
    ledgerRepositoryProvider.overrideWithValue(ledgerRepo),
    payslipRepositoryProvider.overrideWithValue(
      DriftPayslipRepository(
        db: db,
        ledgerRepo: ledgerRepo,
        stagedEventRepo: stagedRepo,
      ),
    ),
    aiConfigRepositoryProvider.overrideWithValue(aiConfigRepo),
    forecastRepositoryProvider.overrideWithValue(DriftForecastRepository(db)),
    dailyBudgetRepositoryProvider.overrideWithValue(dailyBudgetRepo),
    backupBridgeProvider.overrideWithValue(backupService),
    hyperIslandBridgeProvider.overrideWithValue(islandBridge),
    ocrBridgeProvider.overrideWithValue(
      MobileGeminiOcrService(
        aiConfigRepo: aiConfigRepo,
        hyperIslandBridge: islandBridge,
      ),
    ),
    notificationCaptureBridgeProvider.overrideWithValue(
      capabilities.supportsNotificationCapture
          ? notifBridge
          : const UnsupportedNotificationCaptureBridge(),
    ),
    otaUpdateBridgeProvider.overrideWithValue(
      MobileOtaUpdateService(
        preferAutoFlavor: capabilities.supportsNotificationCapture,
        backupBridge: backupService,
        hyperIslandBridge: islandBridge,
      ),
    ),
    fxRateBridgeProvider.overrideWithValue(
      MobileFxRateService(preferencesRepo: prefsRepo),
    ),
    mediaShareBridgeProvider.overrideWithValue(
      MobileMediaShareService(),
    ),
    if (lanSyncService != null) ...[
      syncDriverProvider.overrideWithValue(lanSyncService),
      lanSyncBridgeProvider.overrideWithValue(lanSyncService),
    ],
  ];
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final db = AppDatabase();
  final prefs = await SharedPreferences.getInstance();
  final capabilities = await resolveRuntimeCapabilities();

  final prefsRepo = SharedPrefsAppPreferencesRepository(prefs);
  final ledgerRepo = DriftLedgerRepository(
    db,
    readBudgetResetHour: () => prefsRepo.currentDailyLimitResetHour,
    readDailySpendScope: () => prefsRepo.currentDailySpendScope,
  );
  final dailyBudgetRepo = DriftDailyBudgetRepository(db);
  final providerRepo = DriftProviderRepository(db);
  final merchantRepo = DriftMerchantRepository(db);
  final stagedRepo = DriftStagedEventRepository(db);
  const hyperIslandService = MobileHyperIslandService();

  // Ensure default currencies (e.g. PHP) remain active on startup even on
  // standard builds without notification capture.
  try {
    await repairDefaultCurrencies(db);
  } catch (e, st) {
    debugPrint('repairDefaultCurrencies failed: $e\n$st');
  }
  try {
    await repairCardAndLoanPayments(db);
  } catch (e, st) {
    debugPrint('repairCardAndLoanPayments failed: $e\n$st');
  }

  // Existing installs upgrading to v1.2+ already have entries or accounts;
  // auto-mark onboarding complete so they never see First-Time Setup.
  try {
    final currentPrefs = await prefsRepo.load();
    if (!currentPrefs.hasCompletedOnboarding && await hasExistingUserData(db)) {
      await prefsRepo.update((p) => p.copyWith(hasCompletedOnboarding: true));
    }
    // Idempotent backfill of legacy daily limits & past ledger days into
    // `daily_budget_days` + `daily_projection_snapshots`.
    await dailyBudgetRepo.ensureMigratedFromPreferences(currentPrefs);
  } catch (e, st) {
    debugPrint('startup preferences/daily-budget migration failed: $e\n$st');
  }

  MobileNotificationCaptureService? notifService;
  if (capabilities.supportsNotificationCapture) {
    notifService = MobileNotificationCaptureService(
      db: db,
      ledgerRepo: ledgerRepo,
      providerRepo: providerRepo,
      merchantRepo: merchantRepo,
      stagedEventRepo: stagedRepo,
      preferencesRepo: prefsRepo,
      hyperIslandBridge: hyperIslandService,
    );
    unawaited(notifService.initializeLiveCapture());
  }

  final lanSyncService = MobileLanSyncService(
    db: db,
    preferencesRepo: prefsRepo,
    onRemotePackagesUpdated: notifService?.syncMonitoredPackagesFromDb,
    hyperIslandBridge: hyperIslandService,
  );

  runApp(
    ProviderScope(
      overrides: buildMobileRepositoryOverrides(
        db: db,
        prefs: prefs,
        preferencesRepo: prefsRepo,
        capabilities: capabilities,
        notificationService: notifService,
        lanSyncService: lanSyncService,
        hyperIslandService: hyperIslandService,
      ),
      child: const ButterflyMobileApp(),
    ),
  );
}

class ButterflyMobileApp extends ConsumerStatefulWidget {
  const ButterflyMobileApp({super.key});

  @override
  ConsumerState<ButterflyMobileApp> createState() => _ButterflyMobileAppState();
}

class _ButterflyMobileAppState extends ConsumerState<ButterflyMobileApp>
    with WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _navKey = GlobalKey<NavigatorState>();
  Timer? _midnightTimer;
  Timer? _budgetResetTimer;
  DateTime? _lastResumeNotificationScanAt;
  bool _hasCapturedInitialProjectionSnapshot = false;
  ProviderSubscription<AsyncValue<GranularForecastResult>>?
      _initialSnapshotSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    MobileShareIntentBridge.setOnSharedImage(_handleSharedReceiptImage);
    MobileHomeWidgetBridge.setOnWidgetAction(_handleWidgetAction);
    _scheduleMidnightRollover();
    _scheduleBudgetResetRollover();
    _initialSnapshotSub = ref.listenManual<AsyncValue<GranularForecastResult>>(
      granularCashForecastProvider,
      (_, next) {
        if (!_hasCapturedInitialProjectionSnapshot && next.hasValue) {
          _hasCapturedInitialProjectionSnapshot = true;
          _initialSnapshotSub?.close();
          _initialSnapshotSub = null;
          unawaited(
            ref
                .read(forecastActionsProvider)
                .snapshotCurrentProjection()
                .catchError((_) {}),
          );
        }
      },
      fireImmediately: true,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_drainColdStartIntents());
    });
  }

  @override
  void dispose() {
    _initialSnapshotSub?.close();
    _midnightTimer?.cancel();
    _budgetResetTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    MobileShareIntentBridge.clearOnSharedImage();
    MobileHomeWidgetBridge.clearOnWidgetAction();
    super.dispose();
  }

  Future<void> _onBudgetCycleRolledOver() async {
    try {
      final prefs = await ref.read(appPreferencesRepositoryProvider).load();
      await ref
          .read(dailyBudgetRepositoryProvider)
          .ensureMigratedFromPreferences(prefs);
      await ref.read(forecastActionsProvider).snapshotCurrentProjection();
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(currentLocalDateProvider.notifier).refreshIfChanged();
      final cycleChanged =
          ref.read(currentBudgetCycleDateProvider.notifier).refreshIfChanged();
      if (cycleChanged) {
        unawaited(_onBudgetCycleRolledOver());
      }
      _scheduleMidnightRollover();
      _scheduleBudgetResetRollover();
      _catchUpNotificationsOnResume();
    }
  }

  void _catchUpNotificationsOnResume() {
    if (!ref.read(platformCapabilitiesProvider).supportsNotificationCapture) {
      return;
    }
    final now = DateTime.now();
    final last = _lastResumeNotificationScanAt;
    if (last != null && now.difference(last) < const Duration(seconds: 3)) {
      return;
    }
    _lastResumeNotificationScanAt = now;
    unawaited(
      ref
          .read(notificationCaptureBridgeProvider)
          .scanStatusBarNow()
          .catchError((_) => 0),
    );
  }

  void _scheduleMidnightRollover() {
    _midnightTimer?.cancel();
    final now = DateTime.now();
    final nextMidnight = DateTime(now.year, now.month, now.day + 1, 0, 0, 2);
    final delay = nextMidnight.difference(now);
    _midnightTimer = Timer(
      delay.isNegative ? const Duration(seconds: 5) : delay,
      () {
        if (!mounted) return;
        ref.read(currentLocalDateProvider.notifier).refreshIfChanged();
        _scheduleMidnightRollover();
      },
    );
  }

  void _scheduleBudgetResetRollover() {
    _budgetResetTimer?.cancel();
    final resetHour =
        ref.read(appPreferencesProvider).asData?.value.dailyLimitResetHour ?? 5;
    final now = DateTime.now();
    final nextReset =
        DailyBudgetAdvisor.nextResetTime(now, resetHour: resetHour);
    final delay = nextReset.difference(now);
    _budgetResetTimer = Timer(
      delay.isNegative ? const Duration(seconds: 5) : delay,
      () {
        if (!mounted) return;
        final changed =
            ref.read(currentBudgetCycleDateProvider.notifier).refreshIfChanged();
        if (changed) {
          unawaited(_onBudgetCycleRolledOver());
        }
        _scheduleBudgetResetRollover();
      },
    );
  }

  Future<void> _drainColdStartIntents() async {
    final sharedPath = await MobileShareIntentBridge.consumePendingSharedImage();
    if (sharedPath != null && mounted) {
      await _handleSharedReceiptImage(sharedPath);
    }
    final widgetAction =
        await MobileHomeWidgetBridge.consumePendingWidgetAction();
    if (widgetAction != null && mounted) {
      _handleWidgetAction(widgetAction);
    }
  }

  Future<void> _handleSharedReceiptImage(String path) async {
    final nav = _navKey.currentState;
    if (nav == null) return;
    final ctx = nav.context;
    try {
      final ocr = ref.read(ocrBridgeProvider);
      if (!await ensureScannerReady(ctx, ocr)) return;
      if (!ctx.mounted) return;
      final parsed = await runWithScannerStatusDialog<OcrReceiptResult>(
        ctx,
        title: 'Scanning Shared Receipt',
        initialStatus: 'Preparing receipt scan...',
        task: (onProgress) => ocr.parseReceiptImagePath(
          path,
          onProgress: onProgress,
        ),
      );
      if (parsed == null || !mounted) return;
      await nav.push(
        MaterialPageRoute<void>(
          builder: (_) => CompactReceiptDetailScreen(prefilledOcr: parsed),
        ),
      );
    } catch (e) {
      if (ctx.mounted) {
        ScaffoldMessenger.maybeOf(ctx)
          ?..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text('Scan failed: ${formatScannerError(e)}')),
          );
      }
    }
  }

  void _handleWidgetAction(String action) {
    final nav = _navKey.currentState;
    switch (action) {
      case MobileHomeWidgetActions.openHome:
        ref.read(compactTabProvider.notifier).selectTab(CompactTabs.home);
        break;
      case MobileHomeWidgetActions.openFinance:
        ref.read(compactTabProvider.notifier).selectTab(CompactTabs.finance);
        break;
      case MobileHomeWidgetActions.openPeople:
        ref.read(compactTabProvider.notifier).selectTab(CompactTabs.people);
        break;
      case MobileHomeWidgetActions.scanReceipt:
        if (nav != null) {
          unawaited(
            nav.push(
              MaterialPageRoute<void>(
                builder: (_) => const CompactReceiptDetailScreen(),
              ),
            ),
          );
        } else {
          ref
              .read(compactTabProvider.notifier)
              .selectTab(CompactTabs.transactions);
        }
        break;
      case MobileHomeWidgetActions.addTransaction:
        ref.read(compactTabProvider.notifier).selectTab(CompactTabs.home);
        if (nav != null) {
          unawaited(showEntryComposerSheet(nav.context, ref));
        }
        break;
      case MobileHomeWidgetActions.openNotifications:
        if (nav != null &&
            ref.read(platformCapabilitiesProvider).supportsNotificationCapture) {
          unawaited(
            nav.push(
              MaterialPageRoute<void>(
                builder: (_) => const CompactNotificationsScreen(),
              ),
            ),
          );
        }
        break;
      case MobileHomeWidgetActions.openUpdates:
        if (nav != null) {
          unawaited(
            nav.push(
              MaterialPageRoute<void>(
                builder: (_) => const CompactUpdatesSettingsScreen(),
              ),
            ),
          );
        }
        break;
      case MobileHomeWidgetActions.openLanSync:
        if (nav != null) {
          unawaited(
            nav.push(
              MaterialPageRoute<void>(
                builder: (_) => const CompactLanSyncSettingsScreen(),
              ),
            ),
          );
        }
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    // Keep Android Home Screen widgets automatically synchronized with Drift.
    ref.watch(mobileHomeWidgetSyncProvider);

    final themeMode = ref.watch(themeModeProvider);
    final darkTheme = ref.watch(darkThemeProvider);
    final displayName = ref.watch(
      appPreferencesProvider.select(
        (a) => a.asData?.value.appDisplayName ?? 'Red Cracker',
      ),
    );
    final needsOnboarding = ref.watch(
      appPreferencesProvider.select(
        (a) => a.asData?.value != null && !a.asData!.value.hasCompletedOnboarding,
      ),
    );

    return MaterialApp(
      navigatorKey: _navKey,
      title: displayName,
      theme: AppTheme.lightTheme,
      darkTheme: darkTheme,
      themeMode: themeMode,
      home: needsOnboarding
          ? const CompactOnboardingScreen()
          : LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth >= HyperTokens.wideBreakpoint) {
                  return const WideShell();
                }
                return const CompactShell();
              },
            ),
    );
  }
}
