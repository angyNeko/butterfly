// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import '../models/enums.dart';
import '../models/ledger_models.dart';
import '../models/payslip_models.dart';
import '../utils/uuid_v7.dart';

/// Exact 2025/2026 Philippine employee-share statutory contribution calculator.
///
/// Formulas:
/// - **SSS (RA 11199 2025+ schedule)**: 5% Employee Share on Monthly Salary
///   Credit (MSC) in ₱500 steps from ₱5,000 minimum to ₱35,000 maximum
///   (bracket boundaries at `MSC - ₱250` to `MSC + ₱249.99`).
/// - **PhilHealth (2025/2026)**: 2.5% Employee Share (half of 5% total) on
///   monthly basic pay clamped between ₱10,000 floor and ₱100,000 ceiling.
/// - **Pag-IBIG / HDMF (2024–2026)**: 2% Employee Share capped at ₱10,000
///   fund salary (`₱200.00` max), or 1% for monthly basic ≤ ₱1,500.
abstract final class PhStatutoryCalculator {
  static const int _sssMinMscMinor = 500000; // ₱5,000.00
  static const int _sssMaxMscMinor = 3500000; // ₱35,000.00
  static const int _sssStepMinor = 50000; // ₱500.00
  static const int _sssHalfStepMinor = 25000; // ₱250.00

  static const int _phicFloorMinor = 1000000; // ₱10,000.00
  static const int _phicCeilingMinor = 10000000; // ₱100,000.00

  static const int _hdmfLowThresholdMinor = 150000; // ₱1,500.00
  static const int _hdmfCapBaseMinor = 1000000; // ₱10,000.00

  /// Calculates full monthly employee-share SSS, PhilHealth, and Pag-IBIG
  /// contributions from [monthlyBasicMinor] (in centavos).
  static PhStatutoryBreakdown calculateMonthly(int monthlyBasicMinor) {
    if (monthlyBasicMinor <= 0) {
      return const PhStatutoryBreakdown(
        monthlyBasicMinor: 0,
        sssMscMinor: 0,
        sssEmployeeMinor: 0,
        philHealthEmployeeMinor: 0,
        pagIbigEmployeeMinor: 0,
      );
    }

    // 1. SSS MSC bracket & 5% employee share
    final rawSteps = (monthlyBasicMinor + _sssHalfStepMinor) ~/ _sssStepMinor;
    final mscMinor =
        (rawSteps * _sssStepMinor).clamp(_sssMinMscMinor, _sssMaxMscMinor);
    final sssEmployee = (mscMinor * 5) ~/ 100;

    // 2. PhilHealth 2.5% employee share (rounded to nearest centavo)
    final phicBase =
        monthlyBasicMinor.clamp(_phicFloorMinor, _phicCeilingMinor);
    final philHealthEmployee = ((phicBase * 25) + 500) ~/ 1000;

    // 3. Pag-IBIG / HDMF 2% capped at ₱10,000 fund salary (₱200.00 max)
    final int pagIbigEmployee;
    if (monthlyBasicMinor <= _hdmfLowThresholdMinor) {
      pagIbigEmployee = ((monthlyBasicMinor * 1) + 50) ~/ 100;
    } else {
      final hdmfBase = monthlyBasicMinor > _hdmfCapBaseMinor
          ? _hdmfCapBaseMinor
          : monthlyBasicMinor;
      pagIbigEmployee = ((hdmfBase * 2) + 50) ~/ 100;
    }

    return PhStatutoryBreakdown(
      monthlyBasicMinor: monthlyBasicMinor,
      sssMscMinor: mscMinor,
      sssEmployeeMinor: sssEmployee,
      philHealthEmployeeMinor: philHealthEmployee,
      pagIbigEmployeeMinor: pagIbigEmployee,
    );
  }

  /// Calculates statutory amounts for a single cutoff, respecting
  /// [StatutorySchedule] (full monthly on 1st or 2nd cutoff, or 50/50 split).
  static PhStatutoryBreakdown calculateForCutoff({
    required int monthlyBasicMinor,
    required StatutorySchedule schedule,
    required int cutoffHalf,
  }) {
    if (!schedule.appliesToCutoff(cutoffHalf)) {
      return PhStatutoryBreakdown(
        monthlyBasicMinor: monthlyBasicMinor,
        sssMscMinor: 0,
        sssEmployeeMinor: 0,
        philHealthEmployeeMinor: 0,
        pagIbigEmployeeMinor: 0,
      );
    }
    final monthly = calculateMonthly(monthlyBasicMinor);
    if (schedule != StatutorySchedule.splitBothCutoffs) {
      return monthly;
    }
    // 50/50 split: 1st half rounds down, 2nd half absorbs any 1-centavo oddity
    int half(int total) =>
        cutoffHalf == 1 ? total ~/ 2 : total - (total ~/ 2);
    return PhStatutoryBreakdown(
      monthlyBasicMinor: monthlyBasicMinor,
      sssMscMinor: monthly.sssMscMinor,
      sssEmployeeMinor: half(monthly.sssEmployeeMinor),
      philHealthEmployeeMinor: half(monthly.philHealthEmployeeMinor),
      pagIbigEmployeeMinor: half(monthly.pagIbigEmployeeMinor),
    );
  }
}

