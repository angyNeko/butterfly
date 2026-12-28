// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:flutter/material.dart';

import 'daily_budget_day_theme.dart';
import 'hyper_glass.dart';

const List<String> _kShortWeekdays = [
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];

const List<String> _kShortMonths = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String _formatDayLabel(DateTime dt) =>
    '${_kShortWeekdays[dt.weekday - 1]}, ${_kShortMonths[dt.month - 1]} ${dt.day}, ${dt.year}';

String _formatShortDayLabel(DateTime dt) =>
    '${_kShortWeekdays[dt.weekday - 1]}, ${_kShortMonths[dt.month - 1]} ${dt.day}';

/// Result returned by [showDailyBudgetDayEditSheet].
class DailyBudgetDayEditResult {
  /// When true, clears the single-day override so this day reverts to the
  /// active template without altering other days or templates.
  final bool resetToTemplate;

  /// New budget amount in minor units when [resetToTemplate] is false.
  final int? budgetMinor;

  /// Optional short user note for this day's override.
  final String? notes;

  const DailyBudgetDayEditResult._({
    required this.resetToTemplate,
    this.budgetMinor,
    this.notes,
  });

  const DailyBudgetDayEditResult.save({
    required int budgetMinor,
    String? notes,
  }) : this._(
          resetToTemplate: false,
          budgetMinor: budgetMinor,
          notes: notes,
        );

  const DailyBudgetDayEditResult.reset() : this._(resetToTemplate: true);
}

/// Subtle pill indicating whether a day's budget is explicitly locked/custom
/// (`Custom` / `Locked`) or derived from the active template (`Template`).
///
/// When [showWhenTemplate] is false, renders nothing unless [record] has
/// `isExplicitOverride == true`.
class DailyBudgetSourcePill extends StatelessWidget {
  final DailyBudgetDay? record;
  final bool showWhenTemplate;

  const DailyBudgetSourcePill({
    super.key,
    required this.record,
    this.showWhenTemplate = false,
  });

  @override
  Widget build(BuildContext context) {
    final isOverride = record?.isExplicitOverride ?? false;
    if (!isOverride && !showWhenTemplate) {
      return const SizedBox.shrink();
    }
    final dt = DailyBudgetDayTheme.of(context);

    final String label;
    final IconData icon;
    if (isOverride) {
      switch (record!.budgetSource) {
        case DailyBudgetSource.manualOverride:
          label = 'Custom';
          icon = Icons.tune_rounded;
        case DailyBudgetSource.acceptedSuggestion:
        case DailyBudgetSource.keptUserLimit:
          label = 'Locked';
          icon = Icons.lock_outline_rounded;
        case DailyBudgetSource.template:
        case DailyBudgetSource.migrated:
        case null:
          label = 'Template';
          icon = Icons.auto_awesome_outlined;
      }
    } else {
      label = 'Template';
      icon = Icons.auto_awesome_outlined;
    }

    final bg =
        isOverride ? dt.customPillBackground : dt.templatePillBackground;
    final fg =
        isOverride ? dt.customPillForeground : dt.templatePillForeground;
    final border = isOverride ? dt.customPillBorder : dt.templatePillBorder;

    return Container(
      padding: dt.pillPadding,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(dt.pillRadius),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: fg),
          SizedBox(width: dt.inlineGap * 0.6),
          Text(label, style: dt.pillTextStyle.copyWith(color: fg)),
        ],
      ),
    );
  }
}

/// Theme-styled **Projected vs. Actual** variance strip for Daily & Weekly
/// reports. Cleanly omits itself (`SizedBox.shrink()`) whenever
/// [projectedSpendMinor] is `null`.
class ProjectedVsActualVarianceBadge extends StatelessWidget {
  final int actualMinor;
  final int? projectedSpendMinor;
  final int? projectedEndingCashMinor;
  final CurrencySpec spec;
  final bool isFuture;
  final bool compact;

