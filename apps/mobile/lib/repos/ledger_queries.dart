// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:convert';

import 'package:butterfly_core/core.dart';
import 'package:drift/drift.dart';

import '../db/app_db.dart';
import '../db/syncable.dart';
import 'daily_budget_repo.dart';
import 'entity_repos.dart';

/// Reactive SQL query engine deriving all balances, gauges, dues, tax rollups,
/// and hydrated activity feeds directly from `entries`, `postings`,
/// `reconciliations`, and `schedules`.
///
/// Zero cached balances exist anywhere in Butterfly.
class DriftLedgerQueries {
  final AppDatabase db;
  final int Function()? readBudgetResetHour;
  final DailySpendScope Function()? readDailySpendScope;

  const DriftLedgerQueries(
    this.db, {
    this.readBudgetResetHour,
    this.readDailySpendScope,
  });

  int get _effectiveResetHour => (readBudgetResetHour?.call() ?? 0).clamp(0, 23);

  DailySpendScope get _effectiveDailySpendScope =>
      readDailySpendScope?.call() ?? DailySpendScope.all;

  Stream<T> _watchTables<T>(
    Iterable<TableInfo<Table, dynamic>> tables,
    Future<T> Function() loader,
  ) {
    final trigger = db.tableUpdates(TableUpdateQuery.onAllTables(tables));
    late final StreamController<T> controller;
    StreamSubscription<Set<TableUpdate>>? sub;

    Future<void> emit() async {
      try {
        final data = await loader();
        if (!controller.isClosed) {
          controller.add(data);
        }
      } catch (error, stackTrace) {
        if (!controller.isClosed) {
          controller.addError(error, stackTrace);
        }
      }
    }

    controller = StreamController<T>(
      onListen: () {
        unawaited(emit());
        sub = trigger.listen((_) => unawaited(emit()));
      },
      onCancel: () async {
        await sub?.cancel();
      },
    );
    return controller.stream;
  }

  Future<String> _resolveCurrencyCode(String? currencyCode) async {
    if (currencyCode != null && currencyCode.isNotEmpty) {
      return currencyCode.toUpperCase();
    }
    final row = await (db.select(db.currencies)
          ..where((t) => t.isDefault.equals(true) & t.deletedAt.isNull())
          ..limit(1))
        .getSingleOrNull();
    return row?.code ?? 'PHP';
  }

  /// Derives normal balance for every account from posted & reversed entries.
  ///
  /// Both `status = 'posted'` and `status = 'void'` entries are summed together
  /// because every voided entry has an exact counter-entry (`reversed_entry_uuid`)
  /// that mathematically cancels it to `0`. Unposted `'draft'` entries are
  /// strictly excluded.
  Stream<List<AccountBalance>> watchAccountBalances({
    bool includeArchived = false,
  }) {
    final accountRepo = DriftAccountRepository(db);
    return _watchTables(
      [db.accounts, db.entries, db.postings],
      () async {
        final accountRows = await (db.select(db.accounts)
              ..where((t) {
                Expression<bool> pred = t.deletedAt.isNull();
                if (!includeArchived) {
                  pred = pred & t.archived.equals(false);
                }
                return pred;
              })
              ..orderBy([
                (t) => OrderingTerm.asc(t.sortOrder),
                (t) => OrderingTerm.asc(t.name),
              ]))
            .get();

        final balanceRows = await db.customSelect(
          '''
          SELECT p.account_uuid AS account_uuid,
                 COALESCE(SUM(
                   CASE
                     WHEN a.nature IN ('asset', 'expense')
                       THEN p.debit_minor - p.credit_minor
                     ELSE p.credit_minor - p.debit_minor
                   END
                 ), 0) AS balance_minor
          FROM postings p
          INNER JOIN entries e
            ON e.uuid = p.entry_uuid
           AND e.status IN ('posted', 'void')
           AND e.deleted_at IS NULL
          INNER JOIN accounts a
            ON a.uuid = p.account_uuid
          WHERE p.deleted_at IS NULL
            AND UPPER(p.currency_code) = UPPER(a.currency_code)
          GROUP BY p.account_uuid
          ''',
        ).get();

        final balanceByAccount = <String, int>{
          for (final r in balanceRows)
            r.read<String>('account_uuid'): r.read<int>('balance_minor'),
        };

        return accountRows
            .map(
              (row) => AccountBalance(
                account: accountRepo.fromRow(row),
                balanceMinor: balanceByAccount[row.uuid] ?? 0,
              ),
            )
            .toList(growable: false);
      },
    );
  }

  /// Derives discretionary daily spend for [range], excluding:
  /// - non-expense accounts (`SYS_AR`, wallets, income, etc.)
  /// - tax & statutory accounts (`tax_tag != 'none'`)
  /// - `SYS_ROUNDING`
  /// - any posting carrying a tag with `exclude_from_daily_gauge = 1`
  Stream<DailySpendSummary> watchDailySpend(
    DateRange range, {
    String? currencyCode,
    DailySpendScope scope = DailySpendScope.all,
  }) {
    return _watchTables(
      [db.entries, db.postings, db.postingTags, db.ledgerTags, db.accounts],
      () async {
        final targetCurrency = await _resolveCurrencyCode(currencyCode);

        final rows = await db.customSelect(
          '''
          SELECT e.date AS entry_date,
                 p.account_uuid AS account_uuid,
                 (p.debit_minor - p.credit_minor) AS net_minor,
                 CASE
                   WHEN EXISTS (
                     SELECT 1
                     FROM postings p2
                     INNER JOIN accounts a2 ON a2.uuid = p2.account_uuid
                     WHERE p2.entry_uuid = e.uuid
                       AND p2.deleted_at IS NULL
                       AND a2.nature = 'liability'
                       AND a2.is_system = 0
                       AND (
                         (p.debit_minor > p.credit_minor AND p2.credit_minor > 0)
                         OR (p.credit_minor > p.debit_minor AND p2.debit_minor > 0)
                       )
                   ) THEN 1
                   ELSE 0
                 END AS is_credit_spend,
                 (
                   SELECT ag2.name
                   FROM postings p2
                   INNER JOIN accounts a2 ON a2.uuid = p2.account_uuid
                   INNER JOIN account_groups ag2 ON ag2.uuid = a2.account_group_uuid
                   WHERE p2.entry_uuid = e.uuid
                     AND p2.deleted_at IS NULL
                     AND a2.nature = 'asset'
                     AND a2.is_system = 0
                     AND (
                       (p.debit_minor > p.credit_minor AND p2.credit_minor > 0)
                       OR (p.credit_minor > p.debit_minor AND p2.debit_minor > 0)
                     )
                   LIMIT 1
                 ) AS pay_asset_group_name
          FROM postings p
          INNER JOIN entries e
            ON e.uuid = p.entry_uuid
           AND e.status IN ('posted', 'void')
           AND e.deleted_at IS NULL
          INNER JOIN accounts a
            ON a.uuid = p.account_uuid
          WHERE p.deleted_at IS NULL
            AND p.currency_code = ?
            AND e.date >= ?
            AND e.date <= ?
            AND a.nature = 'expense'
            AND a.tax_tag = 'none'
            AND (a.code IS NULL OR a.code != ?)
            AND NOT EXISTS (
              SELECT 1
              FROM posting_tags pt
              INNER JOIN ledger_tags lt
                ON lt.uuid = pt.tag_uuid
              WHERE pt.posting_uuid = p.uuid
                AND lt.exclude_from_daily_gauge = 1
                AND lt.deleted_at IS NULL
            )
          ''',
          variables: [
            Variable.withString(targetCurrency),
            Variable.withString(range.startDate),
            Variable.withString(range.endDate),
            Variable.withString(SystemAccountCodes.roundingVariance),
          ],
        ).get();

        // Also sum principal repayments from liquid assets toward liabilities
        // (posted, non-voided, non-reversal) for the Home companion strip.
        final debtRows = await db.customSelect(
          '''
          SELECT COALESCE(SUM(p.debit_minor), 0) AS repaid_minor
          FROM postings p
          INNER JOIN entries e
            ON e.uuid = p.entry_uuid
           AND e.status = 'posted'
           AND e.reversed_entry_uuid IS NULL
           AND e.deleted_at IS NULL
          INNER JOIN accounts a
            ON a.uuid = p.account_uuid
          WHERE p.deleted_at IS NULL
            AND p.currency_code = ?
            AND e.date >= ?
            AND e.date <= ?
            AND a.nature = 'liability'
            AND a.is_system = 0
            AND p.debit_minor > 0
            AND EXISTS (
              SELECT 1
              FROM postings p2
              INNER JOIN accounts a2 ON a2.uuid = p2.account_uuid
              WHERE p2.entry_uuid = e.uuid
                AND p2.deleted_at IS NULL
                AND p2.currency_code = p.currency_code
                AND a2.nature = 'asset'
                AND a2.is_system = 0
                AND p2.credit_minor > 0
            )
          ''',
          variables: [
            Variable.withString(targetCurrency),
            Variable.withString(range.startDate),
            Variable.withString(range.endDate),
          ],
        ).getSingleOrNull();
        final debtPaymentsMinor = debtRows?.read<int>('repaid_minor') ?? 0;

        var total = 0;
        var creditSpendMinor = 0;
        var cashSpendMinor = 0;
        var eWalletSpendMinor = 0;
        var bankSpendMinor = 0;
        final byDate = <String, int>{};
        final byAccount = <String, int>{};

        for (final row in rows) {
          final date = row.read<String>('entry_date');
          final accUuid = row.read<String>('account_uuid');
          final net = row.read<int>('net_minor');
          final isCredit = row.read<int>('is_credit_spend') == 1;
          if (isCredit) {
            creditSpendMinor += net;
          } else {
            final groupName = row.readNullable<String>('pay_asset_group_name');
            if (groupName != null) {
              final bucket = AccountGroup(
                uuid: '',
                name: groupName,
                nature: AccountNature.asset,
              ).liquidMoneyBucket;
              switch (bucket) {
                case LiquidMoneyBucket.cash:
                  cashSpendMinor += net;
                case LiquidMoneyBucket.eWallet:
                  eWalletSpendMinor += net;
                case LiquidMoneyBucket.bank:
                  bankSpendMinor += net;
                case null:
                  break;
              }
            }
          }
          if (scope == DailySpendScope.liquidOnly && isCredit) {
            continue;
          }
          total += net;
          byDate[date] = (byDate[date] ?? 0) + net;
          byAccount[accUuid] = (byAccount[accUuid] ?? 0) + net;
        }

        byDate.removeWhere((_, v) => v == 0);
        byAccount.removeWhere((_, v) => v == 0);

        return DailySpendSummary(
          startDate: range.startDate,
          endDate: range.endDate,
          currencyCode: targetCurrency,
          totalMinor: total,
          byDateMinor: Map.unmodifiable(byDate),
          byAccountUuidMinor: Map.unmodifiable(byAccount),
          creditSpendMinor: creditSpendMinor > 0 ? creditSpendMinor : 0,
          cashSpendMinor: cashSpendMinor > 0 ? cashSpendMinor : 0,
          eWalletSpendMinor: eWalletSpendMinor > 0 ? eWalletSpendMinor : 0,
          bankSpendMinor: bankSpendMinor > 0 ? bankSpendMinor : 0,
          debtPaymentsMinor: debtPaymentsMinor > 0 ? debtPaymentsMinor : 0,
          scope: scope,
        );
      },
    );
  }

