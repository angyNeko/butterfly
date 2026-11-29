import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/hyper_glass.dart';
import '../../../core/utils/money_format.dart';
import '../../categories/controllers/categories_controller.dart';
import '../controllers/notification_inbox_controller.dart';
import '../controllers/notification_settings_controller.dart';
import '../models/captured_notification.dart';
import 'notification_inbox_view.dart';

class NotificationSettingsView extends ConsumerStatefulWidget {
  const NotificationSettingsView({super.key});

  @override
  ConsumerState<NotificationSettingsView> createState() =>
      _NotificationSettingsViewState();
}

class _NotificationSettingsViewState
    extends ConsumerState<NotificationSettingsView>
    with WidgetsBindingObserver {
  final _testTitleCtrl = TextEditingController(text: 'Jollibee');
  final _testTextCtrl = TextEditingController(
    text: '₱299.00 with Visa •••• 1234',
  );
  String _testPackage = SupportedFinanceApp.googleWalletPackage;
  bool _sendingTest = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Future.microtask(() {
      ref.read(notificationSettingsControllerProvider.notifier).refreshStatus();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _testTitleCtrl.dispose();
    _testTextCtrl.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(notificationSettingsControllerProvider.notifier).refreshStatus();
      ref.read(notificationInboxControllerProvider.notifier).drainNativeInbox();
    }
  }

  void _applyPreset({
    required String packageName,
    required String title,
    required String text,
  }) {
    setState(() {
      _testPackage = packageName;
      _testTitleCtrl.text = title;
      _testTextCtrl.text = text;
    });
  }

  Future<void> _sendRealTestNotification() async {
    final settings = ref.read(notificationSettingsControllerProvider);
    if (!settings.notificationAccessGranted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'Grant Notification Access first so the listener can capture it.',
          ),
          action: SnackBarAction(
            label: 'Grant',
            onPressed: () => ref
                .read(notificationSettingsControllerProvider.notifier)
                .openNotificationAccessSettings(),
          ),
        ),
      );
      return;
    }

    final title = _testTitleCtrl.text.trim();
    final text = _testTextCtrl.text.trim();
    if (title.isEmpty && text.isEmpty) return;

    setState(() => _sendingTest = true);
    try {
      ref.read(lastCapturedNotificationProvider.notifier).clear();
      final posted = await ref
          .read(notificationSettingsControllerProvider.notifier)
          .triggerRealNotification(
            title: title,
            text: text,
            simulatedPackage: _testPackage,
          );

      if (!mounted) return;
      if (!posted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Notification permission was denied. Enable notifications in App Settings to test.',
            ),
          ),
        );
        return;
      }

      // Give Android a brief moment to deliver to NotificationListenerService,
      // then also drain any file-queued event as fallback.
      await Future<void>.delayed(const Duration(milliseconds: 600));
      if (!mounted) return;
      await ref
          .read(notificationInboxControllerProvider.notifier)
          .drainNativeInbox();
    } finally {
      if (mounted) setState(() => _sendingTest = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(notificationSettingsControllerProvider);
    final ctrl = ref.read(notificationSettingsControllerProvider.notifier);
    final lastCaptured = kDebugMode
        ? ref.watch(lastCapturedNotificationProvider)
        : null;
    final pendingCount =
        ref.watch(notificationInboxControllerProvider).asData?.value.length ??
        0;
    final rulesAsync = ref.watch(merchantRulesProvider);
    final categoriesMap =
        ref.watch(categoriesMapProvider).asData?.value ?? const {};
    final theme = Theme.of(context);

    return HyperAmbientCanvas(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: const Text(
            'Notification Auto-Logging',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          actions: [
            if (pendingCount > 0)
              TextButton.icon(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const NotificationInboxView(),
                    ),
                  );
                },
                icon: Badge(
                  label: Text('$pendingCount'),
                  child: const Icon(Icons.inbox_outlined, size: 20),
                ),
                label: const Text('Inbox'),
              ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
          children: [
            // 1. Permissions & Always-On Background (No Sleep)
            const _SectionHeader('BACKGROUND & PERMISSIONS'),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: Icon(
                      settings.notificationAccessGranted
                          ? Icons.verified_user_outlined
                          : Icons.notifications_off_outlined,
                      color: settings.notificationAccessGranted
                          ? Colors.green.shade600
                          : Colors.amber.shade800,
                    ),
                    title: const Text(
                      'Notification Access',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      settings.notificationAccessGranted
                          ? 'Active — capturing enabled financial apps'
                          : 'Required to read payment alerts from the notification bar',
                    ),
                    trailing: FilledButton.tonal(
                      onPressed: ctrl.openNotificationAccessSettings,
                      child: Text(
                        settings.notificationAccessGranted ? 'Manage' : 'Grant',
                      ),
                    ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: Icon(
                      settings.ignoringBatteryOptimizations
                          ? Icons.battery_charging_full_outlined
                          : Icons.battery_alert_outlined,
                      color: settings.ignoringBatteryOptimizations
                          ? Colors.green.shade600
                          : Colors.amber.shade800,
                    ),
                    title: const Text(
                      'Battery Unrestricted (No Sleep)',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      settings.ignoringBatteryOptimizations
                          ? 'Unrestricted — Android Doze will not sleep this app'
                          : 'Disable battery optimization so background capture never sleeps',
                    ),
                    trailing: FilledButton.tonal(
                      onPressed: ctrl.requestIgnoreBatteryOptimizations,
                      child: Text(
                        settings.ignoringBatteryOptimizations
                            ? 'Allowed'
                            : 'Allow',
                      ),
                    ),
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    secondary: Icon(
                      Icons.bolt_outlined,
                      color: settings.keepAliveRunning
                          ? Colors.green.shade600
                          : theme.colorScheme.primary,
                    ),
                    title: const Text(
                      'Always-On Background Service',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      settings.keepAliveRunning
                          ? 'Running in background (auto-restarts on reboot)'
                          : 'Keeps a silent foreground service running so HyperOS/Android will not kill the listener',
                    ),
                    value: settings.keepAliveEnabled,
                    onChanged: (val) async {
                      final ok = await ctrl.setKeepAliveEnabled(val);
                      if (!ok && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Could not start background service. Check notification permissions.',
                            ),
                          ),
                        );
                      }
                    },
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: Icon(
                      Icons.rocket_launch_outlined,
                      color: theme.colorScheme.primary,
                    ),
                    title: const Text(
                      'Autostart (Xiaomi / OEM)',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: const Text(
                      'Enable Autostart on HyperOS / MIUI so the app stays active after reboot',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: ctrl.openAutostartSettings,
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // 2. Monitored Financial Apps
            const _SectionHeader('MONITORED FINANCIAL APPS'),
            Card(
              child: Column(
                children: [
                  for (var i = 0; i < SupportedFinanceApp.all.length; i++) ...[
                    if (i > 0) const Divider(height: 1),
                    SwitchListTile(
                      title: Text(
                        SupportedFinanceApp.all[i].name,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(SupportedFinanceApp.all[i].description),
                      value: settings.enabledPackages.contains(
                        SupportedFinanceApp.all[i].packageName,
                      ),
                      onChanged: (enabled) => ctrl.togglePackage(
                        SupportedFinanceApp.all[i].packageName,
                        enabled,
                      ),
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 20),

            // 3. Smart Behavior
            const _SectionHeader('REAL-TIME BALANCES & AUTOMATION'),
            Card(
              child: Column(
                children: [
                  SwitchListTile(
                    title: const Text(
                      'Real-Time Transfers & CC Payments',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: const Text(
                      'Immediately move balances (e.g. Maya Wallet ↔ Maya Savings) and restore Credit Card limits on payment',
                    ),
                    value: settings.autoConfirmTransfers,
                    onChanged: ctrl.setAutoConfirmTransfers,
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    title: const Text(
                      'Real-Time Balance Updates (All Matched)',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: const Text(
                      'Immediately update wallet & card balances for matched expenses/income (still reconciles cleanly with scanned receipts)',
                    ),
                    value: settings.realTimeAllMatched,
                    onChanged: ctrl.setRealTimeAllMatched,
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    title: const Text(
                      'Auto-Confirm Known Merchants',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: const Text(
                      'Skip Pending Inbox when a merchant already has a learned rule',
                    ),
                    value: settings.autoConfirmKnownMerchants,
                    onChanged: ctrl.setAutoConfirmKnownMerchants,
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    title: const Text(
                      'Gemini Merchant Name Cleanup',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: const Text(
                      'Use your Gemini API key once per unrecognized POS name (built-in PH brand aliases work offline)',
                    ),
                    value: settings.geminiMerchantAssist,
                    onChanged: ctrl.setGeminiMerchantAssist,
                  ),
                ],
              ),
            ),

            // 4. Learned Merchant Rules
            rulesAsync.when(
              loading: () => const SizedBox.shrink(),
              error: (_, _) => const SizedBox.shrink(),
              data: (rules) {
                if (rules.isEmpty) return const SizedBox.shrink();
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 20),
                    _SectionHeader('LEARNED MERCHANT RULES (${rules.length})'),
                    Card(
                      child: Column(
                        children: [
                          for (var i = 0; i < rules.length; i++) ...[
                            if (i > 0) const Divider(height: 1),
                            ListTile(
                              title: Text(
                                rules[i].displayName ??
                                    rules[i].normalizedMerchant,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                'Matches "${rules[i].normalizedMerchant}"'
                                '${rules[i].categoryId != null && categoriesMap[rules[i].categoryId!] != null ? " • ${categoriesMap[rules[i].categoryId!]!.name}" : ""}',
                              ),
                              trailing: IconButton(
                                icon: const Icon(
                                  Icons.delete_outline,
                                  size: 20,
                                ),
                                tooltip: 'Remove rule',
                                onPressed: () => ref
                                    .read(
                                      notificationInboxControllerProvider
                                          .notifier,
                                    )
                                    .deleteMerchantRule(rules[i].ruleId),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),

            if (kDebugMode) ...[
              const SizedBox(height: 20),

              // 5. Debug-only Diagnostics & Real Notification Bar Test Trigger
              const _SectionHeader('DIAGNOSTICS (DEBUG ONLY)'),
              Card(
                clipBehavior: Clip.antiAlias,
                child: Theme(
                  data: theme.copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    initiallyExpanded: false,
                    leading: Icon(
                      Icons.bug_report_outlined,
                      color: theme.colorScheme.primary,
                    ),
                    title: const Text(
                      'Test Notification Capture',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: const Text(
                      'Send a real status-bar test alert to verify listener health',
                    ),
                    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            ActionChip(
                              avatar: const Icon(
                                Icons.wallet_outlined,
                                size: 16,
                              ),
                              label: const Text('Google Wallet'),
                              onPressed: () => _applyPreset(
                                packageName:
                                    SupportedFinanceApp.googleWalletPackage,
                                title: 'Jollibee',
                                text: '₱299.00 with Visa •••• 1234',
                              ),
                            ),
                            ActionChip(
                              avatar: const Icon(Icons.qr_code_2, size: 16),
                              label: const Text('GCash'),
                              onPressed: () => _applyPreset(
                                packageName: SupportedFinanceApp.gcashPackage,
                                title: 'GCash',
                                text: 'You have paid PHP 450.00 to STARBUCKS BGC. Ref No. 982341',
                              ),
                            ),
                            ActionChip(
                              avatar: const Icon(Icons.credit_card, size: 16),
                              label: const Text('Maya'),
                              onPressed: () => _applyPreset(
                                packageName: SupportedFinanceApp.mayaPackage,
                                title: 'Maya',
                                text: 'You paid ₱185.50 at 7-Eleven using Maya Card ending in 5678.',
                              ),
                            ),
                            ActionChip(
                              avatar: const Icon(Icons.sms_outlined, size: 16),
                              label: const Text('Maya SMS'),
                              onPressed: () => _applyPreset(
                                packageName:
                                    SupportedFinanceApp.googleMessagesPackage,
                                title: 'Maya',
                                text: 'You paid PHP260.00 at GRAB using card ending in 5678.',
                              ),
                            ),
                            ActionChip(
                              avatar: const Icon(
                                Icons.account_balance,
                                size: 16,
                              ),
                              label: const Text('BPI Credit'),
                              onPressed: () => _applyPreset(
                                packageName: SupportedFinanceApp.bpiPackage,
                                title: 'BPI Card Alert',
                                text: 'PHP 1,425.60 was charged at PPI HOLDINGS, INC. on card ending in 1234.',
                              ),
                            ),
                            ActionChip(
                              avatar: const Icon(Icons.swap_horiz, size: 16),
                              label: const Text('Maya → Savings'),
                              onPressed: () => _applyPreset(
                                packageName: SupportedFinanceApp.mayaPackage,
                                title: 'Maya',
                                text: 'You moved ₱1,500.00 from Maya Wallet to Maya Savings.',
                              ),
                            ),
                            ActionChip(
                              avatar: const Icon(
                                Icons.credit_score_outlined,
                                size: 16,
                              ),
                              label: const Text('Pay CC'),
                              onPressed: () => _applyPreset(
                                packageName: SupportedFinanceApp.mayaPackage,
                                title: 'Credit Card Payment',
                                text: 'You paid PHP 1,425.60 from Maya Wallet to BPI Visa Credit Card ending in 1234.',
                              ),
                            ),
                            ActionChip(
                              avatar: const Icon(
                                Icons.calendar_month_outlined,
                                size: 16,
                              ),
                              label: const Text('Pay Atome (GCash)'),
                              onPressed: () => _applyPreset(
                                packageName: SupportedFinanceApp.gcashPackage,
                                title: 'GCash',
                                text: 'You have paid PHP 1,000.00 to ATOME. Ref No. 441209',
                              ),
                            ),
                            ActionChip(
                              avatar: const Icon(
                                Icons.verified_outlined,
                                size: 16,
                              ),
                              label: const Text('Atome Received'),
                              onPressed: () => _applyPreset(
                                packageName: SupportedFinanceApp.atomePackage,
                                title: 'Atome',
                                text: 'Payment of ₱1,000.00 received! Your installment has been paid.',
                              ),
                            ),
                            ActionChip(
                              avatar: const Icon(
                                Icons.payments_outlined,
                                size: 16,
                              ),
                              label: const Text('Pay Luvit'),
                              onPressed: () => _applyPreset(
                                packageName: SupportedFinanceApp.mayaPackage,
                                title: 'Maya',
                                text: 'You paid ₱1,200.00 from Maya Wallet to Luvit.',
                              ),
                            ),
                            ActionChip(
                              avatar: const Icon(
                                Icons.account_balance_outlined,
                                size: 16,
                              ),
                              label: const Text('Bank → Wallet'),
                              onPressed: () => _applyPreset(
                                packageName:
                                    SupportedFinanceApp.securityBankPackage,
                                title: 'Security Bank',
                                text: 'You transferred PHP 5,000.00 to Maya Wallet via InstaPay.',
                              ),
                            ),
                            ActionChip(
                              avatar: const Icon(
                                Icons.receipt_long_outlined,
                                size: 16,
                              ),
                              label: const Text('Loan Auto-Debit'),
                              onPressed: () => _applyPreset(
                                packageName:
                                    SupportedFinanceApp.securityBankPackage,
                                title: 'Security Bank',
                                text: 'Auto-debit of PHP 2,500.00 for Salary Advance Loan.',
                              ),
                            ),
                            ActionChip(
                              avatar: const Icon(
                                Icons.shopping_bag_outlined,
                                size: 16,
                              ),
                              label: const Text('BNPL Advance'),
                              onPressed: () => _applyPreset(
                                packageName: SupportedFinanceApp.mayaPackage,
                                title: 'Maya',
                                text: 'You paid ₱1,000.00 from Maya Wallet to LazPayLater.',
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        initialValue: _testPackage,
                        decoration: const InputDecoration(
                          labelText: 'Simulated Source App',
                          isDense: true,
                        ),
                        items: SupportedFinanceApp.all
                            .map(
                              (app) => DropdownMenuItem(
                                value: app.packageName,
                                child: Text(app.name),
                              ),
                            )
                            .toList(),
                        onChanged: (val) {
                          if (val != null) setState(() => _testPackage = val);
                        },
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _testTitleCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Notification Title',
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _testTextCtrl,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'Notification Body',
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: _sendingTest
                              ? null
                              : _sendRealTestNotification,
                          icon: _sendingTest
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.notifications_active_outlined),
                          label: const Text(
                            'Send Real Notification to Status Bar',
                          ),
                        ),
                      ),
                      if (lastCaptured != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.green.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: Colors.green.shade600.withValues(
                                alpha: 0.4,
                              ),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.check_circle_outline,
                                color: Colors.green.shade600,
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      lastCaptured.isConfirmed
                                          ? 'Applied live to balances!'
                                          : 'Captured from status bar!',
                                      style: theme.textTheme.labelMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                            color: Colors.green.shade700,
                                          ),
                                    ),
                                    Text(
                                      '${lastCaptured.title} • ${formatMoney(lastCaptured.amount, lastCaptured.currency)} (${SupportedFinanceApp.displayNameForPackage(lastCaptured.notificationPackage)})',
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              if (!lastCaptured.isConfirmed)
                                TextButton(
                                  onPressed: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) =>
                                            const NotificationInboxView(),
                                      ),
                                    );
                                  },
                                  child: const Text('Open'),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String text;

  const _SectionHeader(this.text);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
      child: Text(
        text,
        style: theme.textTheme.labelMedium?.copyWith(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.9,
        ),
      ),
    );
  }
}
