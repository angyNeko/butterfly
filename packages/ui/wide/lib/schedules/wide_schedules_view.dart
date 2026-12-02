// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../shared/wide_helpers.dart';

/// Wide two-column Unified Schedules & Monthly Dues workspace:
/// - Left: Monthly Dues (`watchMonthlyDues`) with month stepper + one-tap "Post / Pay Due".
/// - Right: Active Schedules (Recurring Bills, Installments w/ provider & cycles, Income).
class WideSchedulesView extends ConsumerStatefulWidget {
  const WideSchedulesView({super.key});

  @override
  ConsumerState<WideSchedulesView> createState() => _WideSchedulesViewState();
}

class _WideSchedulesViewState extends ConsumerState<WideSchedulesView> {
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  ScheduleKind? _kindFilter;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dues = ref
            .watch(
              monthlyDuesProvider((year: _month.year, month: _month.month)),
            )
            .asData
            ?.value ??
        const [];
    final schedules = ref.watch(schedulesProvider).asData?.value ?? const [];
    final cadences =
        ref.watch(scheduleCadencesProvider).asData?.value ?? const [];
    final providers =
        ref.watch(providersListProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final prefs =
        ref.watch(appPreferencesProvider).asData?.value ?? const AppPreferences();
    final spec = wideResolveCurrency(currencies, prefs.activeCurrencyCode);
    final cadenceById = {for (final c in cadences) c.uuid: c};
    final provById = {for (final p in providers) p.uuid: p};

    final filtered = schedules
        .where((s) => _kindFilter == null || s.kind == _kindFilter)
        .toList()
      ..sort((a, b) => a.nextRunDate.compareTo(b.nextRunDate));

    final unpaidTotal = dues
        .where((d) => !d.isPaid)
        .fold<int>(0, (s, d) => s + d.amountMinor);

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Schedules & Monthly Dues',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                  ),
                ),
              ),
              FilledButton.icon(
                onPressed: () => showWideScheduleDialog(context, ref),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('New Schedule'),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Left: Monthly Dues Calendar/List
                Expanded(
                  child: HyperGlassCard(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            IconButton(
                              onPressed: () => setState(
                                () => _month = DateTime(
                                  _month.year,
                                  _month.month - 1,
                                ),
                              ),
                              icon: const Icon(Icons.chevron_left_rounded),
                            ),
                            Expanded(
                              child: Column(
                                children: [
                                  Text(
                                    '${wideMonthNames[_month.month - 1]} ${_month.year}',
                                    style: theme.textTheme.titleLarge?.copyWith(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  Text(
                                    '${dues.where((d) => !d.isPaid).length} open · ${wideFormatMinor(unpaidTotal, spec)}',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              onPressed: () => setState(
                                () => _month = DateTime(
                                  _month.year,
                                  _month.month + 1,
                                ),
                              ),
                              icon: const Icon(Icons.chevron_right_rounded),
                            ),
                          ],
                        ),
                        const Divider(height: 18),
                        Expanded(
                          child: dues.isEmpty
                              ? const Center(
                                  child: Text('No dues projected for this month.'),
                                )
                              : ListView.separated(
                                  itemCount: dues.length,
                                  separatorBuilder: (_, _) =>
                                      const Divider(height: 1),
                                  itemBuilder: (context, idx) {
                                    final d = dues[idx];
                                    final dSpec = wideResolveCurrency(
                                      currencies,
                                      d.currencyCode,
                                    );
                                    final sched = d.scheduleUuid == null
                                        ? null
                                        : schedules
                                            .where(
                                              (s) => s.uuid == d.scheduleUuid,
                                            )
                                            .firstOrNull;
                                    return ListTile(
                                      title: Text(
                                        d.title,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      subtitle: Text(
                                        [
                                          d.dueDate,
                                          if (d.remainingCycles != null)
                                            '${d.remainingCycles} cycles left',
                                          if (d.providerUuid != null)
                                            provById[d.providerUuid]?.name ?? '',
                                        ].where((x) => x.isNotEmpty).join(' · '),
                                      ),
                                      trailing: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            wideFormatMinor(d.amountMinor, dSpec),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontFeatures: [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          if (d.isPaid)
                                            const Icon(
                                              Icons.check_circle_rounded,
                                              color: Color(0xFF10B981),
                                            )
                                          else
                                            FilledButton.tonal(
                                              onPressed: () =>
                                                  showWidePayDueDialog(
                                                context,
                                                ref,
                                                due: d,
                                                schedule: sched,
                                              ),
                                              child: const Text('Post / Pay'),
                                            ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 18),

                // Right: Active Schedules
                Expanded(
                  child: HyperGlassCard(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(
                          spacing: 8,
                          children: [
                            ChoiceChip(
                              label: const Text('All'),
                              selected: _kindFilter == null,
                              onSelected: (_) =>
                                  setState(() => _kindFilter = null),
                            ),
                            for (final k in ScheduleKind.values)
                              ChoiceChip(
                                label: Text(wideScheduleKindLabel(k)),
                                selected: _kindFilter == k,
                                onSelected: (_) =>
                                    setState(() => _kindFilter = k),
                              ),
                          ],
                        ),
                        const Divider(height: 18),
                        Expanded(
                          child: filtered.isEmpty
                              ? const Center(
                                  child: Text('No active schedules found.'),
                                )
                              : ListView.separated(
                                  itemCount: filtered.length,
                                  separatorBuilder: (_, _) =>
                                      const Divider(height: 1),
                                  itemBuilder: (context, idx) {
                                    final s = filtered[idx];
                                    final tpl = ScheduleTemplate.fromJsonString(
                                      s.templateJson,
                                    );
                                    final sSpec = wideResolveCurrency(
                                      currencies,
                                      tpl.currencyCode,
                                    );
                                    final color = wideScheduleKindColor(s.kind);
                                    return ListTile(
                                      onTap: () => showWideScheduleDialog(
                                        context,
                                        ref,
                                        existing: s,
                                      ),
                                      leading: CircleAvatar(
                                        backgroundColor:
                                            color.withValues(alpha: 0.16),
                                        foregroundColor: color,
                                        child: Icon(
                                          s.kind == ScheduleKind.installment
                                              ? Icons.credit_score_rounded
                                              : s.kind == ScheduleKind.income
                                                  ? Icons.payments_rounded
                                                  : Icons.event_repeat_rounded,
                                          size: 18,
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
                                          cadenceById[s.cadenceUuid]?.name ??
                                              'Recurring',
                                          'Next ${s.nextRunDate}',
                                          if (s.remainingCycles != null)
                                            '${s.remainingCycles} left',
                                          if (s.providerUuid != null)
                                            provById[s.providerUuid]?.name ?? '',
                                        ].where((x) => x.isNotEmpty).join(' · '),
                                      ),
                                      trailing: Text(
                                        wideFormatMinor(tpl.amountMinor, sSpec),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontFeatures: [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> showWidePayDueDialog(
  BuildContext context,
  WidgetRef ref, {
  required MonthlyDueItem due,
  LedgerSchedule? schedule,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => Dialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(HyperTokens.sheetRadius),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: _WidePayDueBody(due: due, schedule: schedule),
      ),
    ),
  );
}

class _WidePayDueBody extends ConsumerStatefulWidget {
  final MonthlyDueItem due;
  final LedgerSchedule? schedule;
  const _WidePayDueBody({required this.due, this.schedule});

  @override
  ConsumerState<_WidePayDueBody> createState() => _WidePayDueBodyState();
}

class _WidePayDueBodyState extends ConsumerState<_WidePayDueBody> {
  late String _date = todayIsoDate();
  final TextEditingController _amountCtrl = TextEditingController();
  String? _paymentAccountUuid;
  String? _catAccountUuid;
  bool _init = false;
  bool _saving = false;

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final currencies = ref.watch(currenciesProvider).asData?.value ?? const [];
    final cadences =
        ref.watch(scheduleCadencesProvider).asData?.value ?? const [];
    final spec = wideResolveCurrency(currencies, widget.due.currencyCode);
    final tpl = widget.schedule != null
        ? ScheduleTemplate.fromJsonString(widget.schedule!.templateJson)
        : null;
    final isIncome = widget.schedule?.kind == ScheduleKind.income;
    final user = accounts.where((a) => !a.isSystem).toList();
    final liquid = user
        .where(
          (a) =>
              a.nature == AccountNature.asset ||
              a.nature == AccountNature.liability,
        )
        .toList();
    final cats = user
        .where(
          (a) => isIncome
              ? a.nature == AccountNature.income
              : a.nature == AccountNature.expense,
        )
        .toList();

    if (!_init && accounts.isNotEmpty) {
      _init = true;
      _amountCtrl.text = wideEditableMajor(widget.due.amountMinor, spec);
      _paymentAccountUuid = tpl?.paymentOrDepositAccountUuid ??
          widget.due.accountUuid ??
          liquid.firstOrNull?.uuid;
      _catAccountUuid =
          tpl?.expenseOrIncomeAccountUuid ?? cats.firstOrNull?.uuid;
    }

    return Padding(
      padding: const EdgeInsets.all(22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            isIncome ? 'Post Scheduled Income' : 'Post / Pay Due',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
          Text(widget.due.title),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _amountCtrl,
                  decoration: InputDecoration(
                    labelText: 'Amount (${spec.code})',
                    prefixText: '${spec.symbol} ',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton.icon(
                onPressed: () async {
                  final picked = await widePickDate(context, _date);
                  if (picked != null) setState(() => _date = picked);
                },
                icon: const Icon(Icons.calendar_today_rounded, size: 15),
                label: Text(_date),
              ),
            ],
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: liquid.any((a) => a.uuid == _paymentAccountUuid)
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
            initialValue: cats.any((a) => a.uuid == _catAccountUuid)
                ? _catAccountUuid
                : null,
            decoration: InputDecoration(
              labelText: isIncome ? 'Income Account' : 'Expense Category',
            ),
            items: [
              for (final a in cats)
                DropdownMenuItem(value: a.uuid, child: Text(a.name)),
            ],
            onChanged: (v) => setState(() => _catAccountUuid = v),
          ),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              const SizedBox(width: 10),
              FilledButton.icon(
                onPressed: _saving
                    ? null
                    : () async {
                        final minor = wideParseMinor(_amountCtrl.text, spec);
                        if (minor == null ||
                            minor <= 0 ||
                            _paymentAccountUuid == null ||
                            _catAccountUuid == null) {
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
                            incomeByAccountUuid: {_catAccountUuid!: minor},
                            deductionsByAccountUuid: const {},
                            merchantUuid: widget.due.merchantUuid,
                            memo: widget.due.title,
                          );
                        } else {
                          await ledger.postExpense(
                            date: _date,
                            expenseAccountUuid: _catAccountUuid!,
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
                icon: const Icon(Icons.check_rounded),
                label: const Text('Post & Advance'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

Future<void> showWideScheduleDialog(
  BuildContext context,
  WidgetRef ref, {
  LedgerSchedule? existing,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => Dialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(HyperTokens.sheetRadius),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540, maxHeight: 700),
        child: _WideScheduleEditorBody(existing: existing),
      ),
    ),
  );
}

class _WideScheduleEditorBody extends ConsumerStatefulWidget {
  final LedgerSchedule? existing;
  const _WideScheduleEditorBody({this.existing});

  @override
  ConsumerState<_WideScheduleEditorBody> createState() =>
      _WideScheduleEditorBodyState();
}

class _WideScheduleEditorBodyState
    extends ConsumerState<_WideScheduleEditorBody> {
  late final TextEditingController _nameCtrl =
      TextEditingController(text: widget.existing?.name ?? '');
  final TextEditingController _amountCtrl = TextEditingController();
  late final TextEditingController _cyclesCtrl = TextEditingController(
    text: widget.existing?.remainingCycles?.toString() ?? '',
  );
  late ScheduleKind _kind = widget.existing?.kind ?? ScheduleKind.bill;
  late String _nextRunDate = widget.existing?.nextRunDate ?? todayIsoDate();
  String? _cadenceUuid;
  String? _providerUuid;
  String? _merchantUuid;
  String? _paymentAccountUuid;
  String? _catAccountUuid;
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
    final spec = wideResolveCurrency(currencies, prefs.activeCurrencyCode);

    final user = accounts.where((a) => !a.isSystem).toList();
    final liquid = user
        .where(
          (a) =>
              a.nature == AccountNature.asset ||
              a.nature == AccountNature.liability,
        )
        .toList();
    final cats = user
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
        _amountCtrl.text = wideEditableMajor(tpl.amountMinor, spec);
        _cadenceUuid = existing.cadenceUuid;
        _providerUuid = existing.providerUuid;
        _merchantUuid = existing.merchantUuid;
        _paymentAccountUuid =
            tpl.paymentOrDepositAccountUuid ?? existing.accountUuid;
        _catAccountUuid = tpl.expenseOrIncomeAccountUuid;
        _tagUuids.addAll(tpl.tagUuids);
      } else {
        _cadenceUuid = cadences.first.uuid;
        _paymentAccountUuid = liquid.firstOrNull?.uuid;
        _catAccountUuid = cats.firstOrNull?.uuid;
      }
    }

    return Padding(
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.existing == null ? 'New Schedule' : 'Edit Schedule',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: ListView(
              children: [
                Wrap(
                  spacing: 8,
                  children: [
                    for (final k in ScheduleKind.values)
                      ChoiceChip(
                        label: Text(wideScheduleKindLabel(k)),
                        selected: _kind == k,
                        onSelected: (_) => setState(() {
                          _kind = k;
                          _catAccountUuid = null;
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(labelText: 'Schedule Name'),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _amountCtrl,
                        decoration: InputDecoration(
                          labelText: 'Amount (${spec.code})',
                          prefixText: '${spec.symbol} ',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await widePickDate(context, _nextRunDate);
                        if (picked != null) {
                          setState(() => _nextRunDate = picked);
                        }
                      },
                      icon: const Icon(Icons.calendar_today_rounded, size: 15),
                      label: Text(_nextRunDate),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: cadences.any((c) => c.uuid == _cadenceUuid)
                      ? _cadenceUuid
                      : null,
                  decoration: const InputDecoration(labelText: 'Cadence'),
                  items: [
                    for (final c in cadences)
                      DropdownMenuItem(value: c.uuid, child: Text(c.name)),
                  ],
                  onChanged: (v) => setState(() => _cadenceUuid = v),
                ),
                if (_kind == ScheduleKind.installment) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _cyclesCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Remaining Cycles',
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<String?>(
                          initialValue: _providerUuid,
                          decoration: const InputDecoration(
                            labelText: 'Provider (no dummy account)',
                          ),
                          items: [
                            const DropdownMenuItem<String?>(
                              value: null,
                              child: Text('None'),
                            ),
                            for (final p in providers)
                              DropdownMenuItem<String?>(
                                value: p.uuid,
                                child: Text(p.name),
                              ),
                          ],
                          onChanged: (v) => setState(() => _providerUuid = v),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String?>(
                        isExpanded: true,
                        initialValue: cats.any((a) => a.uuid == _catAccountUuid)
                            ? _catAccountUuid
                            : null,
                        decoration: InputDecoration(
                          labelText: _kind == ScheduleKind.income
                              ? 'Income Account'
                              : 'Expense Category',
                        ),
                        items: [
                          for (final a in cats)
                            DropdownMenuItem<String?>(
                              value: a.uuid,
                              child: Text(a.name),
                            ),
                        ],
                        onChanged: (v) => setState(() => _catAccountUuid = v),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<String?>(
                        isExpanded: true,
                        initialValue:
                            liquid.any((a) => a.uuid == _paymentAccountUuid)
                                ? _paymentAccountUuid
                                : null,
                        decoration: const InputDecoration(
                          labelText: 'Default Account',
                        ),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('Choose later'),
                          ),
                          for (final a in liquid)
                            DropdownMenuItem<String?>(
                              value: a.uuid,
                              child: Text(a.name),
                            ),
                        ],
                        onChanged: (v) =>
                            setState(() => _paymentAccountUuid = v),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String?>(
                  initialValue: _merchantUuid,
                  decoration: const InputDecoration(labelText: 'Merchant'),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('None'),
                    ),
                    for (final m in merchants)
                      DropdownMenuItem<String?>(
                        value: m.uuid,
                        child: Text(m.name),
                      ),
                  ],
                  onChanged: (v) => setState(() => _merchantUuid = v),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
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
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (widget.existing != null) ...[
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                  ),
                  onPressed: () async {
                    await ref
                        .read(scheduleRepositoryProvider)
                        .softDelete(widget.existing!.uuid);
                    if (context.mounted) Navigator.pop(context);
                  },
                  child: const Text('Archive'),
                ),
                const Spacer(),
              ],
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              const SizedBox(width: 10),
              FilledButton(
                onPressed: () async {
                  final name = _nameCtrl.text.trim();
                  final minor = wideParseMinor(_amountCtrl.text, spec);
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
                    expenseOrIncomeAccountUuid: _catAccountUuid,
                    paymentOrDepositAccountUuid: _paymentAccountUuid,
                    tagUuids: _tagUuids.toList(),
                    memo: name,
                  );
                  await ref.read(scheduleRepositoryProvider).upsert(
                        LedgerSchedule(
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
                        ),
                      );
                  if (context.mounted) Navigator.pop(context);
                },
                child: const Text('Save Schedule'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