  /// Derives AR (`SYS_AR`) and AP (`SYS_AP`) totals per non-self person.
  Stream<List<PersonBalance>> watchPeopleBalances({String? currencyCode}) {
    final personRepo = DriftPersonRepository(db);
    return _watchTables(
      [db.people, db.entries, db.postings, db.accounts],
      () async {
        final targetCurrency = await _resolveCurrencyCode(currencyCode);

        final peopleRows = await (db.select(db.people)
              ..where(
                (t) =>
                    t.deletedAt.isNull() &
                    t.archived.equals(false) &
                    t.isSelf.equals(false),
              )
              ..orderBy([(t) => OrderingTerm.asc(t.name)]))
            .get();

        final aggRows = await db.customSelect(
          '''
          SELECT p.person_uuid AS person_uuid,
                 a.code AS account_code,
                 COALESCE(SUM(p.debit_minor - p.credit_minor), 0) AS dr_minus_cr
          FROM postings p
          INNER JOIN entries e
            ON e.uuid = p.entry_uuid
           AND e.status IN ('posted', 'void')
           AND e.deleted_at IS NULL
          INNER JOIN accounts a
            ON a.uuid = p.account_uuid
          WHERE p.deleted_at IS NULL
            AND p.person_uuid IS NOT NULL
            AND p.currency_code = ?
            AND a.code IN (?, ?)
          GROUP BY p.person_uuid, a.code
          ''',
          variables: [
            Variable.withString(targetCurrency),
            Variable.withString(SystemAccountCodes.accountsReceivable),
            Variable.withString(SystemAccountCodes.accountsPayable),
          ],
        ).get();

        final arByPerson = <String, int>{};
        final apByPerson = <String, int>{};
        for (final row in aggRows) {
          final personUuid = row.read<String>('person_uuid');
          final code = row.read<String>('account_code');
          final drMinusCr = row.read<int>('dr_minus_cr');
          if (code == SystemAccountCodes.accountsReceivable) {
            arByPerson[personUuid] = drMinusCr;
          } else if (code == SystemAccountCodes.accountsPayable) {
            apByPerson[personUuid] = -drMinusCr;
          }
        }

        return peopleRows
            .map(
              (p) => PersonBalance(
                person: personRepo.fromRow(p),
                currencyCode: targetCurrency,
                receivableMinor: arByPerson[p.uuid] ?? 0,
                payableMinor: apByPerson[p.uuid] ?? 0,
              ),
            )
            .toList(growable: false);
      },
    );
  }

  /// Lists open unreconciled AR debit postings and AP credit postings for
  /// [personUuid] in FIFO order (`date ASC`).
  Stream<List<OpenReceivablePosting>> watchOpenReceivablesForPerson(
    String personUuid,
  ) {
    return _watchTables(
      [db.entries, db.postings, db.reconciliations, db.accounts, db.merchants],
      () async {
        final rows = await db.customSelect(
          '''
          SELECT p.uuid AS posting_uuid,
                 e.uuid AS entry_uuid,
                 e.date AS entry_date,
                 e.memo AS memo,
                 m.name AS merchant_name,
                 p.person_uuid AS person_uuid,
                 p.account_uuid AS account_uuid,
                 a.code AS account_code,
                 p.debit_minor AS debit_minor,
                 p.credit_minor AS credit_minor,
                 p.currency_code AS currency_code,
                 p.due_date AS due_date,
                 COALESCE((
                   SELECT SUM(r.amount_minor)
                   FROM reconciliations r
                   WHERE r.deleted_at IS NULL
                     AND (
                       (a.code = ? AND r.debit_posting_uuid = p.uuid) OR
                       (a.code = ? AND r.credit_posting_uuid = p.uuid)
                     )
                 ), 0) AS reconciled_minor
          FROM postings p
          INNER JOIN entries e
            ON e.uuid = p.entry_uuid
           AND e.status = 'posted'
           AND e.reversed_entry_uuid IS NULL
           AND e.deleted_at IS NULL
          INNER JOIN accounts a
            ON a.uuid = p.account_uuid
          LEFT JOIN merchants m
            ON m.uuid = e.merchant_uuid
          WHERE p.deleted_at IS NULL
            AND p.person_uuid = ?
            AND (
              (a.code = ? AND p.debit_minor > 0) OR
              (a.code = ? AND p.credit_minor > 0)
            )
          ORDER BY e.date ASC, e.updated_at ASC, p.uuid ASC
          ''',
          variables: [
            Variable.withString(SystemAccountCodes.accountsReceivable),
            Variable.withString(SystemAccountCodes.accountsPayable),
            Variable.withString(personUuid),
            Variable.withString(SystemAccountCodes.accountsReceivable),
            Variable.withString(SystemAccountCodes.accountsPayable),
          ],
        ).get();

        final result = <OpenReceivablePosting>[];
        for (final row in rows) {
          final code = row.read<String>('account_code');
          final isAr = code == SystemAccountCodes.accountsReceivable;
          final original = isAr
              ? row.read<int>('debit_minor')
              : row.read<int>('credit_minor');
          final reconciled = row.read<int>('reconciled_minor');
          if (original - reconciled <= 0) continue;

          result.add(
            OpenReceivablePosting(
              postingUuid: row.read<String>('posting_uuid'),
              entryUuid: row.read<String>('entry_uuid'),
              entryDate: row.read<String>('entry_date'),
              memo: row.readNullable<String>('memo'),
              merchantName: row.readNullable<String>('merchant_name'),
              personUuid: row.read<String>('person_uuid'),
              accountUuid: row.read<String>('account_uuid'),
              isReceivable: isAr,
              originalMinor: original,
              reconciledMinor: reconciled,
              currencyCode: row.read<String>('currency_code'),
              dueDate: row.readNullable<String>('due_date'),
            ),
          );
        }
        return result;
      },
    );
  }

