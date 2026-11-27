import 'dart:convert';
import 'dart:io';

import 'package:intl/intl.dart';

import '../../features/people/models/person_model.dart';
import '../../features/people/models/settlement_model.dart';
import '../../features/receipts/models/item_model.dart';
import '../../features/receipts/models/receipt_model.dart';
import '../database/sembast_service.dart';
import '../utils/currency_totals.dart';

/// Metadata parsed from a Butterfly JSON backup file.
class BackupSummary {
  final int schemaVersion;
  final DateTime? exportedAt;
  final int peopleCount;
  final int receiptsCount;
  final int itemsCount;
  final int settlementsCount;

  const BackupSummary({
    required this.schemaVersion,
    required this.exportedAt,
    required this.peopleCount,
    required this.receiptsCount,
    required this.itemsCount,
    required this.settlementsCount,
  });
}

/// On-disk JSON backup entry shown in the Restore picker.
class BackupFileEntry {
  final File file;
  final String fileName;
  final int sizeBytes;
  final DateTime modifiedAt;
  final BackupSummary? summary;

  const BackupFileEntry({
    required this.file,
    required this.fileName,
    required this.sizeBytes,
    required this.modifiedAt,
    required this.summary,
  });
}

class _ParsedBackup {
  final BackupSummary summary;
  final List<Person> people;
  final List<Receipt> receipts;
  final List<Item> items;
  final List<Settlement> settlements;
  final Map<String, String> settings;

  const _ParsedBackup({
    required this.summary,
    required this.people,
    required this.receipts,
    required this.items,
    required this.settlements,
    required this.settings,
  });
}

/// Handles versioned JSON backups, atomic restores, and RFC-4180 CSV exports.
class DataTransferService {
  static const int currentSchemaVersion = 1;

  /// Sensitive settings that are deliberately omitted from exported backups
  /// and preserved on-device during restore.
  static const Set<String> excludedSettingKeys = {'gemini_api_key'};

  /// Serializes the full database (minus secrets) to pretty-printed JSON.
  static Future<String> exportBackupJson(SembastService db) async {
    final results = await Future.wait([
      db.getAllPeople(),
      db.getAllReceipts(),
      db.getAllItems(),
      db.getAllSettlements(),
      db.getAllSettings(),
    ]);

    final people = results[0] as List<Person>;
    final receipts = results[1] as List<Receipt>;
    final items = results[2] as List<Item>;
    final settlements = results[3] as List<Settlement>;
    final rawSettings = results[4] as Map<String, String>;

    final safeSettings = <String, String>{
      for (final entry in rawSettings.entries)
        if (!excludedSettingKeys.contains(entry.key)) entry.key: entry.value,
    };

    final payload = <String, dynamic>{
      'app': 'butterfly',
      'schemaVersion': currentSchemaVersion,
      'exportedAt': DateTime.now().toIso8601String(),
      'people': people.map((p) => p.toMap()).toList(),
      'receipts': receipts.map((r) => r.toMap()).toList(),
      'items': items.map((i) => i.toMap()).toList(),
      'settlements': settlements.map((s) => s.toMap()).toList(),
      'settings': safeSettings,
    };

    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// Validates [jsonText] and returns its summary without modifying the database.
  /// Throws [FormatException] if the JSON is malformed or incompatible.
  static BackupSummary inspectBackupJson(String jsonText) {
    return _parseBackup(jsonText).summary;
  }

  /// Validates [jsonText] completely, then atomically replaces the database.
  static Future<BackupSummary> restoreFromBackupJson(
    SembastService db,
    String jsonText,
  ) async {
    final parsed = _parseBackup(jsonText);
    await db.replaceAllData(
      people: parsed.people,
      receipts: parsed.receipts,
      items: parsed.items,
      settlements: parsed.settlements,
      settings: parsed.settings,
      preserveSettingKeys: excludedSettingKeys,
    );
    return parsed.summary;
  }

  static _ParsedBackup _parseBackup(String jsonText) {
    final dynamic decoded;
    try {
      decoded = jsonDecode(jsonText);
    } catch (e) {
      throw FormatException('Invalid JSON backup: $e');
    }

    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Backup root must be a JSON object.');
    }

    final schemaVersion = decoded['schemaVersion'];
    if (schemaVersion is! int || schemaVersion < 1) {
      throw const FormatException('Missing or invalid schemaVersion.');
    }
    if (schemaVersion > currentSchemaVersion) {
      throw FormatException(
        'Backup schema v$schemaVersion is newer than this app supports (v$currentSchemaVersion).',
      );
    }

    final exportedAtRaw = decoded['exportedAt'];
    final exportedAt = exportedAtRaw is String
        ? DateTime.tryParse(exportedAtRaw)
        : null;

    final peopleList = _requireList(decoded, 'people')
        .map((e) => Person.fromMap(_requireMap(e, 'person')))
        .toList();
    final receiptsList = _requireList(decoded, 'receipts')
        .map((e) => Receipt.fromMap(_requireMap(e, 'receipt')))
        .toList();
    final itemsList = _requireList(decoded, 'items')
        .map((e) => Item.fromMap(_requireMap(e, 'item')))
        .toList();
    final settlementsRaw = decoded['settlements'];
    final settlementsList = settlementsRaw is List
        ? settlementsRaw
            .map((e) => Settlement.fromMap(_requireMap(e, 'settlement')))
            .toList()
        : <Settlement>[];

    final settingsRaw = decoded['settings'];
    final settingsMap = <String, String>{};
    if (settingsRaw is Map) {
      for (final entry in settingsRaw.entries) {
        final key = entry.key.toString();
        if (excludedSettingKeys.contains(key)) continue;
        if (entry.value is String) {
          settingsMap[key] = entry.value as String;
        }
      }
    }

    final summary = BackupSummary(
      schemaVersion: schemaVersion,
      exportedAt: exportedAt,
      peopleCount: peopleList.where((p) => !p.isSelf).length,
      receiptsCount: receiptsList.length,
      itemsCount: itemsList.length,
      settlementsCount: settlementsList.length,
    );

    return _ParsedBackup(
      summary: summary,
      people: peopleList,
      receipts: receiptsList,
      items: itemsList,
      settlements: settlementsList,
      settings: settingsMap,
    );
  }