  const ProjectedVsActualVarianceBadge({
    super.key,
    required this.actualMinor,
    required this.projectedSpendMinor,
    this.projectedEndingCashMinor,
    required this.spec,
    this.isFuture = false,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final proj = projectedSpendMinor;
    if (proj == null) return const SizedBox.shrink();

    final dt = DailyBudgetDayTheme.of(context);
    final fmt = compact
        ? DailyBudgetDayTheme.formatCompact
        : DailyBudgetDayTheme.formatMinor;

    if (isFuture) {
      return Wrap(
        spacing: dt.inlineGap,
        runSpacing: dt.inlineGap * 0.5,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Container(
            padding: dt.pillPadding,
            decoration: BoxDecoration(
              color: dt.neutralProjectionBackground,
              borderRadius: BorderRadius.circular(dt.pillRadius),
              border: Border.all(color: dt.neutralProjectionBorder),
            ),
            child: Text(
              'Proj ${fmt(proj, spec)}',
              style: dt.varianceTextStyle
                  .copyWith(color: dt.neutralProjectionForeground),
            ),
          ),
          if (projectedEndingCashMinor != null)
            Text(
              'Est. cash ${DailyBudgetDayTheme.formatCompact(projectedEndingCashMinor!, spec)}',
              style: dt.projectedMetaStyle,
            ),
        ],
      );
    }

    final variance = actualMinor - proj;
    final isOver = variance > 0;
    final bg =
        isOver ? dt.overProjectionBackground : dt.underProjectionBackground;
    final fg =
        isOver ? dt.overProjectionForeground : dt.underProjectionForeground;
    final border =
        isOver ? dt.overProjectionBorder : dt.underProjectionBorder;

    final String varianceLabel;
    if (variance == 0) {
      varianceLabel = 'On proj';
    } else if (isOver) {
      varianceLabel = '+${fmt(variance, spec)} vs proj';
    } else {
      varianceLabel = '-${fmt(-variance, spec)} vs proj';
    }

    return Wrap(
      spacing: dt.inlineGap,
      runSpacing: dt.inlineGap * 0.5,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Container(
          padding: dt.pillPadding,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(dt.pillRadius),
            border: Border.all(color: border),
          ),
          child: Text(
            varianceLabel,
            style: dt.varianceTextStyle.copyWith(color: fg),
          ),
        ),
        Text(
          'Proj ${fmt(proj, spec)}',
          style: dt.projectedMetaStyle,
        ),
        if (projectedEndingCashMinor != null)
          Text(
            '· Proj cash ${DailyBudgetDayTheme.formatCompact(projectedEndingCashMinor!, spec)}',
            style: dt.projectedMetaStyle,
          ),
      ],
    );
  }
}

/// Compact themed action bar displayed inside Daily Report hero cards,
/// combining [DailyBudgetSourcePill], an "Edit day's budget" trigger, and
/// [ProjectedVsActualVarianceBadge] (omitted cleanly when no snapshot exists).
class DailyBudgetDayActionBar extends StatelessWidget {
  final DailyBudgetDay? record;
  final int actualMinor;
  final int? projectedSpendMinor;
  final int? projectedEndingCashMinor;
  final CurrencySpec spec;
  final bool isFuture;
  final VoidCallback? onEditBudget;

  const DailyBudgetDayActionBar({
    super.key,
    required this.record,
    required this.actualMinor,
    required this.projectedSpendMinor,
    this.projectedEndingCashMinor,
    required this.spec,
    this.isFuture = false,
    this.onEditBudget,
  });

  @override
  Widget build(BuildContext context) {
    final dt = DailyBudgetDayTheme.of(context);
    final hasProjection = projectedSpendMinor != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: dt.inlineGap,
          runSpacing: dt.inlineGap,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            DailyBudgetSourcePill(record: record, showWhenTemplate: true),
            if (onEditBudget != null)
              InkWell(
                onTap: onEditBudget,
                borderRadius: BorderRadius.circular(dt.pillRadius),
                child: Container(
                  padding: dt.pillPadding,
                  decoration: BoxDecoration(
                    color: dt.editActionBackground,
                    borderRadius: BorderRadius.circular(dt.pillRadius),
                    border: Border.all(color: dt.editActionBorder),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.edit_outlined,
                        size: 12,
                        color: dt.editActionForeground,
                      ),
                      SizedBox(width: dt.inlineGap * 0.6),
                      Text(
                        "Edit day's budget",
                        style: dt.editActionTextStyle,
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        if (hasProjection) ...[
          SizedBox(height: dt.inlineGap + 2),
          ProjectedVsActualVarianceBadge(
            actualMinor: actualMinor,
            projectedSpendMinor: projectedSpendMinor,
            projectedEndingCashMinor: projectedEndingCashMinor,
            spec: spec,
            isFuture: isFuture,
          ),
        ],
      ],
    );
  }
}

/// Day-by-day budget, actual spend, and Projected vs. Actual breakdown card
/// shared by both Compact and Wide Weekly Report screens.
class WeeklyDayBudgetBreakdownCard extends StatelessWidget {
  final List<ReportDayPoint> days;
  final Map<String, DailyBudgetDay> dailyBudgetDays;
  final int Function(String isoDate) resolveDayBudgetMinor;
  final CurrencySpec spec;
  final void Function(ReportDayPoint day, DailyBudgetDay? record)?
      onEditDayBudget;
  final ValueChanged<DateTime>? onSelectDay;