  /// Derives Philippine Tax & Statutory year-to-date rollup for [year].
  Stream<TaxYtdSummary> watchTaxYtd(int year, {String? currencyCode}) {
    return _watchTables(
      [db.entries, db.postings, db.accounts],
      () async {
        final targetCurrency = await _resolveCurrencyCode(currencyCode);
        final start = '$year-01-01';
        final end = '$year-12-31';

        final rows = await db.customSelect(
          '''
          SELECT a.tax_tag AS tax_tag,
                 COALESCE(SUM(p.debit_minor), 0) AS sum_debit,
                 COALESCE(SUM(p.credit_minor), 0) AS sum_credit
          FROM postings p
          INNER JOIN entries e
            ON e.uuid = p.entry_uuid
           AND e.status IN ('posted', 'void')
           AND e.deleted_at IS NULL
          INNER JOIN accounts a
            ON a.uuid = p.account_uuid
          WHERE p.deleted_at IS NULL
            AND p.currency_code = ?
            AND e.date >= ?
            AND e.date <= ?
            AND a.tax_tag != 'none'
          GROUP BY a.tax_tag
          ''',
          variables: [
            Variable.withString(targetCurrency),
            Variable.withString(start),
            Variable.withString(end),
          ],
        ).get();

        var taxableIncome = 0;
        var nonTaxableIncome = 0;
        var withholdingTax = 0;
        var statutory = 0;

        for (final row in rows) {
          final tag = TaxTag.fromDbValue(row.read<String>('tax_tag'));
          final dr = row.read<int>('sum_debit');
          final cr = row.read<int>('sum_credit');
          switch (tag) {
            case TaxTag.taxableIncome:
              taxableIncome += cr - dr;
            case TaxTag.nonTaxableIncome:
              nonTaxableIncome += cr - dr;
            case TaxTag.withholdingTax:
              withholdingTax += dr - cr;
            case TaxTag.statutory:
              statutory += dr - cr;
            case TaxTag.none:
              break;
          }
        }

        return TaxYtdSummary(
          year: year,
          currencyCode: targetCurrency,
          taxableIncomeMinor: taxableIncome,
          nonTaxableIncomeMinor: nonTaxableIncome,
          withholdingTaxMinor: withholdingTax,
          statutoryDeductionsMinor: statutory,
        );
      },
    );
  }

  /// Derives unified monthly dues for `(year, month)` from open dated postings
  /// plus active schedules projected into the target month.
  Stream<List<MonthlyDueItem>> watchMonthlyDues(int year, int month) {
    final monthStr = month.toString().padLeft(2, '0');
    final daysInMonth = DateTime(year, month + 1, 0).day;
    final monthStart = '$year-$monthStr-01';
    final monthEnd =
        '$year-$monthStr-${daysInMonth.toString().padLeft(2, '0')}';

    return _watchTables(
      [
        db.entries,
        db.postings,
        db.reconciliations,
        db.schedules,
        db.scheduleOccurrences,
        db.scheduleCadences,
        db.merchants,
        db.accounts,
      ],
      () async {
        final items = <MonthlyDueItem>[];

        // 1. Open dated postings falling inside [monthStart, monthEnd].
        final postingRows = await db.customSelect(
          '''
          SELECT p.uuid AS posting_uuid,
                 p.account_uuid AS account_uuid,
                 p.debit_minor AS debit_minor,
                 p.credit_minor AS credit_minor,
                 p.currency_code AS currency_code,
                 p.due_date AS due_date,
                 e.memo AS memo,
                 e.merchant_uuid AS merchant_uuid,
                 m.name AS merchant_name,
                 a.name AS account_name,
                 a.provider_uuid AS provider_uuid,
                 COALESCE((
                   SELECT SUM(r.amount_minor)
                   FROM reconciliations r
                   WHERE r.deleted_at IS NULL
                     AND (
                       (p.debit_minor > 0 AND r.debit_posting_uuid = p.uuid) OR
                       (p.credit_minor > 0 AND r.credit_posting_uuid = p.uuid)
                     )
                 ), 0) AS reconciled_minor
          FROM postings p
          INNER JOIN entries e
            ON e.uuid = p.entry_uuid
           AND e.status = 'posted'
           AND e.reversed_entry_uuid IS NULL
           AND e.deleted_at IS NULL
          INNER JOIN accounts a
            ON a.uuid = p.account_uuid
          LEFT JOIN merchants m
            ON m.uuid = e.merchant_uuid
          WHERE p.deleted_at IS NULL
            AND p.due_date IS NOT NULL
            AND p.due_date >= ?
            AND p.due_date <= ?
          ''',
          variables: [
            Variable.withString(monthStart),
            Variable.withString(monthEnd),
          ],
        ).get();

        for (final row in postingRows) {
          final original =
              row.read<int>('debit_minor') + row.read<int>('credit_minor');
          final reconciled = row.read<int>('reconciled_minor');
          final remaining = original - reconciled;
          final title = row.readNullable<String>('memo') ??
              row.readNullable<String>('merchant_name') ??
              row.read<String>('account_name');

          items.add(
            MonthlyDueItem(
              id: 'posting:${row.read<String>('posting_uuid')}',
              title: title,
              dueDate: row.read<String>('due_date'),
              amountMinor: remaining > 0 ? remaining : original,
              currencyCode: row.read<String>('currency_code'),
              source: MonthlyDueSource.posting,
              postingUuid: row.read<String>('posting_uuid'),
              providerUuid: row.readNullable<String>('provider_uuid'),
              merchantUuid: row.readNullable<String>('merchant_uuid'),
              accountUuid: row.read<String>('account_uuid'),
              isPaid: remaining <= 0,
            ),
          );
        }

        // 2a. Explicit child occurrences (`schedule_occurrences`) in [monthStart, monthEnd].
        final occRows = await db.customSelect(
          '''
          SELECT o.uuid AS occurrence_uuid,
                 o.schedule_uuid AS schedule_uuid,
                 o.sequence AS sequence,
                 o.due_date AS due_date,
                 o.amount_minor AS amount_minor,
                 o.currency_code AS currency_code,
                 o.status AS status,
                 o.linked_entry_uuid AS linked_entry_uuid,
                 o.memo AS occ_memo,
                 s.name AS schedule_name,
                 s.timing_mode AS timing_mode,
                 s.provider_uuid AS provider_uuid,
                 s.merchant_uuid AS merchant_uuid,
                 s.account_uuid AS account_uuid,
                 s.remaining_cycles AS remaining_cycles
          FROM schedule_occurrences o
          INNER JOIN schedules s
            ON s.uuid = o.schedule_uuid
           AND s.deleted_at IS NULL
          WHERE o.deleted_at IS NULL
            AND o.due_date >= ?
            AND o.due_date <= ?
            AND (s.active = 1 OR o.status = 'paid')
          ''',
          variables: [
            Variable.withString(monthStart),
            Variable.withString(monthEnd),
          ],
        ).get();

        final materializedDatesBySchedule = <String, Set<String>>{};
        for (final row in occRows) {
          final schedUuid = row.read<String>('schedule_uuid');
          final dueIso = row.read<String>('due_date');
          materializedDatesBySchedule
              .putIfAbsent(schedUuid, () => <String>{})
              .add(dueIso);

          final status = ScheduleOccurrenceStatus.fromDbValue(
            row.read<String>('status'),
          );
          final occUuid = row.read<String>('occurrence_uuid');
          final occMemo = row.readNullable<String>('occ_memo');
          final schedName = row.read<String>('schedule_name');
          items.add(
            MonthlyDueItem(
              id: 'occ:$occUuid',
              title: (occMemo != null && occMemo.trim().isNotEmpty)
                  ? occMemo.trim()
                  : schedName,
              dueDate: dueIso,
              amountMinor: row.read<int>('amount_minor'),
              currencyCode: row.read<String>('currency_code'),
              source: MonthlyDueSource.schedule,
              scheduleUuid: schedUuid,
              occurrenceUuid: occUuid,
              linkedEntryUuid: row.readNullable<String>('linked_entry_uuid'),
              sequence: row.read<int>('sequence'),
              timingMode: ScheduleTimingMode.fromDbValue(
                row.read<String>('timing_mode'),
              ),
              providerUuid: row.readNullable<String>('provider_uuid'),
              merchantUuid: row.readNullable<String>('merchant_uuid'),
              accountUuid: row.readNullable<String>('account_uuid'),
              isPaid: status == ScheduleOccurrenceStatus.paid,
              isSkipped: status == ScheduleOccurrenceStatus.skipped,
              remainingCycles: row.readNullable<int>('remaining_cycles'),
            ),
          );
        }

        // 2b. Active static schedules projected into [monthStart, monthEnd].
        final scheduleRows = await db.customSelect(
          '''
          SELECT s.uuid AS schedule_uuid,
                 s.name AS name,
                 s.next_run_date AS next_run_date,
                 s.remaining_cycles AS remaining_cycles,
                 s.template_json AS template_json,
                 s.provider_uuid AS provider_uuid,
                 s.merchant_uuid AS merchant_uuid,
                 s.account_uuid AS account_uuid,
                 c.interval_unit AS interval_unit,
                 c.interval_count AS interval_count,
                 c.day_of_month_spec AS day_of_month_spec
          FROM schedules s
          INNER JOIN schedule_cadences c
            ON c.uuid = s.cadence_uuid
          WHERE s.deleted_at IS NULL
            AND s.active = 1
            AND s.timing_mode = 'static'
          ''',
        ).get();

        // Pre-fetch recent paid occurrences for any static variable schedules
        // using rolling-average estimation.
        final parsedTemplates = <String, ScheduleTemplate>{};
        final rollingScheduleUuids = <String>[];
        for (final row in scheduleRows) {
          final schedUuid = row.read<String>('schedule_uuid');
          final tpl =
              ScheduleTemplate.fromJsonString(row.read<String>('template_json'));
          parsedTemplates[schedUuid] = tpl;
          if (tpl.isVariableAmount && tpl.useRollingAverage) {
            rollingScheduleUuids.add(schedUuid);
          }
        }

        final paidBySchedule = <String, List<ScheduleOccurrence>>{};
        if (rollingScheduleUuids.isNotEmpty) {
          final paidRows = await (db.select(db.scheduleOccurrences)
                ..where(
                  (t) =>
                      t.scheduleUuid.isIn(rollingScheduleUuids) &
                      t.status.equals(ScheduleOccurrenceStatus.paid.dbValue) &
                      t.deletedAt.isNull(),
                ))
              .get();
          for (final p in paidRows) {
            paidBySchedule.putIfAbsent(p.scheduleUuid, () => []).add(
                  ScheduleOccurrence(
                    uuid: p.uuid,
                    scheduleUuid: p.scheduleUuid,
                    sequence: p.sequence,
                    dueDate: p.dueDate,
                    amountMinor: p.amountMinor,
                    currencyCode: p.currencyCode,
                    status: ScheduleOccurrenceStatus.paid,
                    paidDate: p.paidDate,
                    linkedEntryUuid: p.linkedEntryUuid,
                    memo: p.memo,
                  ),
                );
          }
        }

        for (final row in scheduleRows) {
          final nextRun = _parseIsoDate(row.read<String>('next_run_date'));
          if (nextRun == null) continue;

          final unit =
              CadenceIntervalUnit.fromDbValue(row.read<String>('interval_unit'));
          final intervalCount = row.read<int>('interval_count');
          final daySpec = row.readNullable<String>('day_of_month_spec');
          final remainingCycles = row.readNullable<int>('remaining_cycles');

          final occurrences = _projectOccurrencesInMonth(
            anchor: nextRun,
            targetYear: year,
            targetMonth: month,
            unit: unit,
            intervalCount: intervalCount,
            dayOfMonthSpec: daySpec,
            remainingCycles: remainingCycles,
          );

          final schedUuid = row.read<String>('schedule_uuid');
          final tpl = parsedTemplates[schedUuid] ??
              ScheduleTemplate.fromJsonString(row.read<String>('template_json'));
          final resolved = resolveProjectedScheduleAmount(
            template: tpl,
            occurrences: paidBySchedule[schedUuid] ?? const [],
          );
          final materialized = materializedDatesBySchedule[schedUuid];

          for (var i = 0; i < occurrences.length; i++) {
            final iso = _formatIsoDate(occurrences[i]);
            if (materialized != null && materialized.contains(iso)) continue;
            items.add(
              MonthlyDueItem(
                id: 'schedule:$schedUuid:$iso',
                title: row.read<String>('name'),
                dueDate: iso,
                amountMinor: resolved.amountMinor,
                currencyCode: tpl.currencyCode,
                source: MonthlyDueSource.schedule,
                scheduleUuid: schedUuid,
                timingMode: ScheduleTimingMode.staticTiming,
                providerUuid: row.readNullable<String>('provider_uuid'),
                merchantUuid: row.readNullable<String>('merchant_uuid'),
                accountUuid: row.readNullable<String>('account_uuid'),
                isPaid: false,
                remainingCycles: remainingCycles,
                isVariableAmount: tpl.isVariableAmount,
                rollingAverageSampleCount: resolved.rollingAverageSampleCount,
              ),
            );
          }
        }

        items.sort((a, b) {
          final cmp = a.dueDate.compareTo(b.dueDate);
          if (cmp != 0) return cmp;
          return a.title.compareTo(b.title);
        });
        return items;
      },
    );
  }