  static List<dynamic> _requireList(Map<String, dynamic> map, String key) {
    final value = map[key];
    if (value is! List) {
      throw FormatException('Backup is missing "$key" list.');
    }
    return value;
  }

  static Map<String, dynamic> _requireMap(dynamic value, String label) {
    if (value is! Map<String, dynamic>) {
      throw FormatException('Invalid $label entry in backup.');
    }
    return value;
  }

  /// Builds an RFC-4180 CSV spreadsheet of all receipt line items, newest
  /// receipt first, ready for Excel or Google Sheets.
  static Future<String> buildItemsCsv(
    SembastService db, {
    required String defaultCurrency,
  }) async {
    final results = await Future.wait([
      db.getAllReceipts(),
      db.getAllItems(),
      db.getAllPeople(),
    ]);

    final receipts = results[0] as List<Receipt>;
    final items = results[1] as List<Item>;
    final people = results[2] as List<Person>;

    final receiptsMap = {for (final r in receipts) r.receiptId: r};
    final peopleMap = {for (final p in people) p.personId: p.name};

    final sortedItems = List<Item>.from(items)
      ..sort((a, b) {
        final ra = receiptsMap[a.receiptId];
        final rb = receiptsMap[b.receiptId];
        if (ra != null && rb != null) {
          final dateCmp = rb.date.compareTo(ra.date);
          if (dateCmp != 0) return dateCmp;
        } else if (ra == null && rb != null) {
          return 1;
        } else if (ra != null && rb == null) {
          return -1;
        }
        return a.itemName.compareTo(b.itemName);
      });

    final dateFmt = DateFormat('yyyy-MM-dd');
    final buf = StringBuffer()
      ..writeln(
        'Date,Store,Currency,Item,Components,Qty,Unit Price,Line Total,Assigned To,Settled By,Status',
      );

    for (final item in sortedItems) {
      final receipt = receiptsMap[item.receiptId];
      final dateStr = receipt != null ? dateFmt.format(receipt.date) : '';
      final store = receipt?.store ?? '';
      final cur = resolveReceiptCurrency(receipt, defaultCurrency);
      final lineTotal = item.itemPrice * item.itemQty;

      final assignedNames = item.assignedPersonIds
          .map((id) => peopleMap[id] ?? id)
          .join('; ');
      final settledNames = item.settledPersonIds
          .map((id) => peopleMap[id] ?? id)
          .join('; ');

      final String status;
      if (item.assignedPersonIds.isEmpty) {
        status = 'Untagged';
      } else {
        final otherAssignees =
            item.assignedPersonIds.where((id) => id != Person.selfId).toList();
        if (otherAssignees.isEmpty) {
          status = 'Mine';
        } else if (otherAssignees.every(item.settledPersonIds.contains)) {
          status = 'Settled';
        } else {
          status = 'Unsettled';
        }
      }

      final row = [
        dateStr,
        store,
        cur,
        item.itemName,
        item.componentsLabel ?? '',
        item.itemQty.toString(),
        item.itemPrice.toStringAsFixed(2),
        lineTotal.toStringAsFixed(2),
        assignedNames,
        settledNames,
        status,
      ].map(escapeCsvCell).join(',');

      buf.writeln(row);
    }

    return buf.toString();
  }

  /// Escapes a single CSV field per RFC 4180.
  static String escapeCsvCell(String value) {
    final needsQuotes = value.contains(',') ||
        value.contains('"') ||
        value.contains('\n') ||
        value.contains('\r');
    if (!needsQuotes) return value;
    return '"${value.replaceAll('"', '""')}"';
  }
}