  const WeeklyDayBudgetBreakdownCard({
    super.key,
    required this.days,
    required this.dailyBudgetDays,
    required this.resolveDayBudgetMinor,
    required this.spec,
    this.onEditDayBudget,
    this.onSelectDay,
  });

  @override
  Widget build(BuildContext context) {
    final dt = DailyBudgetDayTheme.of(context);

    return HyperGlassCard(
      padding: dt.cardPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < days.length; i++) ...[
            if (i > 0) Divider(height: 1, color: dt.rowDividerColor),
            _WeeklyBudgetDayRow(
              day: days[i],
              record: dailyBudgetDays[days[i].isoDate],
              budgetMinor: resolveDayBudgetMinor(days[i].isoDate),
              spec: spec,
              onEdit: onEditDayBudget == null
                  ? null
                  : () => onEditDayBudget!(
                        days[i],
                        dailyBudgetDays[days[i].isoDate],
                      ),
              onTap: onSelectDay == null
                  ? null
                  : () => onSelectDay!(days[i].date),
            ),
          ],
        ],
      ),
    );
  }
}

class _WeeklyBudgetDayRow extends StatelessWidget {
  final ReportDayPoint day;
  final DailyBudgetDay? record;
  final int budgetMinor;
  final CurrencySpec spec;
  final VoidCallback? onEdit;
  final VoidCallback? onTap;

  const _WeeklyBudgetDayRow({
    required this.day,
    required this.record,
    required this.budgetMinor,
    required this.spec,
    this.onEdit,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final dt = DailyBudgetDayTheme.of(context);
    final isOverBudget =
        !day.isFuture && day.actualDiscretionaryMinor > budgetMinor;
    final actualMinor = day.actualDiscretionaryMinor;

    return InkWell(
      onTap: onTap ?? onEdit,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: dt.rowPadding,
        decoration: day.isToday
            ? BoxDecoration(
                color: dt.activeRowBackground,
                borderRadius: BorderRadius.circular(12),
              )
            : null,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: dt.inlineGap,
                    runSpacing: dt.inlineGap * 0.5,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        _formatShortDayLabel(day.date) +
                            (day.isToday ? ' · Today' : ''),
                        style: dt.dayTitleStyle,
                      ),
                      DailyBudgetSourcePill(record: record),
                    ],
                  ),
                  SizedBox(height: dt.inlineGap * 0.5),
                  Text(
                    day.isFuture
                        ? 'Budget ${DailyBudgetDayTheme.formatMinor(budgetMinor, spec)}'
                        : '${DailyBudgetDayTheme.formatMinor(actualMinor, spec)} spent of ${DailyBudgetDayTheme.formatMinor(budgetMinor, spec)} budget',
                    style: dt.daySubtitleStyle.copyWith(
                      color: isOverBudget ? dt.overProjectionForeground : null,
                    ),
                  ),
                  if (day.snapshottedProjectedSpendMinor != null) ...[
                    SizedBox(height: dt.inlineGap),
                    ProjectedVsActualVarianceBadge(
                      actualMinor: actualMinor,
                      projectedSpendMinor: day.snapshottedProjectedSpendMinor,
                      projectedEndingCashMinor:
                          day.snapshottedProjectedEndingCashMinor,
                      spec: spec,
                      isFuture: day.isFuture,
                      compact: true,
                    ),
                  ],
                ],
              ),
            ),
            if (onEdit != null) ...[
              SizedBox(width: dt.inlineGap),
              IconButton(
                tooltip: "Edit day's budget",
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  Icons.edit_outlined,
                  size: 18,
                  color: dt.editActionForeground,
                ),
                onPressed: onEdit,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Modal bottom sheet for editing a single day's budget or resetting it back
/// to the active template without affecting any other day.
Future<DailyBudgetDayEditResult?> showDailyBudgetDayEditSheet(
  BuildContext context, {
  required DateTime date,
  required int currentBudgetMinor,
  required int templateBudgetMinor,
  required CurrencySpec spec,
  DailyBudgetDay? existingRecord,
}) {
  return showModalBottomSheet<DailyBudgetDayEditResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: false,
    builder: (ctx) => _DailyBudgetDayEditSheet(
      date: date,
      currentBudgetMinor: currentBudgetMinor,
      templateBudgetMinor: templateBudgetMinor,
      spec: spec,
      existingRecord: existingRecord,
    ),
  );
}