  /// Hydrated reactive activity feed matching [filter].
  Stream<List<EntryWithDetails>> watchActivityFeed(ActivityFilter filter) {
    return _watchTables(
      [
        db.entries,
        db.postings,
        db.postingTags,
        db.receiptItems,
        db.receiptItemAssignees,
        db.attachments,
        db.merchants,
      ],
      () async {
        final whereClauses = <String>['e.deleted_at IS NULL'];
        final vars = <Variable<Object>>[];

        if (filter.includeVoid) {
          whereClauses.add("e.status IN ('posted', 'void')");
        } else {
          whereClauses.add(
            "e.status = 'posted' AND e.reversed_entry_uuid IS NULL",
          );
        }

        if (filter.kind != null) {
          whereClauses.add('e.kind = ?');
          vars.add(Variable.withString(filter.kind!.dbValue));
        }
        if (filter.startDate != null) {
          whereClauses.add('e.date >= ?');
          vars.add(Variable.withString(filter.startDate!));
        }
        if (filter.endDate != null) {
          whereClauses.add('e.date <= ?');
          vars.add(Variable.withString(filter.endDate!));
        }
        if (filter.accountUuid != null) {
          whereClauses.add(
            'EXISTS (SELECT 1 FROM postings p WHERE p.entry_uuid = e.uuid AND p.deleted_at IS NULL AND p.account_uuid = ?)',
          );
          vars.add(Variable.withString(filter.accountUuid!));
        }
        if (filter.personUuid != null) {
          whereClauses.add(
            'EXISTS (SELECT 1 FROM postings p WHERE p.entry_uuid = e.uuid AND p.deleted_at IS NULL AND p.person_uuid = ?)',
          );
          vars.add(Variable.withString(filter.personUuid!));
        }
        if (filter.tagUuid != null) {
          whereClauses.add(
            'EXISTS (SELECT 1 FROM postings p INNER JOIN posting_tags pt ON pt.posting_uuid = p.uuid WHERE p.entry_uuid = e.uuid AND p.deleted_at IS NULL AND pt.tag_uuid = ?)',
          );
          vars.add(Variable.withString(filter.tagUuid!));
        }
        if (filter.searchQuery != null &&
            filter.searchQuery!.trim().isNotEmpty) {
          final like = '%${filter.searchQuery!.trim().toLowerCase()}%';
          whereClauses.add(
            '(LOWER(COALESCE(e.memo, \'\')) LIKE ? OR LOWER(COALESCE(e.external_ref, \'\')) LIKE ? OR LOWER(COALESCE(m.name, \'\')) LIKE ?)',
          );
          vars.add(Variable.withString(like));
          vars.add(Variable.withString(like));
          vars.add(Variable.withString(like));
        }

        final limitClause =
            filter.limit != null ? ' LIMIT ${filter.limit}' : '';

        final entryRows = await db.customSelect(
          '''
          SELECT e.uuid
          FROM entries e
          LEFT JOIN merchants m ON m.uuid = e.merchant_uuid
          WHERE ${whereClauses.join(' AND ')}
          ORDER BY e.date DESC, e.updated_at DESC
          $limitClause
          ''',
          variables: vars,
        ).get();

        final uuids =
            entryRows.map((r) => r.read<String>('uuid')).toList(growable: false);
        return _hydrateEntries(uuids);
      },
    );
  }

  /// Reactive stream of a single hydrated journal entry.
  Stream<EntryWithDetails?> watchEntryDetails(String entryUuid) {
    return _watchTables(
      [
        db.entries,
        db.postings,
        db.postingTags,
        db.receiptItems,
        db.receiptItemAssignees,
        db.attachments,
        db.merchants,
      ],
      () async {
        final list = await _hydrateEntries([entryUuid]);
        return list.isEmpty ? null : list.first;
      },
    );
  }

  // -------------------------------------------------------------------------
  // Materialized Daily Rollup Cache (`daily_ledger_rollups` + `daily_rollup_meta`)
  // -------------------------------------------------------------------------

  static final Expando<Future<void>> _inFlightRollupSync = Expando();

  /// Marks the local `daily_ledger_rollups` cache for a full rebuild on the
  /// next report read (used after backup restores or schema-wide imports).
  Future<void> markDailyRollupsDirty() async {
    await db.into(db.dailyRollupMeta).insertOnConflictUpdate(
          DailyRollupMetaCompanion(
            id: const Value(1),
            needsFullRebuild: const Value(true),
            updatedAt: Value(nowEpochMs()),
          ),
        );
  }

