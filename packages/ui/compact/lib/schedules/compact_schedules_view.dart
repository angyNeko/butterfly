// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../shared/ui_helpers.dart';

/// Full-screen Compact Schedules & Monthly Dues route (also embeddable inside
/// the Ledger tab's Dues sub-view).
class CompactSchedulesScreen extends StatelessWidget {
  const CompactSchedulesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: HyperAmbientCanvas(
        child: CompactSchedulesBody(showBackButton: true),
      ),
    );
  }
}

/// Interactive Monthly Dues + Unified Schedules body (Bills, Installments, Income).
class CompactSchedulesBody extends ConsumerStatefulWidget {
  final bool showBackButton;
  const CompactSchedulesBody({super.key, this.showBackButton = false});

  @override
  ConsumerState<CompactSchedulesBody> createState() =>
      _CompactSchedulesBodyState();
}

class _CompactSchedulesBodyState extends ConsumerState<CompactSchedulesBody> {
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  ScheduleKind? _kindFilter;

  void _shiftMonth(int delta) {
    setState(() {
      _month = DateTime(_month.year, _month.month + delta);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final duesAsync = ref.watch(
      monthlyDuesProvider((year: _month.year, month: _month.month)),
    );
    final schedules = ref.watch(schedulesProvider).asData?.value ?? const [];
    final cadences =
        ref.watch(scheduleCadencesProvider).asData?.value ?? const [];
    final providers =
        ref.watch(providersListProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();

    final cadenceById = {for (final c in cadences) c.uuid: c};
    final providerById = {for (final p in providers) p.uuid: p};
    final defaultSpec = resolveCurrencySpec(currencies, prefs.activeCurrencyCode);

    final filteredSchedules = schedules
        .where((s) => _kindFilter == null || s.kind == _kindFilter)
        .toList()
      ..sort((a, b) => a.nextRunDate.compareTo(b.nextRunDate));

    final dues = duesAsync.asData?.value ?? const [];
    final totalDueMinor = dues
        .where((d) => !d.isPaid)
        .fold<int>(0, (s, d) => s + d.amountMinor);

    return CustomScrollView(
      slivers: [
        if (widget.showBackButton)
          HyperSliverAppBar(
            title: 'Bills & Recurring',
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: HyperGlassIconButton(
                  icon: const Icon(Icons.add_rounded, size: 22),
                  tooltip: 'Add Bill / Recurring',
                  onPressed: () => showScheduleEditorSheet(context, ref),
                ),
              ),
            ],
          ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            16,
            widget.showBackButton ? 8 : 4,
            16,
            HyperTokens.floatingNavClearance,
          ),
          sliver: SliverList.list(
            children: [
              // Month selector & total
              HyperGlassCard(
                tintColor: const Color(0xFF6366F1),
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    Row(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.chevron_left_rounded),
                          onPressed: () => _shiftMonth(-1),
                        ),
                        Expanded(
                          child: Column(
                            children: [
                              Text(
                                '${monthNames[_month.month - 1]} ${_month.year}',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                '${dues.where((d) => !d.isPaid).length} upcoming · ${formatMinor(totalDueMinor, defaultSpec)}',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.chevron_right_rounded),
                          onPressed: () => _shiftMonth(1),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  const Expanded(child: HyperSectionLabel('THIS MONTH\'S BILLS')),
                  if (!widget.showBackButton)
                    TextButton.icon(
                      onPressed: () => showScheduleEditorSheet(context, ref),
                      icon: const Icon(Icons.add_rounded, size: 16),
                      label: const Text('Add Bill'),
                    ),
                ],
              ),
              if (dues.isEmpty)
                HyperGlassCard(
                  padding: const EdgeInsets.all(18),
                  child: Text(
                    'No bills due in ${monthNames[_month.month - 1]} ${_month.year}. Tap "Add Bill" to add a recurring bill, installment, or payday.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              else
                HyperGlassCard(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    children: [
                      for (var i = 0; i < dues.length; i++) ...[
                        if (i > 0) const Divider(height: 1),
                        _DueTile(
                          item: dues[i],
                          spec: resolveCurrencySpec(
                            currencies,
                            dues[i].currencyCode,
                          ),
                          providerName: dues[i].providerUuid == null
                              ? null
                              : providerById[dues[i].providerUuid]?.name,
                          onPostDue: dues[i].isPaid
                              ? null
                              : () {
                                  final sched = dues[i].scheduleUuid == null
                                      ? null
                                      : schedules
                                          .where(
                                            (s) =>
                                                s.uuid == dues[i].scheduleUuid,
                                          )
                                          .firstOrNull;
                                  showPayDueSheet(
                                    context,
                                    ref,
                                    due: dues[i],
                                    schedule: sched,
                                  );
                                },
                        ),
                      ],
                    ],
                  ),
                ),
              const SizedBox(height: 18),
              const HyperSectionLabel('RECURRING ITEMS'),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ChoiceChip(
                      label: const Text('All'),
                      selected: _kindFilter == null,
                      onSelected: (_) => setState(() => _kindFilter = null),
                    ),
                    const SizedBox(width: 8),
                    for (final k in ScheduleKind.values) ...[
                      ChoiceChip(
                        label: Text(scheduleKindLabel(k)),
                        selected: _kindFilter == k,
                        onSelected: (_) => setState(() => _kindFilter = k),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 10),
              if (filteredSchedules.isEmpty)
                HyperGlassCard(
                  padding: const EdgeInsets.all(18),
                  child: Text(
                    'No recurring bills or installments here yet.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              else
                HyperGlassCard(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    children: [
                      for (var i = 0; i < filteredSchedules.length; i++) ...[
                        if (i > 0) const Divider(height: 1),
                        Builder(
                          builder: (context) {
                            final s = filteredSchedules[i];
                            final tpl =
                                ScheduleTemplate.fromJsonString(s.templateJson);
                            final spec =
                                resolveCurrencySpec(currencies, tpl.currencyCode);
                            final cadenceName =
                                cadenceById[s.cadenceUuid]?.name ?? 'Recurring';
                            final provName = s.providerUuid == null
                                ? null
                                : providerById[s.providerUuid]?.name;
                            final color = scheduleKindColor(s.kind);
                            return ListTile(
                              onTap: () => showScheduleEditorSheet(
                                context,
                                ref,
                                existing: s,
                              ),
                              leading: CircleAvatar(
                                backgroundColor: color.withValues(alpha: 0.16),
                                foregroundColor: color,
                                child: Icon(
                                  s.kind == ScheduleKind.installment
                                      ? Icons.credit_score_rounded
                                      : s.kind == ScheduleKind.income
                                          ? Icons.payments_rounded
                                          : Icons.event_repeat_rounded,
                                  size: 20,
                                ),
                              ),
                              title: Text(
                                s.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(
                                [
                                  cadenceName,
                                  'Next ${s.nextRunDate}',
                                  if (s.remainingCycles != null)
                                    '${s.remainingCycles} left',
                                  ?provName,
                                ].join(' · '),
                              ),
                              trailing: Text(
                                formatMinor(tpl.amountMinor, spec),
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            );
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
    );
  }
}

class _DueTile extends StatelessWidget {
  final MonthlyDueItem item;
  final CurrencySpec spec;
  final String? providerName;
  final VoidCallback? onPostDue;

  const _DueTile({
    required this.item,
    required this.spec,
    this.providerName,
    this.onPostDue,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dt = parseIsoDate(item.dueDate);
    final dayLabel = dt == null ? '—' : dt.day.toString().padLeft(2, '0');
    final accent = item.isPaid
        ? const Color(0xFF10B981)
        : (item.remainingCycles != null
            ? const Color(0xFFF59E0B)
            : const Color(0xFF6366F1));

    return ListTile(
      leading: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: accent.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(12),
        ),
        alignment: Alignment.center,
        child: Text(
          dayLabel,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            color: accent,
            fontSize: 15,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
      title: Text(
        item.title,
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      subtitle: Text(
        [
          item.dueDate,
          if (item.remainingCycles != null) '${item.remainingCycles} cycles left',
          ?providerName,
        ].join(' · '),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            formatMinor(item.amountMinor, spec),
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(width: 8),
          if (item.isPaid)
            const Icon(Icons.check_circle_rounded, color: Color(0xFF10B981))
          else
            FilledButton.tonal(
              onPressed: onPostDue,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                visualDensity: VisualDensity.compact,
              ),
              child: const Text('Pay'),
            ),
        ],
      ),
    );
  }
}

/// One-tap "Post / Pay Due" confirmation sheet that creates a balanced entry
/// and advances the underlying schedule (`nextRunDate` & `remainingCycles - 1`).
Future<void> showPayDueSheet(
  BuildContext context,
  WidgetRef ref, {
  required MonthlyDueItem due,
  LedgerSchedule? schedule,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _PayDueSheet(due: due, schedule: schedule),
  );
}

class _PayDueSheet extends ConsumerStatefulWidget {
  final MonthlyDueItem due;
  final LedgerSchedule? schedule;

  const _PayDueSheet({required this.due, this.schedule});

  @override
  ConsumerState<_PayDueSheet> createState() => _PayDueSheetState();
}

class _PayDueSheetState extends ConsumerState<_PayDueSheet> {
  late String _date = todayIsoDate();
  late final TextEditingController _amountCtrl = TextEditingController();
  String? _paymentAccountUuid;
  String? _categoryAccountUuid;
  bool _init = false;
  bool _saving = false;

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final cadences =
        ref.watch(scheduleCadencesProvider).asData?.value ?? const [];
    final spec = resolveCurrencySpec(currencies, widget.due.currencyCode);
    final tpl = widget.schedule != null
        ? ScheduleTemplate.fromJsonString(widget.schedule!.templateJson)
        : null;
    final isIncome = widget.schedule?.kind == ScheduleKind.income;

    final userAccounts = accounts.where((a) => !a.isSystem).toList();
    final liquid = userAccounts
        .where(
          (a) =>
              a.nature == AccountNature.asset ||
              a.nature == AccountNature.liability,
        )
        .toList();
    final targetCats = userAccounts
        .where(
          (a) => isIncome
              ? a.nature == AccountNature.income
              : a.nature == AccountNature.expense,
        )
        .toList();

    if (!_init && accounts.isNotEmpty) {
      _init = true;
      _amountCtrl.text = editableMajor(widget.due.amountMinor, spec);
      _paymentAccountUuid = tpl?.paymentOrDepositAccountUuid ??
          widget.due.accountUuid ??
          liquid.firstOrNull?.uuid;
      _categoryAccountUuid =
          tpl?.expenseOrIncomeAccountUuid ?? targetCats.firstOrNull?.uuid;
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(
        18,
        4,
        18,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const HyperSheetHandle(),
          Text(
            isIncome ? 'Record Recurring Income' : 'Mark Bill as Paid',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            widget.due.title,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _amountCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: 'Amount (${spec.code})',
                    prefixText: '${spec.symbol} ',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton.icon(
                onPressed: () async {
                  final picked = await pickIsoDate(context, _date);
                  if (picked != null) setState(() => _date = picked);
                },
                icon: const Icon(Icons.calendar_today_rounded, size: 16),
                label: Text(_date),
              ),
            ],
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue:
                liquid.any((a) => a.uuid == _paymentAccountUuid)
                    ? _paymentAccountUuid
                    : null,
            decoration: InputDecoration(
              labelText: isIncome ? 'Deposit Account' : 'Pay From Account',
            ),
            items: [
              for (final a in liquid)
                DropdownMenuItem(value: a.uuid, child: Text(a.name)),
            ],
            onChanged: (v) => setState(() => _paymentAccountUuid = v),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue:
                targetCats.any((a) => a.uuid == _categoryAccountUuid)
                    ? _categoryAccountUuid
                    : null,
            decoration: InputDecoration(
              labelText: isIncome ? 'Income Account' : 'Expense Category',
            ),
            items: [
              for (final a in targetCats)
                DropdownMenuItem(value: a.uuid, child: Text(a.name)),
            ],
            onChanged: (v) => setState(() => _categoryAccountUuid = v),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: _saving
                ? null
                : () async {
                    final minor = parseMinorInput(_amountCtrl.text, spec);
                    if (minor == null ||
                        minor <= 0 ||
                        _paymentAccountUuid == null ||
                        _categoryAccountUuid == null) {
                      return;
                    }
                    setState(() => _saving = true);
                    final ledger = ref.read(ledgerRepositoryProvider);
                    if (isIncome) {
                      await ledger.postPayslip(
                        date: _date,
                        depositAccountUuid: _paymentAccountUuid!,
                        netDepositMinor: minor,
                        currencyCode: spec.code,
                        incomeByAccountUuid: {_categoryAccountUuid!: minor},
                        deductionsByAccountUuid: const {},
                        merchantUuid: widget.due.merchantUuid,
                        memo: widget.due.title,
                      );
                    } else {
                      await ledger.postExpense(
                        date: _date,
                        expenseAccountUuid: _categoryAccountUuid!,
                        paymentAccountUuid: _paymentAccountUuid!,
                        amountMinor: minor,
                        currencyCode: spec.code,
                        merchantUuid: widget.due.merchantUuid,
                        memo: widget.due.title,
                        tagUuids: tpl?.tagUuids ?? const [],
                      );
                    }

                    final sched = widget.schedule;
                    if (sched != null) {
                      final cadence = cadences
                          .where((c) => c.uuid == sched.cadenceUuid)
                          .firstOrNull;
                      final nextDate = cadence != null
                          ? advanceScheduleNextRunDate(
                              widget.due.dueDate,
                              cadence,
                            )
                          : sched.nextRunDate;
                      final nextRem = sched.remainingCycles == null
                          ? null
                          : (sched.remainingCycles! - 1).clamp(0, 9999);
                      await ref
                          .read(scheduleRepositoryProvider)
                          .advanceSchedule(
                            sched.uuid,
                            nextRunDate: nextDate,
                            remainingCycles: nextRem,
                          );
                    }
                    if (context.mounted) Navigator.pop(context);
                  },
            icon: const Icon(Icons.check_circle_rounded),
            label: Text(isIncome ? 'Save Income' : 'Save Payment'),
          ),
        ],
      ),
    );
  }
}

/// Add / Edit Unified Schedule Sheet supporting Recurring Bills, Fixed-Term
/// Installments / Standalone Loans (provider_uuid without dummy account +
/// remainingCycles), and Recurring Income / Payslips.
Future<void> showScheduleEditorSheet(
  BuildContext context,
  WidgetRef ref, {
  LedgerSchedule? existing,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _ScheduleEditorSheet(existing: existing),
  );
}

class _ScheduleEditorSheet extends ConsumerStatefulWidget {
  final LedgerSchedule? existing;
  const _ScheduleEditorSheet({this.existing});

  @override
  ConsumerState<_ScheduleEditorSheet> createState() =>
      _ScheduleEditorSheetState();
}

class _ScheduleEditorSheetState extends ConsumerState<_ScheduleEditorSheet> {
  late final TextEditingController _nameCtrl =
      TextEditingController(text: widget.existing?.name ?? '');
  late final TextEditingController _amountCtrl = TextEditingController();
  late final TextEditingController _cyclesCtrl = TextEditingController(
    text: widget.existing?.remainingCycles?.toString() ?? '',
  );
  late ScheduleKind _kind = widget.existing?.kind ?? ScheduleKind.bill;
  late String _nextRunDate = widget.existing?.nextRunDate ?? todayIsoDate();
  String? _cadenceUuid;
  String? _providerUuid;
  String? _merchantUuid;
  String? _paymentAccountUuid;
  String? _categoryAccountUuid;
  final Set<String> _tagUuids = {};
  bool _init = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _amountCtrl.dispose();
    _cyclesCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cadences =
        ref.watch(scheduleCadencesProvider).asData?.value ?? const [];
    final providers =
        ref.watch(providersListProvider).asData?.value ?? const [];
    final merchants = ref.watch(merchantsProvider).asData?.value ?? const [];
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final tags = ref.watch(ledgerTagsProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();

    final spec = resolveCurrencySpec(currencies, prefs.activeCurrencyCode);
    final userAccounts = accounts.where((a) => !a.isSystem).toList();
    final liquid = userAccounts
        .where(
          (a) =>
              a.nature == AccountNature.asset ||
              a.nature == AccountNature.liability,
        )
        .toList();
    final cats = userAccounts
        .where(
          (a) => _kind == ScheduleKind.income
              ? a.nature == AccountNature.income
              : a.nature == AccountNature.expense,
        )
        .toList();

    if (!_init && cadences.isNotEmpty) {
      _init = true;
      final existing = widget.existing;
      if (existing != null) {
        final tpl = ScheduleTemplate.fromJsonString(existing.templateJson);
        _amountCtrl.text = editableMajor(tpl.amountMinor, spec);
        _cadenceUuid = existing.cadenceUuid;
        _providerUuid = existing.providerUuid;
        _merchantUuid = existing.merchantUuid;
        _paymentAccountUuid =
            tpl.paymentOrDepositAccountUuid ?? existing.accountUuid;
        _categoryAccountUuid = tpl.expenseOrIncomeAccountUuid;
        _tagUuids.addAll(tpl.tagUuids);
      } else {
        _cadenceUuid = cadences.first.uuid;
        _paymentAccountUuid = liquid.firstOrNull?.uuid;
        _categoryAccountUuid = cats.firstOrNull?.uuid;
        final billTag = tags
            .where((t) => t.name.toLowerCase().contains('bill'))
            .firstOrNull;
        if (billTag != null) _tagUuids.add(billTag.uuid);
      }
    }

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.85,
        maxChildSize: 0.96,
        builder: (ctx, scrollCtrl) => ListView(
          controller: scrollCtrl,
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 28),
          children: [
            const HyperSheetHandle(),
            Text(
              widget.existing == null
                  ? 'Add Bill / Recurring'
                  : 'Edit Recurring Item',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (final k in ScheduleKind.values)
                  ChoiceChip(
                    label: Text(scheduleKindLabel(k)),
                    selected: _kind == k,
                    onSelected: (_) => setState(() {
                      _kind = k;
                      _categoryAccountUuid = null;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Name',
                hintText: 'e.g. Converge Fiber, SPayLater 0%, Payroll',
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _amountCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'Amount (${spec.code})',
                      prefixText: '${spec.symbol} ',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await pickIsoDate(context, _nextRunDate);
                    if (picked != null) setState(() => _nextRunDate = picked);
                  },
                  icon: const Icon(Icons.calendar_today_rounded, size: 16),
                  label: Text(_nextRunDate),
                ),
              ],
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: cadences.any((c) => c.uuid == _cadenceUuid)
                  ? _cadenceUuid
                  : null,
              decoration: const InputDecoration(labelText: 'Repeats'),
              items: [
                for (final c in cadences)
                  DropdownMenuItem(value: c.uuid, child: Text(c.name)),
              ],
              onChanged: (v) => setState(() => _cadenceUuid = v),
            ),
            if (_kind == ScheduleKind.installment) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _cyclesCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Payments Left',
                  hintText: 'e.g. 6',
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String?>(
                initialValue: _providerUuid,
                decoration: const InputDecoration(
                  labelText: 'Installment / Loan App (optional)',
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('None'),
                  ),
                  for (final p in providers)
                    DropdownMenuItem<String?>(value: p.uuid, child: Text(p.name)),
                ],
                onChanged: (v) => setState(() => _providerUuid = v),
              ),
            ],
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              initialValue: cats.any((a) => a.uuid == _categoryAccountUuid)
                  ? _categoryAccountUuid
                  : null,
              decoration: InputDecoration(
                labelText: _kind == ScheduleKind.income
                    ? 'Income Account'
                    : 'Expense Category',
              ),
              items: [
                for (final a in cats)
                  DropdownMenuItem<String?>(value: a.uuid, child: Text(a.name)),
              ],
              onChanged: (v) => setState(() => _categoryAccountUuid = v),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              initialValue: liquid.any((a) => a.uuid == _paymentAccountUuid)
                  ? _paymentAccountUuid
                  : null,
              decoration: InputDecoration(
                labelText: _kind == ScheduleKind.income
                    ? 'Deposit Account'
                    : 'Default Payment Account (optional)',
              ),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Choose on payment'),
                ),
                for (final a in liquid)
                  DropdownMenuItem<String?>(value: a.uuid, child: Text(a.name)),
              ],
              onChanged: (v) => setState(() => _paymentAccountUuid = v),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              initialValue: _merchantUuid,
              decoration:
                  const InputDecoration(labelText: 'Merchant / Biller (optional)'),
              items: [
                const DropdownMenuItem<String?>(value: null, child: Text('None')),
                for (final m in merchants)
                  DropdownMenuItem<String?>(value: m.uuid, child: Text(m.name)),
              ],
              onChanged: (v) => setState(() => _merchantUuid = v),
            ),
            const SizedBox(height: 12),
            const HyperSectionLabel('DEFAULT TAGS'),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final t in tags)
                  FilterChip(
                    label: Text(t.name),
                    selected: _tagUuids.contains(t.uuid),
                    onSelected: (sel) => setState(() {
                      if (sel) {
                        _tagUuids.add(t.uuid);
                      } else {
                        _tagUuids.remove(t.uuid);
                      }
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                if (widget.existing != null) ...[
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: theme.colorScheme.error,
                      ),
                      onPressed: () async {
                        await ref
                            .read(scheduleRepositoryProvider)
                            .softDelete(widget.existing!.uuid);
                        if (context.mounted) Navigator.pop(context);
                      },
                      child: const Text('Archive'),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    onPressed: () async {
                      final name = _nameCtrl.text.trim();
                      final minor = parseMinorInput(_amountCtrl.text, spec);
                      if (name.isEmpty ||
                          minor == null ||
                          minor <= 0 ||
                          _cadenceUuid == null) {
                        return;
                      }
                      final cycles = _kind == ScheduleKind.installment
                          ? int.tryParse(_cyclesCtrl.text.trim())
                          : null;
                      final tpl = ScheduleTemplate(
                        amountMinor: minor,
                        currencyCode: spec.code,
                        expenseOrIncomeAccountUuid: _categoryAccountUuid,
                        paymentOrDepositAccountUuid: _paymentAccountUuid,
                        tagUuids: _tagUuids.toList(),
                        memo: name,
                      );
                      final item = LedgerSchedule(
                        uuid: widget.existing?.uuid ?? newUuidV7(),
                        name: name,
                        kind: _kind,
                        cadenceUuid: _cadenceUuid!,
                        providerUuid: _providerUuid,
                        merchantUuid: _merchantUuid,
                        accountUuid: _paymentAccountUuid,
                        nextRunDate: _nextRunDate,
                        remainingCycles: cycles,
                        templateJson: tpl.toJsonString(),
                      );
                      await ref.read(scheduleRepositoryProvider).upsert(item);
                      if (context.mounted) Navigator.pop(context);
                    },
                    child: const Text('Save Schedule'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
