// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:butterfly_core/core.dart';

import '../repos/mock_repos.dart';

/// Lossless codec converting all 22 synced tables between [MockButterflyBackend]
/// domain maps and canonical SQLite snake_case [LanSyncRow] records.
class WebRowCodec {
  const WebRowCodec._();

  static int _b(bool value) => value ? 1 : 0;

  static bool _asBool(Object? v, {bool fallback = false}) {
    if (v is bool) return v;
    if (v is num) return v != 0;
    if (v is String) return v == '1' || v.toLowerCase() == 'true';
    return fallback;
  }

  static int _asInt(Object? v, {int fallback = 0}) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v) ?? fallback;
    return fallback;
  }

  static int? _asIntOrNull(Object? v) {
    if (v == null) return null;
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v);
    return null;
  }

  static double _asDouble(Object? v, {double fallback = 1.0}) {
    if (v is double) return v;
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v) ?? fallback;
    return fallback;
  }

  static String? _asStrOrNull(Object? v) => v?.toString();

  static List<String> _asStringList(Object? v) {
    if (v is List) return v.map((e) => e.toString()).toList(growable: false);
    if (v is String && v.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(v);
        if (decoded is List) {
          return decoded.map((e) => e.toString()).toList(growable: false);
        }
      } catch (_) {}
    }
    return const [];
  }

  static SyncMeta _metaFromRow(LanSyncRow row) {
    final d = row.data;
    return SyncMeta(
      ownerId: d['owner_id']?.toString() ?? 'local',
      syncSeq: row.syncSeq,
      updatedAt: row.updatedAt,
      deletedAt: row.deletedAt,
      syncScope: SyncScope.fromDbValue(
        d['sync_scope']?.toString() ?? SyncScope.cloudPrivate.dbValue,
      ),
    );
  }

  static Map<String, Object?> _withSyncCols(
    String uuid,
    SyncMeta meta,
    Map<String, Object?> fields,
  ) {
    return {
      'uuid': uuid,
      'owner_id': meta.ownerId,
      'sync_seq': meta.syncSeq,
      'updated_at': meta.updatedAt,
      'deleted_at': meta.deletedAt,
      'sync_scope': meta.syncScope.dbValue,
      ...fields,
    };
  }

  /// Exports every live row from [db] keyed by `'table:uuid'`.
  static Map<String, LanSyncRow> exportAllLiveRows(MockButterflyBackend db) {
    final out = <String, LanSyncRow>{};

    void put(String table, String uuid, SyncMeta meta, Map<String, Object?> d) {
      out['$table:$uuid'] = LanSyncRow(
        table: table,
        uuid: uuid,
        updatedAt: meta.updatedAt,
        deletedAt: meta.deletedAt,
        syncSeq: meta.syncSeq,
        data: _withSyncCols(uuid, meta, d),
      );
    }

    for (final c in db.currencies.values) {
      put('currencies', c.uuid, c.sync, {
        'code': c.code,
        'symbol': c.symbol,
        'minor_unit_factor': c.minorUnitFactor,
        'is_default': _b(c.isDefault),
        'active': _b(c.active),
      });
    }
    for (final b in db.dailyBudgetDays.values) {
      if (b.budgetMinor == null) continue;
      put('daily_budget_days', b.uuid, b.sync, {
        'date': DailyBudgetDateKey.normalizeIso(b.date),
        'currency_code': b.currencyCode.trim().toUpperCase(),
        'budget_minor': b.budgetMinor!,
        'user_limit_minor': b.userLimitMinor ?? 0,
        'budget_source':
            (b.budgetSource ?? DailyBudgetSource.template).dbValue,
        'notes': b.notes,
      });
    }
    for (final g in db.accountGroups.values) {
      put('account_groups', g.uuid, g.sync, {
        'name': g.name,
        'nature': g.nature.dbValue,
        'sort_order': g.sortOrder,
      });
    }
    for (final p in db.providers.values) {
      put('providers', p.uuid, p.sync, {
        'name': p.name,
        'icon_key': p.iconKey,
        'color_hex': p.colorHex,
        'archived': _b(p.archived),
      });
    }
    for (final pkg in db.providerPackages.values) {
      put('provider_packages', pkg.uuid, pkg.sync, {
        'provider_uuid': pkg.providerUuid,
        'android_package': pkg.androidPackage,
        'priority': pkg.priority,
        'active': _b(pkg.active),
      });
    }
    for (final a in db.accounts.values) {
      put('accounts', a.uuid, a.sync, {
        'parent_uuid': a.parentUuid,
        'provider_uuid': a.providerUuid,
        'account_group_uuid': a.accountGroupUuid,
        'currency_code': a.currencyCode,
        'code': a.code,
        'name': a.name,
        'nature': a.nature.dbValue,
        'tax_tag': a.taxTag.dbValue,
        'credit_limit_minor': a.creditLimitMinor,
        'statement_day': a.statementDay,
        'due_day': a.dueDay,
        'interest_rate_bps': a.interestRateBps,
        'icon_key': a.iconKey,
        'color_hex': a.colorHex,
        'last_four_digits': a.lastFourDigits,
        'match_keywords_json':
            a.matchKeywords.isEmpty ? null : jsonEncode(a.matchKeywords),
        'has_qr_image': _b(a.hasQrImage),
        'qr_payload': a.qrPayload,
        'qr_account_name': a.qrAccountName,
        'qr_account_number': a.qrAccountNumber,
        'show_on_home': _b(a.showOnHome),
        'sort_order': a.sortOrder,
        'is_system': _b(a.isSystem),
        'archived': _b(a.archived),
      });
    }
    for (final entry in db.accountQrImages.entries) {
      if (entry.value.sync.deletedAt != null ||
          entry.value.qrImageBase64.isEmpty) {
        continue;
      }
      put('account_qr_images', entry.key, entry.value.sync, {
        'account_uuid': entry.key,
        'qr_image_base64': entry.value.qrImageBase64,
      });
    }
    for (final t in db.ledgerTags.values) {
      put('ledger_tags', t.uuid, t.sync, {
        'name': t.name,
        'scope': t.scope.dbValue,
        'color_hex': t.colorHex,
        'exclude_from_daily_gauge': _b(t.excludeFromDailyGauge),
        'is_tax_deductible': _b(t.isTaxDeductible),
        'active': _b(t.active),
      });
    }
    for (final c in db.cadences.values) {
      put('schedule_cadences', c.uuid, c.sync, {
        'name': c.name,
        'interval_unit': c.intervalUnit.dbValue,
        'interval_count': c.intervalCount,
        'day_of_month_spec': c.dayOfMonthSpec,
        'active': _b(c.active),
      });
    }
    for (final p in db.people.values) {
      put('people', p.uuid, p.sync, {
        'name': p.name,
        'is_self': _b(p.isSelf),
        'avatar_color': p.avatarColor,
        'default_collection_account_uuid': p.defaultCollectionAccountUuid,
        'archived': _b(p.archived),
      });
    }
    for (final c in db.contacts.values) {
      put('person_contacts', c.uuid, c.sync, {
        'person_uuid': c.personUuid,
        'label': c.label,
        'phone': c.phone,
        'email': c.email,
        'is_primary': _b(c.isPrimary),
      });
    }
    for (final ch in db.channels.values) {
      put('person_channels', ch.uuid, ch.sync, {
        'person_uuid': ch.personUuid,
        'provider_uuid': ch.providerUuid,
        'account_number': ch.accountNumber,
        'account_name': ch.accountName,
        'sender_alias': ch.senderAlias,
      });
    }
    for (final m in db.merchants.values) {
      put('merchants', m.uuid, m.sync, {
        'parent_uuid': m.parentUuid,
        'name': m.name,
        'default_expense_account_uuid': m.defaultExpenseAccountUuid,
        'default_tag_uuid': m.defaultTagUuid,
        'archived': _b(m.archived),
      });
    }
    for (final a in db.merchantAliases.values) {
      put('merchant_aliases', a.uuid, a.sync, {
        'merchant_uuid': a.merchantUuid,
        'raw_pattern': a.rawPattern,
        'default_account_uuid': a.defaultAccountUuid,
      });
    }
    for (final e in db.entries.values) {
      put('entries', e.uuid, e.sync, {
        'date': e.date,
        'kind': e.kind.dbValue,
        'status': e.status.dbValue,
        'merchant_uuid': e.merchantUuid,
        'memo': e.memo,
        'external_ref': e.externalRef,
        'reversed_entry_uuid': e.reversedEntryUuid,
      });
    }
    for (final p in db.postings.values) {
      put('postings', p.uuid, p.sync, {
        'entry_uuid': p.entryUuid,
        'account_uuid': p.accountUuid,
        'person_uuid': p.personUuid,
        'debit_minor': p.debitMinor,
        'credit_minor': p.creditMinor,
        'currency_code': p.currencyCode,
        'due_date': p.dueDate,
        kSyncPostingTagUuidsKey: List<String>.of(p.tagUuids)..sort(),
      });
    }
    for (final r in db.reconciliations.values) {
      put('reconciliations', r.uuid, r.sync, {
        'debit_posting_uuid': r.debitPostingUuid,
        'credit_posting_uuid': r.creditPostingUuid,
        'amount_minor': r.amountMinor,
        'reconciled_at': r.reconciledAt,
      });
    }
    for (final item in db.receiptItems.values) {
      put('receipt_items', item.uuid, item.sync, {
        'entry_uuid': item.entryUuid,
        'name': item.name,
        'qty': item.qty,
        'unit_price_minor': item.unitPriceMinor,
        'line_total_minor': item.lineTotalMinor,
        'expense_account_uuid': item.expenseAccountUuid,
        'components_json':
            item.components.isEmpty ? null : jsonEncode(item.components),
        kSyncReceiptAssigneeUuidsKey:
            List<String>.of(item.assigneePersonUuids)..sort(),
      });
    }
    for (final a in db.attachments.values) {
      put('attachments', a.uuid, a.sync, {
        'entry_uuid': a.entryUuid,
        'mime_type': a.mimeType,
        'relative_path': a.relativePath,
        'sha256': a.sha256,
      });
    }
    for (final ps in db.payslips.values) {
      put('payslips', ps.uuid, ps.sync, {
        'payday_date': ps.paydayDate,
        'payslip_received_date': ps.payslipReceivedDate,
        'period_label': ps.periodLabel,
        'employer_name': ps.employerName,
        'status': ps.status.dbValue,
        'deposit_account_uuid': ps.depositAccountUuid,
        'net_pay_minor': ps.netPayMinor,
        'currency_code': ps.currencyCode,
        'linked_entry_uuid': ps.linkedEntryUuid,
        'attachment_uuid': ps.attachmentUuid,
        'lines_json': PayslipLineItem.encodeList(ps.lines),
        'employer_gross_ytd_minor': ps.employerGrossYtdMinor,
        'employer_tax_withheld_ytd_minor': ps.employerTaxWithheldYtdMinor,
        'notes': ps.notes,
      });
    }
    for (final pr in db.payrollProfiles.values) {
      put('payroll_profiles', pr.uuid, pr.sync, {
        'employer_name': pr.employerName,
        'deposit_account_uuid': pr.depositAccountUuid,
        'currency_code': pr.currencyCode,
        'first_payday_day': pr.firstPaydayDay,
        'second_payday_day': pr.secondPaydayDay,
        'basic_pay_per_cutoff_minor': pr.basicPayPerCutoffMinor,
        'standard_withholding_tax_minor': pr.standardWithholdingTaxMinor,
        'statutory_schedule': pr.statutorySchedule.dbValue,
        'auto_calc_ph_statutory': _b(pr.autoCalcPhStatutory),
        'auto_uncompile_statutory': _b(pr.autoUncompileStatutory),
        'custom_statutory_minor': pr.customStatutoryMinor,
        'allowances_json': PayrollAllowanceTemplate.encodeList(pr.allowances),
        'transpo_meal_split_mode': pr.transpoMealSplitMode.dbValue,
        'transpo_meal_primary_label': pr.transpoMealPrimaryLabel,
        'transpo_meal_secondary_label': pr.transpoMealSecondaryLabel,
        'transpo_meal_fixed_minor': pr.transpoMealFixedMinor,
        'transpo_meal_primary_pct': pr.transpoMealPrimaryPct,
        'overtime_on_second_cutoff': _b(pr.overtimeOnSecondCutoff),
        'payday_alert_matching_enabled': _b(pr.paydayAlertMatchingEnabled),
      });
    }
    for (final sh in db.salaryHistory.values) {
      put('salary_history', sh.uuid, sh.sync, {
        'profile_uuid': sh.profileUuid,
        'effective_date': sh.effectiveDate,
        'basic_pay_per_cutoff_minor': sh.basicPayPerCutoffMinor,
        'withholding_tax_minor': sh.withholdingTaxMinor,
        'notes': sh.notes,
      });
    }
    for (final s in db.schedules.values) {
      if (s.sync.deletedAt != null) continue;
      put('schedules', s.uuid, s.sync, {
        'name': s.name,
        'kind': s.kind.dbValue,
        'timing_mode': s.timingMode.dbValue,
        'cadence_uuid': s.cadenceUuid,
        'provider_uuid': s.providerUuid,
        'merchant_uuid': s.merchantUuid,
        'account_uuid': s.accountUuid,
        'next_run_date': s.nextRunDate,
        'remaining_cycles': s.remainingCycles,
        'template_json': s.templateJson,
        'active': _b(s.active),
      });
    }
    for (final o in db.scheduleOccurrences.values) {
      if (o.sync.deletedAt != null) continue;
      put('schedule_occurrences', o.uuid, o.sync, {
        'schedule_uuid': o.scheduleUuid,
        'sequence': o.sequence,
        'due_date': o.dueDate,
        'amount_minor': o.amountMinor,
        'principal_minor': o.principalMinor,
        'interest_minor': o.interestMinor,
        'fee_minor': o.feeMinor,
        'currency_code': o.currencyCode,
        'status': o.status.dbValue,
        'paid_date': o.paidDate,
        'linked_entry_uuid': o.linkedEntryUuid,
        'memo': o.memo,
      });
    }

    return out;
  }

  /// Exports explicit soft-delete tombstones for locally removed wallet QR
  /// images so peers soft-delete their `account_qr_images` row cleanly without
  /// leaving an orphaned live image behind.
  static Map<String, LanSyncRow> exportQrImageTombstones(
    MockButterflyBackend db,
  ) {
    final out = <String, LanSyncRow>{};
    for (final entry in db.accountQrImages.entries) {
      final meta = entry.value.sync;
      if (meta.deletedAt == null) continue;
      out['account_qr_images:${entry.key}'] = LanSyncRow(
        table: 'account_qr_images',
        uuid: entry.key,
        updatedAt: meta.updatedAt,
        deletedAt: meta.deletedAt,
        syncSeq: meta.syncSeq,
        data: _withSyncCols(entry.key, meta, {
          'account_uuid': entry.key,
          'qr_image_base64': '',
        }),
      );
    }
    return out;
  }

  /// Applies incoming [rows] into [db]'s in-memory maps (removing soft-deleted
  /// rows from active maps while callers keep tombstones in sync state).
  static void applyRows(MockButterflyBackend db, List<LanSyncRow> rows) {
    for (final row in rows) {
      final d = row.data;
      final meta = _metaFromRow(row);
      final deleted = row.isDeleted;
      final uuid = row.uuid;

      switch (row.table) {
        case 'currencies':
          if (deleted) {
            db.currencies.remove(uuid);
          } else {
            db.currencies[uuid] = CurrencyRecord(
              uuid: uuid,
              code: d['code']?.toString() ?? 'PHP',
              symbol: d['symbol']?.toString() ?? '₱',
              minorUnitFactor: _asInt(d['minor_unit_factor'], fallback: 100),
              isDefault: _asBool(d['is_default']),
              active: _asBool(d['active'], fallback: true),
              sync: meta,
            );
          }
          break;
        case 'daily_budget_days':
          if (deleted) {
            db.dailyBudgetDays.remove(uuid);
          } else {
            final iso = DailyBudgetDateKey.normalizeIso(
              d['date']?.toString() ?? '',
            );
            final ccy =
                (d['currency_code']?.toString() ?? 'PHP').trim().toUpperCase();
            final canonicalUuid =
                uuid.isNotEmpty ? uuid : DailyBudgetDateKey.uuidFor(iso, ccy);
            db.dailyBudgetDays[canonicalUuid] = DailyBudgetDay(
              uuid: canonicalUuid,
              date: iso,
              currencyCode: ccy,
              budgetMinor: _asInt(d['budget_minor']),
              userLimitMinor: _asInt(d['user_limit_minor']),
              budgetSource: DailyBudgetSource.fromDbValue(
                d['budget_source']?.toString(),
              ),
              notes: _asStrOrNull(d['notes']),
              sync: meta,
            );
          }
          break;
        case 'account_groups':
          if (deleted) {
            db.accountGroups.remove(uuid);
          } else {
            db.accountGroups[uuid] = AccountGroup(
              uuid: uuid,
              name: d['name']?.toString() ?? '',
              nature: AccountNature.fromDbValue(
                d['nature']?.toString() ?? AccountNature.asset.dbValue,
              ),
              sortOrder: _asInt(d['sort_order']),
              sync: meta,
            );
          }
          break;
        case 'providers':
          if (deleted) {
            db.providers.remove(uuid);
          } else {
            db.providers[uuid] = FinancialProvider(
              uuid: uuid,
              name: d['name']?.toString() ?? '',
              iconKey: _asStrOrNull(d['icon_key']),
              colorHex: _asStrOrNull(d['color_hex']),
              archived: _asBool(d['archived']),
              sync: meta,
            );
          }
          break;
        case 'provider_packages':
          if (deleted) {
            db.providerPackages.remove(uuid);
          } else {
            db.providerPackages[uuid] = ProviderPackage(
              uuid: uuid,
              providerUuid: d['provider_uuid']?.toString() ?? '',
              androidPackage: d['android_package']?.toString() ?? '',
              priority: _asInt(d['priority'], fallback: 10),
              active: _asBool(d['active'], fallback: true),
              sync: meta,
            );
          }
          break;
        case 'accounts':
          if (deleted) {
            db.accounts.remove(uuid);
          } else {
            db.accounts[uuid] = LedgerAccount(
              uuid: uuid,
              parentUuid: _asStrOrNull(d['parent_uuid']),
              providerUuid: _asStrOrNull(d['provider_uuid']),
              accountGroupUuid: d['account_group_uuid']?.toString() ?? '',
              currencyCode: d['currency_code']?.toString() ?? 'PHP',
              code: _asStrOrNull(d['code']),
              name: d['name']?.toString() ?? '',
              nature: AccountNature.fromDbValue(
                d['nature']?.toString() ?? AccountNature.asset.dbValue,
              ),
              taxTag: TaxTag.fromDbValue(
                d['tax_tag']?.toString() ?? TaxTag.none.dbValue,
              ),
              creditLimitMinor: _asIntOrNull(d['credit_limit_minor']),
              statementDay: _asIntOrNull(d['statement_day']),
              dueDay: _asIntOrNull(d['due_day']),
              interestRateBps: _asIntOrNull(d['interest_rate_bps']),
              iconKey: _asStrOrNull(d['icon_key']),
              colorHex: _asStrOrNull(d['color_hex']),
              lastFourDigits: _asStrOrNull(d['last_four_digits']),
              matchKeywords: _asStringList(d['match_keywords_json']),
              hasQrImage: _asBool(
                d['has_qr_image'],
                fallback: (_asStrOrNull(d['qr_image_base64']) ?? '').isNotEmpty,
              ),
              qrPayload: _asStrOrNull(d['qr_payload']),
              qrAccountName: _asStrOrNull(d['qr_account_name']),
              qrAccountNumber: _asStrOrNull(d['qr_account_number']),
              showOnHome: _asBool(d['show_on_home'], fallback: true),
              sortOrder: _asInt(d['sort_order']),
              isSystem: _asBool(d['is_system']),
              archived: _asBool(d['archived']),
              sync: meta,
            );
            final legacyQr = _asStrOrNull(d['qr_image_base64']);
            if (legacyQr != null &&
                legacyQr.trim().isNotEmpty &&
                !db.accountQrImages.containsKey(uuid)) {
              db.accountQrImages[uuid] = (
                qrImageBase64: legacyQr,
                sync: meta,
              );
            }
          }
          break;
        case 'account_qr_images':
          final accountUuid = _asStrOrNull(d['account_uuid']) ?? uuid;
          if (deleted) {
            db.accountQrImages[accountUuid] = (
              qrImageBase64: '',
              sync: meta,
            );
            final existingAcc = db.accounts[accountUuid];
            if (existingAcc != null && existingAcc.hasQrImage) {
              db.accounts[accountUuid] =
                  existingAcc.copyWith(hasQrImage: false);
            }
          } else {
            final b64 = _asStrOrNull(d['qr_image_base64']);
            if (b64 != null && b64.trim().isNotEmpty) {
              db.accountQrImages[accountUuid] = (
                qrImageBase64: b64,
                sync: meta,
              );
              final existingAcc = db.accounts[accountUuid];
              if (existingAcc != null && !existingAcc.hasQrImage) {
                db.accounts[accountUuid] =
                    existingAcc.copyWith(hasQrImage: true);
              }
            }
          }
          break;
        case 'ledger_tags':
          if (deleted) {
            db.ledgerTags.remove(uuid);
          } else {
            db.ledgerTags[uuid] = LedgerTag(
              uuid: uuid,
              name: d['name']?.toString() ?? '',
              scope: TagScope.fromDbValue(
                d['scope']?.toString() ?? TagScope.posting.dbValue,
              ),
              colorHex: _asStrOrNull(d['color_hex']),
              excludeFromDailyGauge: _asBool(d['exclude_from_daily_gauge']),
              isTaxDeductible: _asBool(d['is_tax_deductible']),
              active: _asBool(d['active'], fallback: true),
              sync: meta,
            );
          }
          break;
        case 'schedule_cadences':
          if (deleted) {
            db.cadences.remove(uuid);
          } else {
            db.cadences[uuid] = ScheduleCadence(
              uuid: uuid,
              name: d['name']?.toString() ?? '',
              intervalUnit: CadenceIntervalUnit.fromDbValue(
                d['interval_unit']?.toString() ??
                    CadenceIntervalUnit.month.dbValue,
              ),
              intervalCount: _asInt(d['interval_count'], fallback: 1),
              dayOfMonthSpec: _asStrOrNull(d['day_of_month_spec']),
              active: _asBool(d['active'], fallback: true),
              sync: meta,
            );
          }
          break;
        case 'people':
          if (deleted) {
            db.people.remove(uuid);
          } else {
            db.people[uuid] = Person(
              uuid: uuid,
              name: d['name']?.toString() ?? '',
              isSelf: _asBool(d['is_self']),
              avatarColor: _asStrOrNull(d['avatar_color']),
              defaultCollectionAccountUuid:
                  _asStrOrNull(d['default_collection_account_uuid']),
              archived: _asBool(d['archived']),
              sync: meta,
            );
          }
          break;
        case 'person_contacts':
          if (deleted) {
            db.contacts.remove(uuid);
          } else {
            db.contacts[uuid] = PersonContact(
              uuid: uuid,
              personUuid: d['person_uuid']?.toString() ?? '',
              label: d['label']?.toString() ?? '',
              phone: _asStrOrNull(d['phone']),
              email: _asStrOrNull(d['email']),
              isPrimary: _asBool(d['is_primary']),
              sync: meta,
            );
          }
          break;
        case 'person_channels':
          if (deleted) {
            db.channels.remove(uuid);
          } else {
            db.channels[uuid] = PersonChannel(
              uuid: uuid,
              personUuid: d['person_uuid']?.toString() ?? '',
              providerUuid: d['provider_uuid']?.toString() ?? '',
              accountNumber: d['account_number']?.toString() ?? '',
              accountName: _asStrOrNull(d['account_name']),
              senderAlias: _asStrOrNull(d['sender_alias']),
              sync: meta,
            );
          }
          break;
        case 'merchants':
          if (deleted) {
            db.merchants.remove(uuid);
          } else {
            db.merchants[uuid] = Merchant(
              uuid: uuid,
              parentUuid: _asStrOrNull(d['parent_uuid']),
              name: d['name']?.toString() ?? '',
              defaultExpenseAccountUuid:
                  _asStrOrNull(d['default_expense_account_uuid']),
              defaultTagUuid: _asStrOrNull(d['default_tag_uuid']),
              archived: _asBool(d['archived']),
              sync: meta,
            );
          }
          break;
        case 'merchant_aliases':
          if (deleted) {
            db.merchantAliases.remove(uuid);
          } else {
            db.merchantAliases[uuid] = MerchantAlias(
              uuid: uuid,
              merchantUuid: d['merchant_uuid']?.toString() ?? '',
              rawPattern: d['raw_pattern']?.toString() ?? '',
              defaultAccountUuid: _asStrOrNull(d['default_account_uuid']),
              sync: meta,
            );
          }
          break;
        case 'entries':
          if (deleted) {
            db.entries.remove(uuid);
          } else {
            db.entries[uuid] = LedgerEntry(
              uuid: uuid,
              date: d['date']?.toString() ?? '',
              kind: EntryKind.fromDbValue(
                d['kind']?.toString() ?? EntryKind.expense.dbValue,
              ),
              status: EntryStatus.fromDbValue(
                d['status']?.toString() ?? EntryStatus.posted.dbValue,
              ),
              merchantUuid: _asStrOrNull(d['merchant_uuid']),
              memo: _asStrOrNull(d['memo']),
              externalRef: _asStrOrNull(d['external_ref']),
              reversedEntryUuid: _asStrOrNull(d['reversed_entry_uuid']),
              sync: meta,
            );
          }
          break;
        case 'postings':
          if (deleted) {
            db.postings.remove(uuid);
          } else {
            db.postings[uuid] = LedgerPosting(
              uuid: uuid,
              entryUuid: d['entry_uuid']?.toString() ?? '',
              accountUuid: d['account_uuid']?.toString() ?? '',
              personUuid: _asStrOrNull(d['person_uuid']),
              debitMinor: _asInt(d['debit_minor']),
              creditMinor: _asInt(d['credit_minor']),
              currencyCode: d['currency_code']?.toString() ?? 'PHP',
              dueDate: _asStrOrNull(d['due_date']),
              tagUuids: _asStringList(d[kSyncPostingTagUuidsKey]),
              sync: meta,
            );
          }
          break;
        case 'reconciliations':
          if (deleted) {
            db.reconciliations.remove(uuid);
          } else {
            db.reconciliations[uuid] = Reconciliation(
              uuid: uuid,
              debitPostingUuid: d['debit_posting_uuid']?.toString() ?? '',
              creditPostingUuid: d['credit_posting_uuid']?.toString() ?? '',
              amountMinor: _asInt(d['amount_minor']),
              reconciledAt: _asInt(d['reconciled_at']),
              sync: meta,
            );
          }
          break;
        case 'receipt_items':
          if (deleted) {
            db.receiptItems.remove(uuid);
          } else {
            db.receiptItems[uuid] = ReceiptItem(
              uuid: uuid,
              entryUuid: d['entry_uuid']?.toString() ?? '',
              name: d['name']?.toString() ?? '',
              qty: _asDouble(d['qty']),
              unitPriceMinor: _asInt(d['unit_price_minor']),
              lineTotalMinor: _asInt(d['line_total_minor']),
              expenseAccountUuid: d['expense_account_uuid']?.toString() ?? '',
              assigneePersonUuids:
                  _asStringList(d[kSyncReceiptAssigneeUuidsKey]),
              components: _asStringList(d['components_json']),
              sync: meta,
            );
          }
          break;
        case 'attachments':
          if (deleted) {
            db.attachments.remove(uuid);
          } else {
            db.attachments[uuid] = Attachment(
              uuid: uuid,
              entryUuid: d['entry_uuid']?.toString() ?? '',
              mimeType: d['mime_type']?.toString() ?? '',
              relativePath: d['relative_path']?.toString() ?? '',
              sha256: d['sha256']?.toString() ?? '',
              sync: meta,
            );
          }
          break;
        case 'payslips':
          if (deleted) {
            db.payslips.remove(uuid);
          } else {
            db.payslips[uuid] = PayslipRecord(
              uuid: uuid,
              paydayDate: d['payday_date']?.toString() ?? '',
              payslipReceivedDate: _asStrOrNull(d['payslip_received_date']),
              periodLabel: _asStrOrNull(d['period_label']),
              employerName: _asStrOrNull(d['employer_name']),
              status: PayslipStatus.fromDbValue(
                d['status']?.toString() ?? PayslipStatus.pendingPayslip.dbValue,
              ),
              depositAccountUuid: d['deposit_account_uuid']?.toString() ?? '',
              netPayMinor: _asInt(d['net_pay_minor']),
              currencyCode: d['currency_code']?.toString() ?? 'PHP',
              linkedEntryUuid: _asStrOrNull(d['linked_entry_uuid']),
              attachmentUuid: _asStrOrNull(d['attachment_uuid']),
              lines: PayslipLineItem.decodeList(_asStrOrNull(d['lines_json'])),
              employerGrossYtdMinor: _asIntOrNull(d['employer_gross_ytd_minor']),
              employerTaxWithheldYtdMinor:
                  _asIntOrNull(d['employer_tax_withheld_ytd_minor']),
              notes: _asStrOrNull(d['notes']),
              sync: meta,
            );
          }
          break;
        case 'payroll_profiles':
          if (deleted) {
            db.payrollProfiles.remove(uuid);
          } else {
            db.payrollProfiles[uuid] = PayrollProfile(
              uuid: uuid,
              employerName: d['employer_name']?.toString() ?? '',
              depositAccountUuid: _asStrOrNull(d['deposit_account_uuid']),
              currencyCode: d['currency_code']?.toString() ?? 'PHP',
              firstPaydayDay: _asInt(d['first_payday_day'], fallback: 10),
              secondPaydayDay: _asInt(d['second_payday_day'], fallback: 25),
              basicPayPerCutoffMinor: _asInt(d['basic_pay_per_cutoff_minor']),
              standardWithholdingTaxMinor:
                  _asInt(d['standard_withholding_tax_minor']),
              statutorySchedule: StatutorySchedule.fromDbValue(
                _asStrOrNull(d['statutory_schedule']),
              ),
              autoCalcPhStatutory:
                  _asBool(d['auto_calc_ph_statutory'], fallback: true),
              autoUncompileStatutory:
                  _asBool(d['auto_uncompile_statutory'], fallback: true),
              customStatutoryMinor: _asIntOrNull(d['custom_statutory_minor']),
              allowances: PayrollAllowanceTemplate.decodeList(
                _asStrOrNull(d['allowances_json']),
              ),
              transpoMealSplitMode: TranspoMealSplitMode.fromDbValue(
                _asStrOrNull(d['transpo_meal_split_mode']),
              ),
              transpoMealPrimaryLabel:
                  d['transpo_meal_primary_label']?.toString() ??
                      'Transportation Allowance',
              transpoMealSecondaryLabel:
                  d['transpo_meal_secondary_label']?.toString() ??
                      'Meal Allowance',
              transpoMealFixedMinor: _asInt(d['transpo_meal_fixed_minor']),
              transpoMealPrimaryPct:
                  _asInt(d['transpo_meal_primary_pct'], fallback: 50),
              overtimeOnSecondCutoff:
                  _asBool(d['overtime_on_second_cutoff'], fallback: true),
              paydayAlertMatchingEnabled:
                  _asBool(d['payday_alert_matching_enabled'], fallback: true),
              sync: meta,
            );
          }
          break;
        case 'salary_history':
          if (deleted) {
            db.salaryHistory.remove(uuid);
          } else {
            db.salaryHistory[uuid] = SalaryHistoryEntry(
              uuid: uuid,
              profileUuid: d['profile_uuid']?.toString() ?? '',
              effectiveDate: d['effective_date']?.toString() ?? '',
              basicPayPerCutoffMinor: _asInt(d['basic_pay_per_cutoff_minor']),
              withholdingTaxMinor: _asIntOrNull(d['withholding_tax_minor']),
              notes: _asStrOrNull(d['notes']),
              sync: meta,
            );
          }
          break;
        case 'schedules':
          if (deleted) {
            db.schedules.remove(uuid);
          } else {
            db.schedules[uuid] = LedgerSchedule(
              uuid: uuid,
              name: d['name']?.toString() ?? '',
              kind: ScheduleKind.fromDbValue(
                d['kind']?.toString() ?? ScheduleKind.bill.dbValue,
              ),
              timingMode: ScheduleTimingMode.fromDbValue(
                d['timing_mode']?.toString() ??
                    ScheduleTimingMode.staticTiming.dbValue,
              ),
              cadenceUuid: _asStrOrNull(d['cadence_uuid']),
              providerUuid: _asStrOrNull(d['provider_uuid']),
              merchantUuid: _asStrOrNull(d['merchant_uuid']),
              accountUuid: _asStrOrNull(d['account_uuid']),
              nextRunDate: d['next_run_date']?.toString() ?? '',
              remainingCycles: _asIntOrNull(d['remaining_cycles']),
              templateJson: d['template_json']?.toString() ?? '{}',
              active: _asBool(d['active'], fallback: true),
              sync: meta,
            );
          }
          break;
        case 'schedule_occurrences':
          if (deleted) {
            db.scheduleOccurrences.remove(uuid);
          } else {
            db.scheduleOccurrences[uuid] = ScheduleOccurrence(
              uuid: uuid,
              scheduleUuid: d['schedule_uuid']?.toString() ?? '',
              sequence: _asInt(d['sequence'], fallback: 1),
              dueDate: d['due_date']?.toString() ?? '',
              amountMinor: _asInt(d['amount_minor']),
              principalMinor: _asIntOrNull(d['principal_minor']),
              interestMinor: _asIntOrNull(d['interest_minor']),
              feeMinor: _asIntOrNull(d['fee_minor']),
              currencyCode: d['currency_code']?.toString() ?? 'PHP',
              status: ScheduleOccurrenceStatus.fromDbValue(
                d['status']?.toString() ??
                    ScheduleOccurrenceStatus.unpaid.dbValue,
              ),
              paidDate: _asStrOrNull(d['paid_date']),
              linkedEntryUuid: _asStrOrNull(d['linked_entry_uuid']),
              memo: _asStrOrNull(d['memo']),
              sync: meta,
            );
          }
          break;
      }
    }
  }

  /// Strips volatile sync metadata columns when diffing content between two
  /// local snapshots so only genuine user mutations trigger a push.
  static String canonicalContentHash(LanSyncRow row) {
    final cleaned = Map<String, Object?>.of(row.data)
      ..remove('sync_seq')
      ..remove('updated_at')
      ..remove('deleted_at');
    final keys = cleaned.keys.toList()..sort();
    final ordered = <String, Object?>{
      for (final k in keys) k: cleaned[k],
    };
    return jsonEncode(ordered);
  }
}