  /// Refreshes a single calendar date inside the caller's active ledger
  /// transaction:
  /// - Always updates local-only `daily_projection_snapshots.actual_spend_minor`
  ///   for [isoDate] (whether past or today, honoring `DailySpendScope`, never
  ///   touching `daily_budget_days` or any other date).
  /// - When `isoDate <= completedThroughIso` (using [DailyBudgetDateKey]),
  ///   also refreshes `daily_ledger_rollups` for that date.
  Future<void> refreshDailyRollupDateInTx(
    String isoDate, {
    DateTime? nowOverride,
  }) async {
    final normalizedIso = DailyBudgetDateKey.normalizeIso(isoDate);
    if (normalizedIso.isEmpty) return;

    await DriftDailyBudgetRepository.refreshActualForDateInTx(
      db,
      isoDate: normalizedIso,
      scope: _effectiveDailySpendScope,
    );

    final now = nowOverride ?? DateTime.now();
    final yesterdayIso = DailyBudgetDateKey.completedThroughIso(
      now,
      resetHour: _effectiveResetHour,
    );
    if (normalizedIso.compareTo(yesterdayIso) > 0) return;

    final meta = await (db.select(db.dailyRollupMeta)
          ..where((t) => t.id.equals(1)))
        .getSingleOrNull();
    if (meta == null || meta.needsFullRebuild) return;
    if (meta.materializedThroughDate != null &&
        normalizedIso.compareTo(meta.materializedThroughDate!) > 0) {
      return;
    }

    await (db.delete(db.dailyLedgerRollups)
          ..where((t) => t.date.equals(normalizedIso)))
        .go();
    final rows = await _queryLiveRollupRows(
      startDate: normalizedIso,
      endDate: normalizedIso,
    );
    if (rows.isNotEmpty) {
      await db.batch((batch) {
        batch.insertAll(
          db.dailyLedgerRollups,
          rows,
          mode: InsertMode.insertOrReplace,
        );
      });
    }
    await db.into(db.dailyRollupMeta).insertOnConflictUpdate(
          DailyRollupMetaCompanion(
            id: const Value(1),
            materializedThroughDate: Value(meta.materializedThroughDate),
            needsFullRebuild: const Value(false),
            updatedAt: Value(nowEpochMs()),
          ),
        );
  }

  /// Ensures `daily_ledger_rollups` is materialized through `completedThrough`
  /// (`activeDate - 1 day`) and automatically detects any out-of-band mutations
  /// to `accounts`, `ledger_tags`, `entries`, or `postings`.
  Future<void> ensureDailyRollupsMaterialized({DateTime? nowOverride}) async {
    final existing = _inFlightRollupSync[db];
    if (existing != null) {
      await existing;
      return;
    }
    final future = _syncDailyRollupsInternal(nowOverride: nowOverride);
    _inFlightRollupSync[db] = future;
    try {
      await future;
    } finally {
      if (identical(_inFlightRollupSync[db], future)) {
        _inFlightRollupSync[db] = null;
      }
    }
  }

  Future<void> _syncDailyRollupsInternal({DateTime? nowOverride}) async {
    final now = nowOverride ?? DateTime.now();
    final yesterdayIso = DailyBudgetDateKey.completedThroughIso(
      now,
      resetHour: _effectiveResetHour,
    );

    await db.transaction(() async {
      final meta = await (db.select(db.dailyRollupMeta)
            ..where((t) => t.id.equals(1)))
          .getSingleOrNull();

      var needsFull = meta == null || meta.needsFullRebuild;
      final metaTs = meta?.updatedAt ?? 0;

      if (!needsFull) {
        // Safety net: if accounts or ledger_tags were edited (e.g., taxTag or
        // excludeFromDailyGauge toggled), or if a past entry/posting was modified
        // outside refreshDailyRollupDateInTx (e.g., V3 import or future sync),
        // trigger a clean rebuild.
        final freshnessRow = await db.customSelect(
          '''
          SELECT
            COALESCE((SELECT MAX(updated_at) FROM accounts), 0) AS acc_ts,
            COALESCE((SELECT MAX(updated_at) FROM ledger_tags), 0) AS tag_ts,
            COALESCE((
              SELECT MAX(e.updated_at)
              FROM entries e
              WHERE e.date <= ?
            ), 0) AS past_entry_ts,
            COALESCE((
              SELECT MAX(p.updated_at)
              FROM postings p
              INNER JOIN entries e ON e.uuid = p.entry_uuid
              WHERE e.date <= ?
            ), 0) AS past_posting_ts
          ''',
          variables: [
            Variable.withString(yesterdayIso),
            Variable.withString(yesterdayIso),
          ],
        ).getSingle();

        final accTs = freshnessRow.read<int>('acc_ts');
        final tagTs = freshnessRow.read<int>('tag_ts');
        final pastEntryTs = freshnessRow.read<int>('past_entry_ts');
        final pastPostingTs = freshnessRow.read<int>('past_posting_ts');

        if (accTs > metaTs ||
            tagTs > metaTs ||
            pastEntryTs > metaTs ||
            pastPostingTs > metaTs) {
          needsFull = true;
        }
      }

      if (needsFull) {
        await db.delete(db.dailyLedgerRollups).go();
        final rows = await _queryLiveRollupRows(endDate: yesterdayIso);
        if (rows.isNotEmpty) {
          await db.batch((batch) {
            batch.insertAll(
              db.dailyLedgerRollups,
              rows,
              mode: InsertMode.insertOrReplace,
            );
          });
        }
        await db.into(db.dailyRollupMeta).insertOnConflictUpdate(
              DailyRollupMetaCompanion(
                id: const Value(1),
                materializedThroughDate: Value(yesterdayIso),
                needsFullRebuild: const Value(false),
                updatedAt: Value(nowEpochMs()),
              ),
            );
        return;
      }

      final prevThrough = meta?.materializedThroughDate;
      if (prevThrough == null || prevThrough.compareTo(yesterdayIso) < 0) {
        String? gapStart;
        if (prevThrough != null) {
          final parsed = _parseIsoDate(prevThrough);
          if (parsed != null) {
            gapStart = _formatIsoDate(
              DateTime(parsed.year, parsed.month, parsed.day + 1),
            );
          }
        }
        final rows = await _queryLiveRollupRows(
          startDate: gapStart,
          endDate: yesterdayIso,
        );
        if (rows.isNotEmpty) {
          await db.batch((batch) {
            batch.insertAll(
              db.dailyLedgerRollups,
              rows,
              mode: InsertMode.insertOrReplace,
            );
          });
        }
        await db.into(db.dailyRollupMeta).insertOnConflictUpdate(
              DailyRollupMetaCompanion(
                id: const Value(1),
                materializedThroughDate: Value(yesterdayIso),
                needsFullRebuild: const Value(false),
                updatedAt: Value(nowEpochMs()),
              ),
            );
      }
    });
  }