/// Pure-Dart calculator for Philippine payslip totals, line sub-splitting,
/// double-entry account mapping, and annual YTD analytics.
abstract final class PayslipCalculator {
  static const List<String> _shortMonths = [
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

  /// Computes category totals and net pay from [lines].
  static PayslipTotals summarizeLines(List<PayslipLineItem> lines) {
    var taxable = 0;
    var nonTaxable = 0;
    var wtax = 0;
    var statutory = 0;
    var otherDed = 0;
    var unbalancedSplits = false;

    for (final line in lines) {
      if (!line.isSubSplitBalanced) {
        unbalancedSplits = true;
      }
      switch (line.category) {
        case PayslipLineCategory.earningTaxable:
          taxable += line.amountMinor;
        case PayslipLineCategory.earningNonTaxable:
          nonTaxable += line.amountMinor;
        case PayslipLineCategory.deductionTax:
          wtax += line.amountMinor;
        case PayslipLineCategory.deductionStatutory:
          statutory += line.amountMinor;
        case PayslipLineCategory.deductionOther:
          otherDed += line.amountMinor;
      }
    }

    return PayslipTotals(
      taxableEarningsMinor: taxable,
      nonTaxableEarningsMinor: nonTaxable,
      withholdingTaxMinor: wtax,
      statutoryDeductionsMinor: statutory,
      otherDeductionsMinor: otherDed,
      hasUnbalancedSubSplits: unbalancedSplits,
    );
  }

  /// Converts granular [lines] (including optional [PayslipSubSplit] account
  /// overrides) into clean per-account maps for `LedgerRepository.postPayslip`.
  ///
  /// Lines with `amountMinor == 0` are omitted. When a line has [subSplits],
  /// each sub-split uses its own `accountUuid` if set, otherwise falls back to
  /// the parent line's `accountUuid`, and finally to the category fallback.
  static ({
    Map<String, int> incomeByAccountUuid,
    Map<String, int> deductionsByAccountUuid,
  }) buildLedgerAccountMaps({
    required List<PayslipLineItem> lines,
    required String fallbackTaxableIncomeAccountUuid,
    required String fallbackNonTaxableIncomeAccountUuid,
    required String fallbackTaxAccountUuid,
    required String fallbackStatutoryAccountUuid,
    required String fallbackOtherDeductionAccountUuid,
  }) {
    final income = <String, int>{};
    final deductions = <String, int>{};

    String resolveAccount(
      PayslipLineCategory category,
      String? preferred,
      String? parentAccount,
    ) {
      if (preferred != null && preferred.isNotEmpty) return preferred;
      if (parentAccount != null && parentAccount.isNotEmpty) {
        return parentAccount;
      }
      return switch (category) {
        PayslipLineCategory.earningTaxable => fallbackTaxableIncomeAccountUuid,
        PayslipLineCategory.earningNonTaxable =>
          fallbackNonTaxableIncomeAccountUuid,
        PayslipLineCategory.deductionTax => fallbackTaxAccountUuid,
        PayslipLineCategory.deductionStatutory => fallbackStatutoryAccountUuid,
        PayslipLineCategory.deductionOther => fallbackOtherDeductionAccountUuid,
      };
    }

    for (final line in lines) {
      if (line.amountMinor == 0) continue;
      final target = line.category.isEarning ? income : deductions;

      if (line.hasSubSplits) {
        for (final split in line.subSplits) {
          if (split.amountMinor == 0) continue;
          final accUuid = resolveAccount(
            line.category,
            split.accountUuid,
            line.accountUuid,
          );
          target[accUuid] = (target[accUuid] ?? 0) + split.amountMinor;
        }
      } else {
        final accUuid = resolveAccount(line.category, line.accountUuid, null);
        target[accUuid] = (target[accUuid] ?? 0) + line.amountMinor;
      }
    }

    income.removeWhere((_, v) => v == 0);
    deductions.removeWhere((_, v) => v == 0);

    return (
      incomeByAccountUuid: income,
      deductionsByAccountUuid: deductions,
    );
  }

  /// Summarizes all payslips for [year] and [currencyCode], expanding
  /// user-defined sub-splits so lumped lines (e.g. Transpo + Meal or compiled
  /// SSS/PHIC/HDMF) are reported with true itemization.
  static PayslipYearSummary summarizeYear(
    List<PayslipRecord> records, {
    required int year,
    required String currencyCode,
  }) {
    final targetCcy = currencyCode.toUpperCase();
    final yearRecords = records
        .where(
          (r) =>
              r.paydayYear == year &&
              r.currencyCode.toUpperCase() == targetCcy,
        )
        .toList()
      ..sort((a, b) => b.paydayDate.compareTo(a.paydayDate));

    var completedCount = 0;
    var pendingCount = 0;
    var pendingNetMinor = 0;
    var taxable = 0;
    var nonTaxable = 0;
    var wtax = 0;
    var statutory = 0;
    var otherDed = 0;
    var totalNet = 0;

    int? latestEmpGross;
    int? latestEmpTax;
    String? latestEmpDate;

    final earningBuckets = <String, _MutableBucket>{};
    final deductionBuckets = <String, _MutableBucket>{};

    void addBucket(
      Map<String, _MutableBucket> map, {
      required String label,
      required PayslipLineCategory category,
      required int amountMinor,
      required bool isFromSubSplit,
      required bool isCompiled,
    }) {
      if (amountMinor == 0) return;
      final normalizedLabel = label.trim().isEmpty ? category.displayName : label.trim();
      final key = '${category.dbValue}::${normalizedLabel.toLowerCase()}';
      final existing = map[key];
      if (existing == null) {
        map[key] = _MutableBucket(
          label: normalizedLabel,
          category: category,
          totalMinor: amountMinor,
          occurrenceCount: 1,
          isFromSubSplit: isFromSubSplit,
          isCompiled: isCompiled,
        );
      } else {
        existing.totalMinor += amountMinor;
        existing.occurrenceCount += 1;
        existing.isFromSubSplit = existing.isFromSubSplit || isFromSubSplit;
        existing.isCompiled = existing.isCompiled || isCompiled;
      }
    }

    for (final rec in yearRecords) {
      totalNet += rec.netPayMinor;
      if (rec.isPending) {
        pendingCount++;
        pendingNetMinor += rec.netPayMinor;
        continue;
      }
      completedCount++;

      if (latestEmpDate == null &&
          (rec.employerGrossYtdMinor != null ||
              rec.employerTaxWithheldYtdMinor != null)) {
        latestEmpGross = rec.employerGrossYtdMinor;
        latestEmpTax = rec.employerTaxWithheldYtdMinor;
        latestEmpDate = rec.paydayDate;
      }

      final totals = summarizeLines(rec.lines);
      taxable += totals.taxableEarningsMinor;
      nonTaxable += totals.nonTaxableEarningsMinor;
      wtax += totals.withholdingTaxMinor;
      statutory += totals.statutoryDeductionsMinor;
      otherDed += totals.otherDeductionsMinor;

      for (final line in rec.lines) {
        final targetMap =
            line.category.isEarning ? earningBuckets : deductionBuckets;
        if (line.hasSubSplits) {
          for (final split in line.subSplits) {
            addBucket(
              targetMap,
              label: split.label,
              category: line.category,
              amountMinor: split.amountMinor,
              isFromSubSplit: true,
              isCompiled: false,
            );
          }
        } else {
          addBucket(
            targetMap,
            label: line.label,
            category: line.category,
            amountMinor: line.amountMinor,
            isFromSubSplit: false,
            isCompiled: line.isLumped,
          );
        }
      }
    }

    List<PayslipItemizedBucket> finishBuckets(
      Map<String, _MutableBucket> map,
    ) {
      final list = map.values
          .map(
            (b) => PayslipItemizedBucket(
              label: b.label,
              category: b.category,
              totalMinor: b.totalMinor,
              occurrenceCount: b.occurrenceCount,
              isFromSubSplit: b.isFromSubSplit,
              isCompiled: b.isCompiled,
            ),
          )
          .toList()
        ..sort((a, b) => b.totalMinor.compareTo(a.totalMinor));
      return list;
    }

    return PayslipYearSummary(
      year: year,
      currencyCode: targetCcy,
      completedCount: completedCount,
      pendingCount: pendingCount,
      pendingNetMinor: pendingNetMinor,
      taxableEarningsMinor: taxable,
      nonTaxableEarningsMinor: nonTaxable,
      withholdingTaxMinor: wtax,
      statutoryDeductionsMinor: statutory,
      otherDeductionsMinor: otherDed,
      totalNetPayMinor: totalNet,
      latestEmployerGrossYtdMinor: latestEmpGross,
      latestEmployerTaxWithheldYtdMinor: latestEmpTax,
      latestEmployerYtdDate: latestEmpDate,
      itemizedEarnings: finishBuckets(earningBuckets),
      itemizedDeductions: finishBuckets(deductionBuckets),
    );
  }

  /// Suggests a Philippine semi-monthly pay period label from [isoDate]
  /// (e.g. `2026-11-25` -> `'Nov 2nd Half'`, `2026-11-10` -> `'Nov 1st Half'`).
  static String suggestPeriodLabel(String isoDate) {
    final dt = DateTime.tryParse(isoDate);
    if (dt == null) return '';
    final mon = _shortMonths[dt.month - 1];
    final half = dt.day <= 15 ? '1st Half' : '2nd Half';
    return '$mon $half ${dt.year}';
  }

  /// Clones [source] lines with fresh UUIDs for rapid recurring entry.
  static List<PayslipLineItem> cloneLinesForNewPayslip(
    List<PayslipLineItem> source, {
    bool zeroAmounts = false,
  }) {
    return source
        .map(
          (l) => PayslipLineItem(
            id: newUuidV7(),
            label: l.label,
            category: l.category,
            amountMinor: zeroAmounts ? 0 : l.amountMinor,
            accountUuid: l.accountUuid,
            isLumped: l.isLumped,
            subSplits: l.subSplits
                .map(
                  (s) => PayslipSubSplit(
                    id: newUuidV7(),
                    label: s.label,
                    amountMinor: zeroAmounts ? 0 : s.amountMinor,
                    accountUuid: s.accountUuid,
                  ),
                )
                .toList(growable: false),
          ),
        )
        .toList(growable: false);
  }

  /// Default Philippine payslip template covering basic pay, overtime,
  /// allowances (supporting Transpo+Meal splitting), withholding tax, and
  /// compiled statutory contributions (SSS/PHIC/HDMF).
  static List<PayslipLineItem> defaultPhTemplate({
    required String? grossSalaryAccountUuid,
    required String? allowancesAccountUuid,
    required String? withholdingTaxAccountUuid,
    required String? compiledStatutoryAccountUuid,
  }) {
    return [
      PayslipLineItem(
        id: newUuidV7(),
        label: 'Basic pay',
        category: PayslipLineCategory.earningTaxable,
        amountMinor: 0,
        accountUuid: grossSalaryAccountUuid,
      ),
      PayslipLineItem(
        id: newUuidV7(),
        label: 'Overtime pay',
        category: PayslipLineCategory.earningTaxable,
        amountMinor: 0,
        accountUuid: grossSalaryAccountUuid,
      ),
      PayslipLineItem(
        id: newUuidV7(),
        label: 'Transportation allowance',
        category: PayslipLineCategory.earningNonTaxable,
        amountMinor: 0,
        accountUuid: allowancesAccountUuid,
      ),
      PayslipLineItem(
        id: newUuidV7(),
        label: 'Communication allowance',
        category: PayslipLineCategory.earningNonTaxable,
        amountMinor: 0,
        accountUuid: allowancesAccountUuid,
      ),
      PayslipLineItem(
        id: newUuidV7(),
        label: 'Withholding Tax',
        category: PayslipLineCategory.deductionTax,
        amountMinor: 0,
        accountUuid: withholdingTaxAccountUuid,
      ),
      PayslipLineItem(
        id: newUuidV7(),
        label: 'SSS, PHIC & HDMF Contributions',
        category: PayslipLineCategory.deductionStatutory,
        amountMinor: 0,
        accountUuid: compiledStatutoryAccountUuid,
        isLumped: true,
      ),
    ];
  }

  // =========================================================================
  // Saved Payroll Profile Automation (Cutoff Auto-Fill, Split Rules, Solve)
  // =========================================================================

  /// Detects whether [isoDate] belongs to the 1st (`1`) or 2nd (`2`)
  /// semi-monthly cutoff based on [firstPaydayDay] and [secondPaydayDay].
  static int detectCutoffHalf(
    String isoDate, {
    int firstPaydayDay = 10,
    int secondPaydayDay = 25,
  }) {
    final dt = DateTime.tryParse(isoDate);
    if (dt == null) return 2;
    final low = firstPaydayDay < secondPaydayDay
        ? firstPaydayDay
        : secondPaydayDay;
    final high = firstPaydayDay < secondPaydayDay
        ? secondPaydayDay
        : firstPaydayDay;
    final midpoint = (low + high) / 2.0;
    return dt.day <= midpoint ? 1 : 2;
  }

  /// Applies [profile]'s Transportation + Meal split rule to [totalMinor].
  /// Returns an empty list if [TranspoMealSplitMode.none] or [totalMinor] ≤ 0.
  static List<PayslipSubSplit> applyTranspoMealSplit(
    int totalMinor,
    PayrollProfile profile, {
    String? primaryAccountUuid,
    String? secondaryAccountUuid,
  }) {
    if (totalMinor <= 0 ||
        profile.transpoMealSplitMode == TranspoMealSplitMode.none) {
      return const [];
    }
    final primaryLabel = profile.transpoMealPrimaryLabel.trim().isEmpty
        ? 'Transportation Allowance'
        : profile.transpoMealPrimaryLabel.trim();
    final secondaryLabel = profile.transpoMealSecondaryLabel.trim().isEmpty
        ? 'Meal Allowance'
        : profile.transpoMealSecondaryLabel.trim();

    int primaryAmt;
    int secondaryAmt;
    switch (profile.transpoMealSplitMode) {
      case TranspoMealSplitMode.none:
        return const [];
      case TranspoMealSplitMode.fixedPrimaryRemainderSecondary:
        primaryAmt = profile.transpoMealFixedMinor.clamp(0, totalMinor);
        secondaryAmt = totalMinor - primaryAmt;
      case TranspoMealSplitMode.fixedSecondaryRemainderPrimary:
        secondaryAmt = profile.transpoMealFixedMinor.clamp(0, totalMinor);
        primaryAmt = totalMinor - secondaryAmt;
      case TranspoMealSplitMode.percentageSplit:
        final pct = profile.transpoMealPrimaryPct.clamp(0, 100);
        primaryAmt = ((totalMinor * pct) + 50) ~/ 100;
        secondaryAmt = totalMinor - primaryAmt;
    }

    return [
      if (primaryAmt > 0)
        PayslipSubSplit(
          id: newUuidV7(),
          label: primaryLabel,
          amountMinor: primaryAmt,
          accountUuid: primaryAccountUuid,
        ),
      if (secondaryAmt > 0)
        PayslipSubSplit(
          id: newUuidV7(),
          label: secondaryLabel,
          amountMinor: secondaryAmt,
          accountUuid: secondaryAccountUuid,
        ),
    ];
  }

  /// Builds exact SSS, PhilHealth, and Pag-IBIG sub-splits for a compiled
  /// statutory deduction amount [compiledAmountMinor] using [monthlyBasicMinor].
  ///
  /// When the computed PH breakdown matches [compiledAmountMinor] exactly (or
  /// matches 50/50 split), returns the exact agency amounts. If the printed
  /// total differs slightly (e.g. employer adjustment or Pag-IBIG MP2), adds
  /// an `Other Statutory Adjustment` remainder so sub-splits stay balanced.
  static List<PayslipSubSplit> buildStatutorySubSplits({
    required int compiledAmountMinor,
    required int monthlyBasicMinor,
    StatutorySchedule schedule = StatutorySchedule.secondCutoffOnly,
    int cutoffHalf = 2,
    String? sssAccountUuid,
    String? philHealthAccountUuid,
    String? pagIbigAccountUuid,
    String? fallbackAccountUuid,
  }) {
    if (compiledAmountMinor <= 0 || monthlyBasicMinor <= 0) return const [];
    var breakdown = PhStatutoryCalculator.calculateForCutoff(
      monthlyBasicMinor: monthlyBasicMinor,
      schedule: schedule,
      cutoffHalf: cutoffHalf,
    );
    // If schedule says 0 for this cutoff but the user actually entered a
    // statutory amount on this slip, fall back to full monthly breakdown.
    if (breakdown.totalMinor == 0) {
      breakdown = PhStatutoryCalculator.calculateMonthly(monthlyBasicMinor);
    }
    if (breakdown.totalMinor == 0) return const [];

    if (breakdown.totalMinor == compiledAmountMinor) {
      return [
        if (breakdown.sssEmployeeMinor > 0)
          PayslipSubSplit(
            id: newUuidV7(),
            label: 'SSS Contribution',
            amountMinor: breakdown.sssEmployeeMinor,
            accountUuid: sssAccountUuid ?? fallbackAccountUuid,
          ),
        if (breakdown.philHealthEmployeeMinor > 0)
          PayslipSubSplit(
            id: newUuidV7(),
            label: 'PhilHealth Contribution',
            amountMinor: breakdown.philHealthEmployeeMinor,
            accountUuid: philHealthAccountUuid ?? fallbackAccountUuid,
          ),
        if (breakdown.pagIbigEmployeeMinor > 0)
          PayslipSubSplit(
            id: newUuidV7(),
            label: 'Pag-IBIG / HDMF',
            amountMinor: breakdown.pagIbigEmployeeMinor,
            accountUuid: pagIbigAccountUuid ?? fallbackAccountUuid,
          ),
      ];
    }

    // If compiled amount exceeds computed total, keep exact statutory agencies
    // and place surplus in an explicit adjustment sub-split (e.g. extra HDMF).
    if (compiledAmountMinor > breakdown.totalMinor) {
      final extra = compiledAmountMinor - breakdown.totalMinor;
      return [
        PayslipSubSplit(
          id: newUuidV7(),
          label: 'SSS Contribution',
          amountMinor: breakdown.sssEmployeeMinor,
          accountUuid: sssAccountUuid ?? fallbackAccountUuid,
        ),
        PayslipSubSplit(
          id: newUuidV7(),
          label: 'PhilHealth Contribution',
          amountMinor: breakdown.philHealthEmployeeMinor,
          accountUuid: philHealthAccountUuid ?? fallbackAccountUuid,
        ),
        PayslipSubSplit(
          id: newUuidV7(),
          label: 'Pag-IBIG / HDMF',
          amountMinor: breakdown.pagIbigEmployeeMinor,
          accountUuid: pagIbigAccountUuid ?? fallbackAccountUuid,
        ),
        PayslipSubSplit(
          id: newUuidV7(),
          label: 'Other Statutory Adjustment',
          amountMinor: extra,
          accountUuid: fallbackAccountUuid,
        ),
      ];
    }

    // Compiled amount is smaller than full monthly total (e.g. prorated).
    // Allocate proportionally while guaranteeing exact sum == compiledAmountMinor.
    final sss =
        (compiledAmountMinor * breakdown.sssEmployeeMinor) ~/ breakdown.totalMinor;
    final phic = (compiledAmountMinor * breakdown.philHealthEmployeeMinor) ~/
        breakdown.totalMinor;
    final hdmf = compiledAmountMinor - sss - phic;
    return [
      if (sss > 0)
        PayslipSubSplit(
          id: newUuidV7(),
          label: 'SSS Contribution',
          amountMinor: sss,
          accountUuid: sssAccountUuid ?? fallbackAccountUuid,
        ),
      if (phic > 0)
        PayslipSubSplit(
          id: newUuidV7(),
          label: 'PhilHealth Contribution',
          amountMinor: phic,
          accountUuid: philHealthAccountUuid ?? fallbackAccountUuid,
        ),
      if (hdmf > 0)
        PayslipSubSplit(
          id: newUuidV7(),
          label: 'Pag-IBIG / HDMF',
          amountMinor: hdmf,
          accountUuid: pagIbigAccountUuid ?? fallbackAccountUuid,
        ),
    ];
  }

  /// Generates pre-filled payslip lines from [profile] for [paydayDate],
  /// automatically applying 1st/2nd cutoff schedules, quarterly allowances,
  /// PH statutory calculation & un-compilation, and Transpo/Meal split rules.
  static List<PayslipLineItem> buildLinesFromProfile({
    required PayrollProfile profile,
    required String paydayDate,
    required String? grossSalaryAccountUuid,
    required String? allowancesAccountUuid,
    required String? withholdingTaxAccountUuid,
    required String? compiledStatutoryAccountUuid,
    String? sssAccountUuid,
    String? philHealthAccountUuid,
    String? pagIbigAccountUuid,
  }) {
    final dt = DateTime.tryParse(paydayDate) ?? DateTime.now();
    final cutoffHalf = detectCutoffHalf(
      paydayDate,
      firstPaydayDay: profile.firstPaydayDay,
      secondPaydayDay: profile.secondPaydayDay,
    );

    final lines = <PayslipLineItem>[
      PayslipLineItem(
        id: newUuidV7(),
        label: 'Basic pay',
        category: PayslipLineCategory.earningTaxable,
        amountMinor: profile.basicPayPerCutoffMinor,
        accountUuid: grossSalaryAccountUuid,
      ),
    ];

    if (!profile.overtimeOnSecondCutoff || cutoffHalf == 2) {
      lines.add(
        PayslipLineItem(
          id: newUuidV7(),
          label: 'Overtime pay',
          category: PayslipLineCategory.earningTaxable,
          amountMinor: 0,
          accountUuid: grossSalaryAccountUuid,
        ),
      );
    }

    for (final allow in profile.allowances) {
      if (!allow.schedule.appliesTo(cutoffHalf: cutoffHalf, month: dt.month)) {
        continue;
      }
      final accUuid = allow.accountUuid ?? allowancesAccountUuid;
      final subSplits = allow.isTranspoMealLumped
          ? applyTranspoMealSplit(
              allow.amountMinor,
              profile,
              primaryAccountUuid: accUuid,
              secondaryAccountUuid: accUuid,
            )
          : const <PayslipSubSplit>[];
      lines.add(
        PayslipLineItem(
          id: newUuidV7(),
          label: allow.label,
          category: allow.category,
          amountMinor: allow.amountMinor,
          accountUuid: accUuid,
          isLumped: allow.isTranspoMealLumped,
          subSplits: subSplits,
        ),
      );
    }

    lines.add(
      PayslipLineItem(
        id: newUuidV7(),
        label: 'Withholding Tax',
        category: PayslipLineCategory.deductionTax,
        amountMinor: profile.standardWithholdingTaxMinor,
        accountUuid: withholdingTaxAccountUuid,
      ),
    );

    if (profile.statutorySchedule.appliesToCutoff(cutoffHalf)) {
      final int statAmount;
      if (profile.autoCalcPhStatutory) {
        statAmount = PhStatutoryCalculator.calculateForCutoff(
          monthlyBasicMinor: profile.monthlyBasicPayMinor,
          schedule: profile.statutorySchedule,
          cutoffHalf: cutoffHalf,
        ).totalMinor;
      } else {
        statAmount = profile.customStatutoryMinor ?? 0;
      }

      final statSplits = (profile.autoUncompileStatutory && statAmount > 0)
          ? buildStatutorySubSplits(
              compiledAmountMinor: statAmount,
              monthlyBasicMinor: profile.monthlyBasicPayMinor,
              schedule: profile.statutorySchedule,
              cutoffHalf: cutoffHalf,
              sssAccountUuid: sssAccountUuid,
              philHealthAccountUuid: philHealthAccountUuid,
              pagIbigAccountUuid: pagIbigAccountUuid,
              fallbackAccountUuid: compiledStatutoryAccountUuid,
            )
          : const <PayslipSubSplit>[];

      lines.add(
        PayslipLineItem(
          id: newUuidV7(),
          label: 'SSS, PHIC & HDMF Contributions',
          category: PayslipLineCategory.deductionStatutory,
          amountMinor: statAmount,
          accountUuid: compiledStatutoryAccountUuid,
          isLumped: true,
          subSplits: statSplits,
        ),
      );
    }

    return lines;
  }

  /// Given current [lines] and a known deposited net amount [targetNetMinor],
  /// computes the exact replacement amount for the line at [targetIndex] that
  /// makes `computedNet == targetNetMinor`.
  ///
  /// Returns `null` if [targetIndex] is out of bounds, already balanced, or
  /// the solved amount would be negative.
  static int? computeAutoSolveLineAmount({
    required List<PayslipLineItem> lines,
    required int targetIndex,
    required int targetNetMinor,
  }) {
    if (targetIndex < 0 || targetIndex >= lines.length || targetNetMinor <= 0) {
      return null;
    }
    final totals = summarizeLines(lines);
    final diff = targetNetMinor - totals.computedNetMinor;
    if (diff == 0) return null;

    final target = lines[targetIndex];
    final solved = target.category.isEarning
        ? target.amountMinor + diff
        : target.amountMinor - diff;
    if (solved < 0) return null;
    return solved;
  }

  /// Summarizes 13th Month Pay & Bonuses for [year] against the Philippine
  /// TRAIN Law ₱90,000.00 tax-exempt ceiling.
  static Bir13thMonthSummary summarize13thMonthCap(
    List<PayslipRecord> records, {
    required int year,
    int exemptCapMinor = Bir13thMonthSummary.defaultExemptCapMinor,
  }) {
    var usedMinor = 0;
    var bonusEntries = 0;
    final bonusPattern = RegExp(
      r'13th|bonus|christmas|mid[\s-]?year|incentive|productivity',
      caseSensitive: false,
    );

    for (final rec in records) {
      if (!rec.isCompleted || rec.paydayYear != year) continue;
      var matchedThisSlip = false;
      for (final line in rec.lines) {
        if (!line.category.isEarning || line.amountMinor <= 0) continue;
        if (line.hasSubSplits) {
          for (final s in line.subSplits) {
            if (s.amountMinor > 0 && bonusPattern.hasMatch(s.label)) {
              usedMinor += s.amountMinor;
              matchedThisSlip = true;
            }
          }
        } else if (bonusPattern.hasMatch(line.label)) {
          usedMinor += line.amountMinor;
          matchedThisSlip = true;
        }
      }
      if (matchedThisSlip) bonusEntries++;
    }

    return Bir13thMonthSummary(
      year: year,
      exemptCapMinor: exemptCapMinor,
      usedMinor: usedMinor,
      bonusEntryCount: bonusEntries,
    );
  }

  /// Compares the saved [profile] against edited payslip [lines] to detect
  /// base pay raises, permanent withholding tax changes, or recurring fixed
  /// allowance changes.
  static PayrollProfileChangeSuggestion? detectProfileChanges({
    required PayrollProfile profile,
    required List<PayslipLineItem> lines,
    required String paydayDate,
  }) {
    final dt = DateTime.tryParse(paydayDate);
    final cutoffHalf = detectCutoffHalf(
      paydayDate,
      firstPaydayDay: profile.firstPaydayDay,
      secondPaydayDay: profile.secondPaydayDay,
    );

    int? newBasic;
    PhStatutoryBreakdown? newStat;
    final basicLine = lines
        .where(
          (l) =>
              l.category == PayslipLineCategory.earningTaxable &&
              l.amountMinor > 0 &&
              l.label.toLowerCase().contains('basic'),
        )
        .firstOrNull;
    if (basicLine != null &&
        basicLine.amountMinor != profile.basicPayPerCutoffMinor) {
      newBasic = basicLine.amountMinor;
      if (profile.autoCalcPhStatutory) {
        newStat = PhStatutoryCalculator.calculateMonthly(newBasic * 2);
      }
    }

    int? newWtax;
    final wtaxLine = lines
        .where(
          (l) =>
              l.category == PayslipLineCategory.deductionTax &&
              l.amountMinor > 0,
        )
        .firstOrNull;
    if (wtaxLine != null &&
        wtaxLine.amountMinor != profile.standardWithholdingTaxMinor) {
      newWtax = wtaxLine.amountMinor;
    }

    // A withholding tax spike in Nov/Dec with unchanged basic pay is typically
    // year-end tax annualization rather than a permanent tax bracket shift.
    final isLikelyYearEndTax = newWtax != null &&
        newBasic == null &&
        dt != null &&
        (dt.month == 11 || dt.month == 12);

    // Check fixed non-lumped allowances (e.g. Communication, Rice)
    final updatedAllowances = <PayrollAllowanceTemplate>[];
    for (final tmpl in profile.allowances) {
      if (tmpl.isTranspoMealLumped) continue; // Variable per cutoff
      if (dt != null &&
          !tmpl.schedule.appliesTo(cutoffHalf: cutoffHalf, month: dt.month)) {
        continue;
      }
      final match = lines
          .where(
            (l) =>
                l.category.isEarning &&
                l.amountMinor > 0 &&
                l.label.trim().toLowerCase() ==
                    tmpl.label.trim().toLowerCase(),
          )
          .firstOrNull;
      if (match != null && match.amountMinor != tmpl.amountMinor) {
        updatedAllowances.add(tmpl.copyWith(amountMinor: match.amountMinor));
      }
    }

    final suggestion = PayrollProfileChangeSuggestion(
      currentProfile: profile,
      newBasicPayPerCutoffMinor: newBasic,
      newPhStatutory: newStat,
      newWithholdingTaxMinor: newWtax,
      isLikelyYearEndTaxAdjustment: isLikelyYearEndTax,
      updatedAllowances: updatedAllowances,
    );
    return suggestion.hasAnyChange ? suggestion : null;
  }

  /// Checks whether a captured bank/wallet [event] looks like an incoming
  /// salary credit matching [profile]'s paydays and expected deposit account /
  /// net range.
  static PaydayAlertMatch? matchPaydayAlert({
    required StagedEvent event,
    required PayrollProfile profile,
    String? suggestedWalletUuid,
    bool isLikelyIncome = false,
    List<PayslipRecord> existingPayslips = const [],
  }) {
    if (!profile.paydayAlertMatchingEnabled) return null;
    if (event.status != StagedEventStatus.pending) return null;
    final amountMinor = event.parsedAmountMinor;
    if (amountMinor == null || amountMinor <= 0) return null;

    final ccy = (event.parsedCurrency ?? 'PHP').toUpperCase();
    if (ccy != profile.currencyCode.toUpperCase()) return null;

    final text = '${event.rawTitle} ${event.rawBody}'.toLowerCase();
    final creditKeyword = RegExp(
      r'payroll|salary|credited|received|deposit|incoming|transfer from|instapay|pesonet|credit memo',
    ).hasMatch(text);
    final debitKeyword = RegExp(
      r'paid to|purchase|spent|debited|withdrew|withdrawal|sent to|payment to',
    ).hasMatch(text);
    if (!isLikelyIncome && (!creditKeyword || debitKeyword)) return null;

    // Must be at least 55% of base pay per cutoff to filter out small transfers
    final minThreshold = (profile.basicPayPerCutoffMinor * 55) ~/ 100;
    if (minThreshold > 0 && amountMinor < minThreshold) return null;

    // If profile specifies a deposit account and alert resolved a different
    // account, require explicit payroll/salary keyword to still match.
    final accountMismatch = profile.depositAccountUuid != null &&
        suggestedWalletUuid != null &&
        suggestedWalletUuid != profile.depositAccountUuid;
    if (accountMismatch && !RegExp(r'payroll|salary').hasMatch(text)) {
      return null;
    }

    // Check payday date proximity (±4 calendar days around 1st or 2nd payday)
    final dt = DateTime.fromMillisecondsSinceEpoch(event.receivedAt).toLocal();
    int dayDistance(int targetDay) {
      final lastDayOfMonth = DateTime(dt.year, dt.month + 1, 0).day;
      final clamped = targetDay.clamp(1, lastDayOfMonth);
      final targetDate = DateTime(dt.year, dt.month, clamped);
      return dt.difference(targetDate).inDays.abs();
    }

    final d1 = dayDistance(profile.firstPaydayDay);
    final d2 = dayDistance(profile.secondPaydayDay);
    final nearFirst = d1 <= 4;
    final nearSecond = d2 <= 4;
    if (!nearFirst && !nearSecond && !RegExp(r'payroll|salary').hasMatch(text)) {
      return null;
    }

    final cutoffHalf = d1 <= d2 ? 1 : 2;
    final isoDate =
        '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

    // Avoid suggesting if a payslip is already recorded within ±2 days
    final alreadyLogged = existingPayslips.any((p) {
      final pDt = DateTime.tryParse(p.paydayDate);
      if (pDt == null) return false;
      return pDt.difference(DateTime(dt.year, dt.month, dt.day)).inDays.abs() <=
          2;
    });
    if (alreadyLogged) return null;

    final paydayNum =
        cutoffHalf == 1 ? profile.firstPaydayDay : profile.secondPaydayDay;
    final suffix = switch (paydayNum % 10) {
      1 when paydayNum != 11 => 'st',
      2 when paydayNum != 12 => 'nd',
      3 when paydayNum != 13 => 'rd',
      _ => 'th',
    };

    return PaydayAlertMatch(
      profile: profile,
      cutoffHalf: cutoffHalf,
      paydayDate: isoDate,
      suggestedPeriodLabel: suggestPeriodLabel(isoDate),
      reason: 'Matches ${profile.employerName} · $paydayNum$suffix payday',
    );
  }
}

class _MutableBucket {
  final String label;
  final PayslipLineCategory category;
  int totalMinor;
  int occurrenceCount;
  bool isFromSubSplit;
  bool isCompiled;

  _MutableBucket({
    required this.label,
    required this.category,
    required this.totalMinor,
    required this.occurrenceCount,
    required this.isFromSubSplit,
    required this.isCompiled,
  });
}