class _DailyBudgetDayEditSheet extends StatefulWidget {
  final DateTime date;
  final int currentBudgetMinor;
  final int templateBudgetMinor;
  final CurrencySpec spec;
  final DailyBudgetDay? existingRecord;

  const _DailyBudgetDayEditSheet({
    required this.date,
    required this.currentBudgetMinor,
    required this.templateBudgetMinor,
    required this.spec,
    this.existingRecord,
  });

  @override
  State<_DailyBudgetDayEditSheet> createState() =>
      _DailyBudgetDayEditSheetState();
}

class _DailyBudgetDayEditSheetState extends State<_DailyBudgetDayEditSheet> {
  late final TextEditingController _amountCtrl;
  late final TextEditingController _notesCtrl;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final major = widget.currentBudgetMinor / widget.spec.minorUnitFactor;
    final formatted = widget.spec.decimalDigits == 0 ||
            major == major.roundToDouble()
        ? major.round().toString()
        : major.toStringAsFixed(widget.spec.decimalDigits);
    _amountCtrl = TextEditingController(text: formatted);
    _notesCtrl = TextEditingController(text: widget.existingRecord?.notes ?? '');
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final parsed = Money.tryParse(_amountCtrl.text.trim(), widget.spec);
    if (parsed == null || parsed.minor < 0) {
      setState(() => _errorText = 'Enter a valid non-negative amount.');
      return;
    }
    final notes = _notesCtrl.text.trim();
    Navigator.of(context).pop(
      DailyBudgetDayEditResult.save(
        budgetMinor: parsed.minor,
        notes: notes.isEmpty ? null : notes,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dt = DailyBudgetDayTheme.of(context);
    final isOverride = widget.existingRecord?.isExplicitOverride ?? false;
    final viewInsets = MediaQuery.viewInsetsOf(context);

    return Padding(
      padding: EdgeInsets.only(bottom: viewInsets.bottom),
      child: SingleChildScrollView(
        padding: dt.sheetPadding,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: dt.sheetHandleColor,
                  borderRadius: BorderRadius.circular(dt.pillRadius),
                ),
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text("Edit day's budget", style: dt.sheetTitleStyle),
                      SizedBox(height: dt.inlineGap * 0.5),
                      Text(
                        '${_formatDayLabel(widget.date)} · Template ${DailyBudgetDayTheme.formatMinor(widget.templateBudgetMinor, widget.spec)}',
                        style: dt.sheetSubtitleStyle,
                      ),
                    ],
                  ),
                ),
                DailyBudgetSourcePill(
                  record: widget.existingRecord,
                  showWhenTemplate: true,
                ),
              ],
            ),
            SizedBox(height: dt.sectionGap),
            TextField(
              controller: _amountCtrl,
              autofocus: true,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: 'Budget for this day (${widget.spec.code})',
                prefixText: '${widget.spec.symbol} ',
                errorText: _errorText,
              ),
              onSubmitted: (_) => _submit(),
            ),
            SizedBox(height: dt.rowGap),
            TextField(
              controller: _notesCtrl,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Note (optional)',
                hintText: 'e.g. Dinner out, travel day, silent day',
              ),
              onSubmitted: (_) => _submit(),
            ),
            SizedBox(height: dt.rowGap),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: dt.noteHintBackground,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'Only adjusts ${_formatShortDayLabel(widget.date)}. Other days and your weekday templates stay unchanged.',
                style: dt.sheetSubtitleStyle
                    .copyWith(color: dt.noteHintForeground),
              ),
            ),
            SizedBox(height: dt.sectionGap + 2),
            Row(
              children: [
                if (isOverride)
                  TextButton.icon(
                    onPressed: () => Navigator.of(context).pop(
                      const DailyBudgetDayEditResult.reset(),
                    ),
                    icon: const Icon(Icons.restart_alt_rounded, size: 18),
                    label: Text(
                      'Reset to template',
                      style: dt.resetActionTextStyle,
                    ),
                  ),
                const Spacer(),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
                SizedBox(width: dt.inlineGap),
                FilledButton(
                  onPressed: _submit,
                  child: const Text('Save'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