  /// Reactive stream of aggregated daily ledger rollups for [range].
  ///
  /// Reads completed past days (`date <= yesterday`) directly from the
  /// materialized `daily_ledger_rollups` table and unions live postings for
  /// `today` (and any dated entries on/after `today`).
  Stream<List<DailyRollupBucket>> watchDailyRollups(
    DateRange range, {
    String? currencyCode,
    DateTime? nowOverride,
  }) {
    return _watchTables(
      [db.entries, db.postings, db.postingTags, db.ledgerTags, db.accounts],
      () async {
        final targetCurrency = await _resolveCurrencyCode(currencyCode);
        await ensureDailyRollupsMaterialized(nowOverride: nowOverride);

        final now = nowOverride ?? DateTime.now();
        final todayIso = DailyBudgetDateKey.activeIso(
          now,
          resetHour: _effectiveResetHour,
        );
        final yesterdayIso = DailyBudgetDateKey.completedThroughIso(
          now,
          resetHour: _effectiveResetHour,
        );

        final results = <DailyRollupBucket>[];

        // 1. Completed past days: read directly from `daily_ledger_rollups`.
        if (range.startDate.compareTo(yesterdayIso) <= 0) {
          final cachedEnd = range.endDate.compareTo(yesterdayIso) <= 0
              ? range.endDate
              : yesterdayIso;
          final cachedRows = await (db.select(db.dailyLedgerRollups)
                ..where(
                  (t) =>
                      t.currencyCode.equals(targetCurrency) &
                      t.date.isBiggerOrEqualValue(range.startDate) &
                      t.date.isSmallerOrEqualValue(cachedEnd),
                )
                ..orderBy([(t) => OrderingTerm.asc(t.date)]))
              .get();

          for (final r in cachedRows) {
            results.add(
              DailyRollupBucket(
                date: r.date,
                currencyCode: r.currencyCode,
                accountUuid: r.accountUuid,
                merchantUuid: r.merchantUuid.isEmpty ? null : r.merchantUuid,
                paymentAccountUuid: r.paymentAccountUuid.isEmpty
                    ? null
                    : r.paymentAccountUuid,
                excludedFromDaily: r.excludedFromDaily,
                expenseMinor: r.expenseMinor,
                incomeMinor: r.incomeMinor,
                taxWithholdingMinor: r.taxWithholdingMinor,
                statutoryMinor: r.statutoryMinor,
                debtPaymentMinor: r.debtPaymentMinor,
                entryCount: r.entryCount,
              ),
            );
          }
        }

        // 2. Active/current days (`date >= today`): compute live and append.
        if (range.endDate.compareTo(todayIso) >= 0) {
          final liveStart = range.startDate.compareTo(todayIso) >= 0
              ? range.startDate
              : todayIso;
          final liveRows = await _queryLiveRollupRows(
            startDate: liveStart,
            endDate: range.endDate,
            currencyCode: targetCurrency,
          );
          for (final c in liveRows) {
            final merchant = c.merchantUuid.value;
            final paymentAcc = c.paymentAccountUuid.value;
            results.add(
              DailyRollupBucket(
                date: c.date.value,
                currencyCode: c.currencyCode.value,
                accountUuid: c.accountUuid.value,
                merchantUuid: merchant.isEmpty ? null : merchant,
                paymentAccountUuid: paymentAcc.isEmpty ? null : paymentAcc,
                excludedFromDaily: c.excludedFromDaily.value,
                expenseMinor: c.expenseMinor.value,
                incomeMinor: c.incomeMinor.value,
                taxWithholdingMinor: c.taxWithholdingMinor.value,
                statutoryMinor: c.statutoryMinor.value,
                debtPaymentMinor: c.debtPaymentMinor.value,
                entryCount: c.entryCount.value,
              ),
            );
          }
        }

        return List.unmodifiable(results);
      },
    );
  }

  Future<List<DailyLedgerRollupsCompanion>> _queryLiveRollupRows({
    String? startDate,
    String? endDate,
    String? currencyCode,
  }) async {
    final whereClauses = <String>[
      "e.status = 'posted'",
      'e.reversed_entry_uuid IS NULL',
      'e.deleted_at IS NULL',
      'p.deleted_at IS NULL',
      "a.nature IN ('expense', 'income')",
      '(a.code IS NULL OR a.code != ?)',
    ];
    final vars = <Variable<Object>>[
      Variable.withString(SystemAccountCodes.roundingVariance),
    ];

    if (currencyCode != null && currencyCode.isNotEmpty) {
      whereClauses.add('p.currency_code = ?');
      vars.add(Variable.withString(currencyCode.toUpperCase()));
    }
    if (startDate != null && startDate.isNotEmpty) {
      whereClauses.add('e.date >= ?');
      vars.add(Variable.withString(startDate));
    }
    if (endDate != null && endDate.isNotEmpty) {
      whereClauses.add('e.date <= ?');
      vars.add(Variable.withString(endDate));
    }

    final rows = await db.customSelect(
      '''
      SELECT
        e.date AS entry_date,
        p.currency_code AS currency_code,
        p.account_uuid AS account_uuid,
        COALESCE(e.merchant_uuid, '') AS merchant_uuid,
        COALESCE((
          SELECT p2.account_uuid
          FROM postings p2
          INNER JOIN accounts a2 ON a2.uuid = p2.account_uuid
          WHERE p2.entry_uuid = e.uuid
            AND p2.deleted_at IS NULL
            AND a2.nature IN ('asset', 'liability')
            AND a2.is_system = 0
          ORDER BY p2.credit_minor DESC, p2.debit_minor DESC
          LIMIT 1
        ), '') AS payment_account_uuid,
        CASE
          WHEN a.tax_tag != 'none' OR EXISTS (
            SELECT 1
            FROM posting_tags pt
            INNER JOIN ledger_tags lt ON lt.uuid = pt.tag_uuid
            WHERE pt.posting_uuid = p.uuid
              AND lt.exclude_from_daily_gauge = 1
              AND lt.deleted_at IS NULL
          ) THEN 1
          ELSE 0
        END AS excluded_from_daily,
        COALESCE(SUM(
          CASE
            WHEN a.nature = 'expense' AND a.tax_tag = 'none'
              THEN p.debit_minor - p.credit_minor
            ELSE 0
          END
        ), 0) AS expense_minor,
        COALESCE(SUM(
          CASE
            WHEN a.nature = 'income'
              THEN p.credit_minor - p.debit_minor
            ELSE 0
          END
        ), 0) AS income_minor,
        COALESCE(SUM(
          CASE
            WHEN a.tax_tag = 'withholding_tax'
              THEN p.debit_minor - p.credit_minor
            ELSE 0
          END
        ), 0) AS tax_withholding_minor,
        COALESCE(SUM(
          CASE
            WHEN a.tax_tag = 'statutory'
              THEN p.debit_minor - p.credit_minor
            ELSE 0
          END
        ), 0) AS statutory_minor,
        COUNT(DISTINCT e.uuid) AS entry_count
      FROM postings p
      INNER JOIN entries e ON e.uuid = p.entry_uuid
      INNER JOIN accounts a ON a.uuid = p.account_uuid
      WHERE ${whereClauses.join(' AND ')}
      GROUP BY 1, 2, 3, 4, 5, 6
      ''',
      variables: vars,
    ).get();

    final out = <DailyLedgerRollupsCompanion>[];
    for (final r in rows) {
      final exp = r.read<int>('expense_minor');
      final inc = r.read<int>('income_minor');
      final wht = r.read<int>('tax_withholding_minor');
      final stat = r.read<int>('statutory_minor');
      if (exp == 0 && inc == 0 && wht == 0 && stat == 0) continue;
      out.add(
        DailyLedgerRollupsCompanion(
          date: Value(r.read<String>('entry_date')),
          currencyCode: Value(r.read<String>('currency_code')),
          accountUuid: Value(r.read<String>('account_uuid')),
          merchantUuid: Value(r.read<String>('merchant_uuid')),
          paymentAccountUuid: Value(r.read<String>('payment_account_uuid')),
          excludedFromDaily: Value(r.read<int>('excluded_from_daily') == 1),
          expenseMinor: Value(exp),
          incomeMinor: Value(inc),
          taxWithholdingMinor: Value(wht),
          statutoryMinor: Value(stat),
          debtPaymentMinor: const Value(0),
          entryCount: Value(r.read<int>('entry_count')),
        ),
      );
    }

    // 2. Asset -> Liability debt repayments (Credit Card payments, BNPL & Loan
    //    principal payments). Interest/fee lines on the same entry remain in
    //    the expense query above, so principal and fees never double-count.
    final debtWhere = <String>[
      "e.status = 'posted'",
      'e.reversed_entry_uuid IS NULL',
      'e.deleted_at IS NULL',
      'p.deleted_at IS NULL',
      "a.nature IN ('asset', 'liability')",
      'a.is_system = 0',
      '''EXISTS (
        SELECT 1
        FROM postings pl
        INNER JOIN accounts al ON al.uuid = pl.account_uuid
        WHERE pl.entry_uuid = e.uuid
          AND pl.deleted_at IS NULL
          AND al.nature = 'liability'
          AND al.is_system = 0
          AND pl.debit_minor > 0
      )''',
      '''EXISTS (
        SELECT 1
        FROM postings pa
        INNER JOIN accounts aa ON aa.uuid = pa.account_uuid
        WHERE pa.entry_uuid = e.uuid
          AND pa.deleted_at IS NULL
          AND aa.nature = 'asset'
          AND aa.is_system = 0
          AND pa.credit_minor > 0
      )''',
    ];
    final debtVars = <Variable<Object>>[];
    if (currencyCode != null && currencyCode.isNotEmpty) {
      debtWhere.add('p.currency_code = ?');
      debtVars.add(Variable.withString(currencyCode.toUpperCase()));
    }
    if (startDate != null && startDate.isNotEmpty) {
      debtWhere.add('e.date >= ?');
      debtVars.add(Variable.withString(startDate));
    }
    if (endDate != null && endDate.isNotEmpty) {
      debtWhere.add('e.date <= ?');
      debtVars.add(Variable.withString(endDate));
    }

    final debtPostRows = await db.customSelect(
      '''
      SELECT
        e.uuid AS entry_uuid,
        e.date AS entry_date,
        COALESCE(e.merchant_uuid, '') AS merchant_uuid,
        p.currency_code AS currency_code,
        p.account_uuid AS account_uuid,
        a.nature AS nature,
        p.debit_minor AS debit_minor,
        p.credit_minor AS credit_minor
      FROM postings p
      INNER JOIN entries e ON e.uuid = p.entry_uuid
      INNER JOIN accounts a ON a.uuid = p.account_uuid
      WHERE ${debtWhere.join(' AND ')}
      ''',
      variables: debtVars,
    ).get();

    final byEntryCcy = <({String entryUuid, String currencyCode}),
        ({
          String date,
          String merchantUuid,
          Map<String, int> liabDebits,
          Map<String, int> assetCredits,
        })>{};
    for (final r in debtPostRows) {
      final key = (
        entryUuid: r.read<String>('entry_uuid'),
        currencyCode: r.read<String>('currency_code'),
      );
      final bucket = byEntryCcy.putIfAbsent(
        key,
        () => (
          date: r.read<String>('entry_date'),
          merchantUuid: r.read<String>('merchant_uuid'),
          liabDebits: <String, int>{},
          assetCredits: <String, int>{},
        ),
      );
      final nature = r.read<String>('nature');
      final accUuid = r.read<String>('account_uuid');
      final dr = r.read<int>('debit_minor');
      final cr = r.read<int>('credit_minor');
      if (nature == 'liability' && dr > 0) {
        bucket.liabDebits[accUuid] = (bucket.liabDebits[accUuid] ?? 0) + dr;
      } else if (nature == 'asset' && cr > 0) {
        bucket.assetCredits[accUuid] = (bucket.assetCredits[accUuid] ?? 0) + cr;
      }
    }

    final debtAgg = <
        ({
          String date,
          String currencyCode,
          String liabilityUuid,
          String merchantUuid,
          String assetUuid,
        }),
        ({int amount, Set<String> entryIds})>{};

    for (final entry in byEntryCcy.entries) {
      final data = entry.value;
      if (data.liabDebits.isEmpty || data.assetCredits.isEmpty) continue;
      final totalAssetCredits =
          data.assetCredits.values.fold<int>(0, (s, v) => s + v);
      if (totalAssetCredits <= 0) continue;
      final assetEntries = data.assetCredits.entries.toList(growable: false)
        ..sort((a, b) => a.key.compareTo(b.key));
      final totalLiabDebits =
          data.liabDebits.values.fold<int>(0, (s, v) => s + v);
      final remainingCap = totalLiabDebits <= totalAssetCredits
          ? totalLiabDebits
          : totalAssetCredits;
      var allocatedSoFar = 0;

      final liabEntries = data.liabDebits.entries.toList(growable: false)
        ..sort((a, b) => a.key.compareTo(b.key));
      for (final liab in liabEntries) {
        if (allocatedSoFar >= remainingCap) break;
        final liabAmount =
            (liab.value <= remainingCap - allocatedSoFar)
                ? liab.value
                : (remainingCap - allocatedSoFar);
        allocatedSoFar += liabAmount;

        // Distribute liabAmount proportionally across credited asset wallets
        // using exact largest-remainder integer rounding.
        final shares = <int>[];
        final rems = <({int idx, int rem})>[];
        var sumShares = 0;
        for (var i = 0; i < assetEntries.length; i++) {
          final num = liabAmount * assetEntries[i].value;
          final q = num ~/ totalAssetCredits;
          shares.add(q);
          sumShares += q;
          rems.add((idx: i, rem: num % totalAssetCredits));
        }
        var leftover = liabAmount - sumShares;
        rems.sort((a, b) => b.rem.compareTo(a.rem));
        for (var i = 0; i < leftover && i < rems.length; i++) {
          shares[rems[i].idx]++;
        }

        for (var i = 0; i < assetEntries.length; i++) {
          final amt = shares[i];
          if (amt <= 0) continue;
          final k = (
            date: data.date,
            currencyCode: entry.key.currencyCode,
            liabilityUuid: liab.key,
            merchantUuid: data.merchantUuid,
            assetUuid: assetEntries[i].key,
          );
          final prev = debtAgg[k];
          if (prev == null) {
            debtAgg[k] = (amount: amt, entryIds: {entry.key.entryUuid});
          } else {
            prev.entryIds.add(entry.key.entryUuid);
            debtAgg[k] = (amount: prev.amount + amt, entryIds: prev.entryIds);
          }
        }
      }
    }

    for (final e in debtAgg.entries) {
      out.add(
        DailyLedgerRollupsCompanion(
          date: Value(e.key.date),
          currencyCode: Value(e.key.currencyCode),
          accountUuid: Value(e.key.liabilityUuid),
          merchantUuid: Value(e.key.merchantUuid),
          paymentAccountUuid: Value(e.key.assetUuid),
          excludedFromDaily: const Value(true),
          expenseMinor: const Value(0),
          incomeMinor: const Value(0),
          taxWithholdingMinor: const Value(0),
          statutoryMinor: const Value(0),
          debtPaymentMinor: Value(e.value.amount),
          entryCount: Value(e.value.entryIds.length),
        ),
      );
    }

    return out;
  }

  Future<List<EntryWithDetails>> _hydrateEntries(List<String> uuids) async {
    if (uuids.isEmpty) return const [];

    final entryRows = await (db.select(db.entries)
          ..where((t) => t.uuid.isIn(uuids) & t.deletedAt.isNull()))
        .get();
    final entryById = {for (final r in entryRows) r.uuid: r};

    final merchantIds = entryRows
        .map((e) => e.merchantUuid)
        .whereType<String>()
        .toSet()
        .toList(growable: false);
    final merchantNameById = <String, String>{};
    if (merchantIds.isNotEmpty) {
      final mRows = await (db.select(db.merchants)
            ..where((t) => t.uuid.isIn(merchantIds)))
          .get();
      for (final m in mRows) {
        merchantNameById[m.uuid] = m.name;
      }
    }

    final postingRows = await (db.select(db.postings)
          ..where((t) => t.entryUuid.isIn(uuids) & t.deletedAt.isNull()))
        .get();
    final postingIds =
        postingRows.map((p) => p.uuid).toList(growable: false);

    final tagsByPosting = <String, List<String>>{};
    if (postingIds.isNotEmpty) {
      final ptRows = await (db.select(db.postingTags)
            ..where((t) => t.postingUuid.isIn(postingIds)))
          .get();
      for (final pt in ptRows) {
        tagsByPosting.putIfAbsent(pt.postingUuid, () => []).add(pt.tagUuid);
      }
    }

    final postingsByEntry = <String, List<LedgerPosting>>{};
    for (final p in postingRows) {
      postingsByEntry.putIfAbsent(p.entryUuid, () => []).add(
            LedgerPosting(
              uuid: p.uuid,
              entryUuid: p.entryUuid,
              accountUuid: p.accountUuid,
              personUuid: p.personUuid,
              debitMinor: p.debitMinor,
              creditMinor: p.creditMinor,
              currencyCode: p.currencyCode,
              dueDate: p.dueDate,
              tagUuids: List.unmodifiable(tagsByPosting[p.uuid] ?? const []),
              sync: syncMetaFromColumns(
                ownerId: p.ownerId,
                syncSeq: p.syncSeq,
                updatedAt: p.updatedAt,
                deletedAt: p.deletedAt,
                syncScope: p.syncScope,
              ),
            ),
          );
    }

    final receiptRows = await (db.select(db.receiptItems)
          ..where((t) => t.entryUuid.isIn(uuids) & t.deletedAt.isNull()))
        .get();
    final receiptIds =
        receiptRows.map((r) => r.uuid).toList(growable: false);

    final assigneesByItem = <String, List<String>>{};
    if (receiptIds.isNotEmpty) {
      final aRows = await (db.select(db.receiptItemAssignees)
            ..where((t) => t.receiptItemUuid.isIn(receiptIds)))
          .get();
      for (final a in aRows) {
        assigneesByItem
            .putIfAbsent(a.receiptItemUuid, () => [])
            .add(a.personUuid);
      }
    }

    final itemsByEntry = <String, List<ReceiptItem>>{};
    for (final r in receiptRows) {
      itemsByEntry.putIfAbsent(r.entryUuid, () => []).add(
            ReceiptItem(
              uuid: r.uuid,
              entryUuid: r.entryUuid,
              name: r.name,
              qty: r.qty,
              unitPriceMinor: r.unitPriceMinor,
              lineTotalMinor: r.lineTotalMinor,
              expenseAccountUuid: r.expenseAccountUuid,
              assigneePersonUuids:
                  List.unmodifiable(assigneesByItem[r.uuid] ?? const []),
              components: _decodeStringList(r.componentsJson),
              sync: syncMetaFromColumns(
                ownerId: r.ownerId,
                syncSeq: r.syncSeq,
                updatedAt: r.updatedAt,
                deletedAt: r.deletedAt,
                syncScope: r.syncScope,
              ),
            ),
          );
    }

    final attachmentRows = await (db.select(db.attachments)
          ..where((t) => t.entryUuid.isIn(uuids) & t.deletedAt.isNull()))
        .get();
    final attachmentsByEntry = <String, List<Attachment>>{};
    for (final a in attachmentRows) {
      attachmentsByEntry.putIfAbsent(a.entryUuid, () => []).add(
            Attachment(
              uuid: a.uuid,
              entryUuid: a.entryUuid,
              mimeType: a.mimeType,
              relativePath: a.relativePath,
              sha256: a.sha256,
              sync: syncMetaFromColumns(
                ownerId: a.ownerId,
                syncSeq: a.syncSeq,
                updatedAt: a.updatedAt,
                deletedAt: a.deletedAt,
                syncScope: a.syncScope,
              ),
            ),
          );
    }

    final result = <EntryWithDetails>[];
    for (final id in uuids) {
      final e = entryById[id];
      if (e == null) continue;
      result.add(
        EntryWithDetails(
          entry: LedgerEntry(
            uuid: e.uuid,
            date: e.date,
            kind: EntryKind.fromDbValue(e.kind),
            status: EntryStatus.fromDbValue(e.status),
            merchantUuid: e.merchantUuid,
            memo: e.memo,
            externalRef: e.externalRef,
            reversedEntryUuid: e.reversedEntryUuid,
            sync: syncMetaFromColumns(
              ownerId: e.ownerId,
              syncSeq: e.syncSeq,
              updatedAt: e.updatedAt,
              deletedAt: e.deletedAt,
              syncScope: e.syncScope,
            ),
          ),
          postings: List.unmodifiable(postingsByEntry[id] ?? const []),
          receiptItems: List.unmodifiable(itemsByEntry[id] ?? const []),
          attachments: List.unmodifiable(attachmentsByEntry[id] ?? const []),
          merchantName:
              e.merchantUuid == null ? null : merchantNameById[e.merchantUuid],
        ),
      );
    }
    return result;
  }

  static List<String> _decodeStringList(String? jsonStr) {
    if (jsonStr == null || jsonStr.isEmpty) return const [];
    try {
      final decoded = jsonDecode(jsonStr);
      if (decoded is List) {
        return List.unmodifiable(decoded.map((e) => e.toString()));
      }
    } catch (_) {}
    return const [];
  }

  static DateTime? _parseIsoDate(String iso) {
    final parts = iso.split('-');
    if (parts.length != 3) return null;
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final d = int.tryParse(parts[2]);
    if (y == null || m == null || d == null) return null;
    return DateTime(y, m, d);
  }

  static String _formatIsoDate(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static List<DateTime> _projectOccurrencesInMonth({
    required DateTime anchor,
    required int targetYear,
    required int targetMonth,
    required CadenceIntervalUnit unit,
    required int intervalCount,
    String? dayOfMonthSpec,
    int? remainingCycles,
  }) {
    if (remainingCycles != null && remainingCycles <= 0) return const [];
    final safeStep = intervalCount <= 0 ? 1 : intervalCount;
    final monthStart = DateTime(targetYear, targetMonth, 1);
    final monthEnd = DateTime(targetYear, targetMonth + 1, 0);

    if (anchor.isAfter(monthEnd)) return const [];

    // Special PH semi-monthly cadence (`15,30`).
    if (unit == CadenceIntervalUnit.month &&
        dayOfMonthSpec != null &&
        dayOfMonthSpec.trim().isNotEmpty) {
      final days = dayOfMonthSpec
          .split(',')
          .map((s) => int.tryParse(s.trim()))
          .whereType<int>()
          .toList()
        ..sort();
      if (days.isNotEmpty) {
        final daysInTarget = monthEnd.day;
        final results = <DateTime>[];
        for (final day in days) {
          final clamped = day > daysInTarget ? daysInTarget : day;
          final candidate = DateTime(targetYear, targetMonth, clamped);
          if (!candidate.isBefore(anchor) &&
              !candidate.isBefore(monthStart) &&
              !candidate.isAfter(monthEnd)) {
            results.add(candidate);
          }
        }
        return results;
      }
    }

    final results = <DateTime>[];
    var cursor = anchor;
    var emittedCycles = 0;
    const maxIterations = 2400;

    for (var i = 0; i < maxIterations; i++) {
      if (cursor.isAfter(monthEnd)) break;
      if (remainingCycles != null && emittedCycles >= remainingCycles) break;

      if (!cursor.isBefore(monthStart) && !cursor.isAfter(monthEnd)) {
        results.add(cursor);
      }
      emittedCycles++;

      cursor = switch (unit) {
        CadenceIntervalUnit.day =>
          DateTime(cursor.year, cursor.month, cursor.day + safeStep),
        CadenceIntervalUnit.week =>
          DateTime(cursor.year, cursor.month, cursor.day + (7 * safeStep)),
        CadenceIntervalUnit.month => _addMonthsClamped(
            anchor.day,
            cursor.year,
            cursor.month + safeStep,
          ),
        CadenceIntervalUnit.year => _addMonthsClamped(
            anchor.day,
            cursor.year + safeStep,
            cursor.month,
          ),
      };
    }

    return results;
  }

  static DateTime _addMonthsClamped(int preferredDay, int year, int month) {
    final normalized = DateTime(year, month, 1);
    final lastDay = DateTime(normalized.year, normalized.month + 1, 0).day;
    final day = preferredDay > lastDay ? lastDay : preferredDay;
    return DateTime(normalized.year, normalized.month, day);
  }

  /// Derives historical variable spend run-rate over [lookbackDays] (14–30),
  /// excluding `Rounding & Truth Variance` (`SYS_ROUNDING`), `Bills & Utilities` /
  /// `Bills & Subscriptions`, tax/statutory accounts, and entries linked to
  /// `schedule_occurrences` or `payslips`.
  ///
  /// Divides by actual elapsed days from the earliest expense in the lookback
  /// window (capped by `lookbackDays`, min 1).
  Stream<VariableSpendRunRate> watchVariableSpendRunRate({
    required int lookbackDays,
    String? currencyCode,
  }) {
    final clampedLookback = lookbackDays.clamp(14, 30);
    return _watchTables(
      [
        db.entries,
        db.postings,
        db.accounts,
        db.accountGroups,
        db.scheduleOccurrences,
        db.payslips,
      ],
      () async {
        final targetCurrency = await _resolveCurrencyCode(currencyCode);
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        final start = today.subtract(Duration(days: clampedLookback - 1));
        final startIso = formatIsoDate(start);
        final endIso = formatIsoDate(today);

        final rows = await db.customSelect(
          '''
          SELECT e.date AS entry_date,
                 COALESCE(SUM(p.debit_minor - p.credit_minor), 0) AS day_minor
          FROM postings p
          INNER JOIN entries e
            ON e.uuid = p.entry_uuid
           AND e.status IN ('posted', 'void')
           AND e.deleted_at IS NULL
          INNER JOIN accounts a
            ON a.uuid = p.account_uuid
          LEFT JOIN account_groups ag
            ON ag.uuid = a.account_group_uuid
          WHERE p.deleted_at IS NULL
            AND p.currency_code = ?
            AND e.date >= ?
            AND e.date <= ?
            AND a.nature = 'expense'
            AND a.tax_tag = 'none'
            AND (a.code IS NULL OR a.code != ?)
            AND LOWER(a.name) != 'rounding & truth variance'
            AND LOWER(a.name) != 'bills & utilities'
            AND (ag.name IS NULL OR LOWER(ag.name) NOT IN ('bills & subscriptions', 'bills & utilities'))
            AND NOT EXISTS (
              SELECT 1
              FROM schedule_occurrences so
              WHERE so.linked_entry_uuid = e.uuid
                AND so.deleted_at IS NULL
            )
            AND NOT EXISTS (
              SELECT 1
              FROM payslips ps
              WHERE ps.linked_entry_uuid = e.uuid
                AND ps.deleted_at IS NULL
            )
          GROUP BY e.date
          ''',
          variables: [
            Variable.withString(targetCurrency),
            Variable.withString(startIso),
            Variable.withString(endIso),
            Variable.withString(SystemAccountCodes.roundingVariance),
          ],
        ).get();

        final spendByIsoDate = <String, int>{};
        for (final row in rows) {
          final isoDate = row.read<String>('entry_date');
          final dayMinor = row.read<int>('day_minor');
          spendByIsoDate[isoDate] = (spendByIsoDate[isoDate] ?? 0) + dayMinor;
        }

        return VariableSpendRunRate.fromDailySpend(
          spendByIsoDate: spendByIsoDate,
          today: today,
          lookbackDays: clampedLookback,
          currencyCode: targetCurrency,
        );
      },
    );
  }
}
