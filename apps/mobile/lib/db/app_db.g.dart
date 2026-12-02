// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_db.dart';

// ignore_for_file: type=lint
class $CurrenciesTable extends Currencies
    with TableInfo<$CurrenciesTable, CurrencyRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CurrenciesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uuidMeta = const VerificationMeta('uuid');
  @override
  late final GeneratedColumn<String> uuid = GeneratedColumn<String>(
    'uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ownerIdMeta = const VerificationMeta(
    'ownerId',
  );
  @override
  late final GeneratedColumn<String> ownerId = GeneratedColumn<String>(
    'owner_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('local'),
  );
  static const VerificationMeta _syncSeqMeta = const VerificationMeta(
    'syncSeq',
  );
  @override
  late final GeneratedColumn<int> syncSeq = GeneratedColumn<int>(
    'sync_seq',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _syncScopeMeta = const VerificationMeta(
    'syncScope',
  );
  @override
  late final GeneratedColumn<String> syncScope = GeneratedColumn<String>(
    'sync_scope',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('cloud_private'),
  );
  static const VerificationMeta _codeMeta = const VerificationMeta('code');
  @override
  late final GeneratedColumn<String> code = GeneratedColumn<String>(
    'code',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways('UNIQUE'),
  );
  static const VerificationMeta _symbolMeta = const VerificationMeta('symbol');
  @override
  late final GeneratedColumn<String> symbol = GeneratedColumn<String>(
    'symbol',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _minorUnitFactorMeta = const VerificationMeta(
    'minorUnitFactor',
  );
  @override
  late final GeneratedColumn<int> minorUnitFactor = GeneratedColumn<int>(
    'minor_unit_factor',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(100),
  );
  static const VerificationMeta _isDefaultMeta = const VerificationMeta(
    'isDefault',
  );
  @override
  late final GeneratedColumn<bool> isDefault = GeneratedColumn<bool>(
    'is_default',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_default" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _activeMeta = const VerificationMeta('active');
  @override
  late final GeneratedColumn<bool> active = GeneratedColumn<bool>(
    'active',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("active" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  @override
  List<GeneratedColumn> get $columns => [
    uuid,
    ownerId,
    syncSeq,
    updatedAt,
    deletedAt,
    syncScope,
    code,
    symbol,
    minorUnitFactor,
    isDefault,
    active,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'currencies';
  @override
  VerificationContext validateIntegrity(
    Insertable<CurrencyRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uuid')) {
      context.handle(
        _uuidMeta,
        uuid.isAcceptableOrUnknown(data['uuid']!, _uuidMeta),
      );
    } else if (isInserting) {
      context.missing(_uuidMeta);
    }
    if (data.containsKey('owner_id')) {
      context.handle(
        _ownerIdMeta,
        ownerId.isAcceptableOrUnknown(data['owner_id']!, _ownerIdMeta),
      );
    }
    if (data.containsKey('sync_seq')) {
      context.handle(
        _syncSeqMeta,
        syncSeq.isAcceptableOrUnknown(data['sync_seq']!, _syncSeqMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('sync_scope')) {
      context.handle(
        _syncScopeMeta,
        syncScope.isAcceptableOrUnknown(data['sync_scope']!, _syncScopeMeta),
      );
    }
    if (data.containsKey('code')) {
      context.handle(
        _codeMeta,
        code.isAcceptableOrUnknown(data['code']!, _codeMeta),
      );
    } else if (isInserting) {
      context.missing(_codeMeta);
    }
    if (data.containsKey('symbol')) {
      context.handle(
        _symbolMeta,
        symbol.isAcceptableOrUnknown(data['symbol']!, _symbolMeta),
      );
    } else if (isInserting) {
      context.missing(_symbolMeta);
    }
    if (data.containsKey('minor_unit_factor')) {
      context.handle(
        _minorUnitFactorMeta,
        minorUnitFactor.isAcceptableOrUnknown(
          data['minor_unit_factor']!,
          _minorUnitFactorMeta,
        ),
      );
    }
    if (data.containsKey('is_default')) {
      context.handle(
        _isDefaultMeta,
        isDefault.isAcceptableOrUnknown(data['is_default']!, _isDefaultMeta),
      );
    }
    if (data.containsKey('active')) {
      context.handle(
        _activeMeta,
        active.isAcceptableOrUnknown(data['active']!, _activeMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uuid};
  @override
  CurrencyRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CurrencyRow(
      uuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uuid'],
      )!,
      ownerId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}owner_id'],
      )!,
      syncSeq: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sync_seq'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      syncScope: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sync_scope'],
      )!,
      code: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}code'],
      )!,
      symbol: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}symbol'],
      )!,
      minorUnitFactor: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}minor_unit_factor'],
      )!,
      isDefault: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_default'],
      )!,
      active: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}active'],
      )!,
    );
  }

  @override
  $CurrenciesTable createAlias(String alias) {
    return $CurrenciesTable(attachedDatabase, alias);
  }
}

class CurrencyRow extends DataClass implements Insertable<CurrencyRow> {
  /// Client-generated UUIDv7 primary key (never AUTOINCREMENT).
  final String uuid;

  /// Single-user placeholder; re-keyed on future cloud sign-in.
  final String ownerId;

  /// Monotonic server cursor watermark.
  final int syncSeq;

  /// Last modification timestamp in epoch milliseconds.
  final int updatedAt;

  /// Soft-delete tombstone in epoch milliseconds (`null` = live row).
  final int? deletedAt;

  /// `'local_only'` | `'cloud_private'`.
  final String syncScope;
  final String code;
  final String symbol;
  final int minorUnitFactor;
  final bool isDefault;
  final bool active;
  const CurrencyRow({
    required this.uuid,
    required this.ownerId,
    required this.syncSeq,
    required this.updatedAt,
    this.deletedAt,
    required this.syncScope,
    required this.code,
    required this.symbol,
    required this.minorUnitFactor,
    required this.isDefault,
    required this.active,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uuid'] = Variable<String>(uuid);
    map['owner_id'] = Variable<String>(ownerId);
    map['sync_seq'] = Variable<int>(syncSeq);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['sync_scope'] = Variable<String>(syncScope);
    map['code'] = Variable<String>(code);
    map['symbol'] = Variable<String>(symbol);
    map['minor_unit_factor'] = Variable<int>(minorUnitFactor);
    map['is_default'] = Variable<bool>(isDefault);
    map['active'] = Variable<bool>(active);
    return map;
  }

  CurrenciesCompanion toCompanion(bool nullToAbsent) {
    return CurrenciesCompanion(
      uuid: Value(uuid),
      ownerId: Value(ownerId),
      syncSeq: Value(syncSeq),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      syncScope: Value(syncScope),
      code: Value(code),
      symbol: Value(symbol),
      minorUnitFactor: Value(minorUnitFactor),
      isDefault: Value(isDefault),
      active: Value(active),
    );
  }

  factory CurrencyRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CurrencyRow(
      uuid: serializer.fromJson<String>(json['uuid']),
      ownerId: serializer.fromJson<String>(json['ownerId']),
      syncSeq: serializer.fromJson<int>(json['syncSeq']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      deletedAt: serializer.fromJson<int?>(json['deletedAt']),
      syncScope: serializer.fromJson<String>(json['syncScope']),
      code: serializer.fromJson<String>(json['code']),
      symbol: serializer.fromJson<String>(json['symbol']),
      minorUnitFactor: serializer.fromJson<int>(json['minorUnitFactor']),
      isDefault: serializer.fromJson<bool>(json['isDefault']),
      active: serializer.fromJson<bool>(json['active']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uuid': serializer.toJson<String>(uuid),
      'ownerId': serializer.toJson<String>(ownerId),
      'syncSeq': serializer.toJson<int>(syncSeq),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'deletedAt': serializer.toJson<int?>(deletedAt),
      'syncScope': serializer.toJson<String>(syncScope),
      'code': serializer.toJson<String>(code),
      'symbol': serializer.toJson<String>(symbol),
      'minorUnitFactor': serializer.toJson<int>(minorUnitFactor),
      'isDefault': serializer.toJson<bool>(isDefault),
      'active': serializer.toJson<bool>(active),
    };
  }

  CurrencyRow copyWith({
    String? uuid,
    String? ownerId,
    int? syncSeq,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    String? syncScope,
    String? code,
    String? symbol,
    int? minorUnitFactor,
    bool? isDefault,
    bool? active,
  }) => CurrencyRow(
    uuid: uuid ?? this.uuid,
    ownerId: ownerId ?? this.ownerId,
    syncSeq: syncSeq ?? this.syncSeq,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    syncScope: syncScope ?? this.syncScope,
    code: code ?? this.code,
    symbol: symbol ?? this.symbol,
    minorUnitFactor: minorUnitFactor ?? this.minorUnitFactor,
    isDefault: isDefault ?? this.isDefault,
    active: active ?? this.active,
  );
  CurrencyRow copyWithCompanion(CurrenciesCompanion data) {
    return CurrencyRow(
      uuid: data.uuid.present ? data.uuid.value : this.uuid,
      ownerId: data.ownerId.present ? data.ownerId.value : this.ownerId,
      syncSeq: data.syncSeq.present ? data.syncSeq.value : this.syncSeq,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      syncScope: data.syncScope.present ? data.syncScope.value : this.syncScope,
      code: data.code.present ? data.code.value : this.code,
      symbol: data.symbol.present ? data.symbol.value : this.symbol,
      minorUnitFactor: data.minorUnitFactor.present
          ? data.minorUnitFactor.value
          : this.minorUnitFactor,
      isDefault: data.isDefault.present ? data.isDefault.value : this.isDefault,
      active: data.active.present ? data.active.value : this.active,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CurrencyRow(')
          ..write('uuid: $uuid, ')
          ..write('ownerId: $ownerId, ')
          ..write('syncSeq: $syncSeq, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('syncScope: $syncScope, ')
          ..write('code: $code, ')
          ..write('symbol: $symbol, ')
          ..write('minorUnitFactor: $minorUnitFactor, ')
          ..write('isDefault: $isDefault, ')
          ..write('active: $active')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    uuid,
    ownerId,
    syncSeq,
    updatedAt,
    deletedAt,
    syncScope,
    code,
    symbol,
    minorUnitFactor,
    isDefault,
    active,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CurrencyRow &&
          other.uuid == this.uuid &&
          other.ownerId == this.ownerId &&
          other.syncSeq == this.syncSeq &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.syncScope == this.syncScope &&
          other.code == this.code &&
          other.symbol == this.symbol &&
          other.minorUnitFactor == this.minorUnitFactor &&
          other.isDefault == this.isDefault &&
          other.active == this.active);
}

class CurrenciesCompanion extends UpdateCompanion<CurrencyRow> {
  final Value<String> uuid;
  final Value<String> ownerId;
  final Value<int> syncSeq;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<String> syncScope;
  final Value<String> code;
  final Value<String> symbol;
  final Value<int> minorUnitFactor;
  final Value<bool> isDefault;
  final Value<bool> active;
  final Value<int> rowid;
  const CurrenciesCompanion({
    this.uuid = const Value.absent(),
    this.ownerId = const Value.absent(),
    this.syncSeq = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.syncScope = const Value.absent(),
    this.code = const Value.absent(),
    this.symbol = const Value.absent(),
    this.minorUnitFactor = const Value.absent(),
    this.isDefault = const Value.absent(),
    this.active = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  CurrenciesCompanion.insert({
    required String uuid,
    this.ownerId = const Value.absent(),
    this.syncSeq = const Value.absent(),
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    this.syncScope = const Value.absent(),
    required String code,
    required String symbol,
    this.minorUnitFactor = const Value.absent(),
    this.isDefault = const Value.absent(),
    this.active = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : uuid = Value(uuid),
       updatedAt = Value(updatedAt),
       code = Value(code),
       symbol = Value(symbol);
  static Insertable<CurrencyRow> custom({
    Expression<String>? uuid,
    Expression<String>? ownerId,
    Expression<int>? syncSeq,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<String>? syncScope,
    Expression<String>? code,
    Expression<String>? symbol,
    Expression<int>? minorUnitFactor,
    Expression<bool>? isDefault,
    Expression<bool>? active,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uuid != null) 'uuid': uuid,
      if (ownerId != null) 'owner_id': ownerId,
      if (syncSeq != null) 'sync_seq': syncSeq,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (syncScope != null) 'sync_scope': syncScope,
      if (code != null) 'code': code,
      if (symbol != null) 'symbol': symbol,
      if (minorUnitFactor != null) 'minor_unit_factor': minorUnitFactor,
      if (isDefault != null) 'is_default': isDefault,
      if (active != null) 'active': active,
      if (rowid != null) 'rowid': rowid,
    });
  }

  CurrenciesCompanion copyWith({
    Value<String>? uuid,
    Value<String>? ownerId,
    Value<int>? syncSeq,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<String>? syncScope,
    Value<String>? code,
    Value<String>? symbol,
    Value<int>? minorUnitFactor,
    Value<bool>? isDefault,
    Value<bool>? active,
    Value<int>? rowid,
  }) {
    return CurrenciesCompanion(
      uuid: uuid ?? this.uuid,
      ownerId: ownerId ?? this.ownerId,
      syncSeq: syncSeq ?? this.syncSeq,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      syncScope: syncScope ?? this.syncScope,
      code: code ?? this.code,
      symbol: symbol ?? this.symbol,
      minorUnitFactor: minorUnitFactor ?? this.minorUnitFactor,
      isDefault: isDefault ?? this.isDefault,
      active: active ?? this.active,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uuid.present) {
      map['uuid'] = Variable<String>(uuid.value);
    }
    if (ownerId.present) {
      map['owner_id'] = Variable<String>(ownerId.value);
    }
    if (syncSeq.present) {
      map['sync_seq'] = Variable<int>(syncSeq.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (syncScope.present) {
      map['sync_scope'] = Variable<String>(syncScope.value);
    }
    if (code.present) {
      map['code'] = Variable<String>(code.value);
    }
    if (symbol.present) {
      map['symbol'] = Variable<String>(symbol.value);
    }
    if (minorUnitFactor.present) {
      map['minor_unit_factor'] = Variable<int>(minorUnitFactor.value);
    }
    if (isDefault.present) {
      map['is_default'] = Variable<bool>(isDefault.value);
    }
    if (active.present) {
      map['active'] = Variable<bool>(active.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CurrenciesCompanion(')
          ..write('uuid: $uuid, ')
          ..write('ownerId: $ownerId, ')
          ..write('syncSeq: $syncSeq, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('syncScope: $syncScope, ')
          ..write('code: $code, ')
          ..write('symbol: $symbol, ')
          ..write('minorUnitFactor: $minorUnitFactor, ')
          ..write('isDefault: $isDefault, ')
          ..write('active: $active, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AccountGroupsTable extends AccountGroups
    with TableInfo<$AccountGroupsTable, AccountGroupRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AccountGroupsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uuidMeta = const VerificationMeta('uuid');
  @override
  late final GeneratedColumn<String> uuid = GeneratedColumn<String>(
    'uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ownerIdMeta = const VerificationMeta(
    'ownerId',
  );
  @override
  late final GeneratedColumn<String> ownerId = GeneratedColumn<String>(
    'owner_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('local'),
  );
  static const VerificationMeta _syncSeqMeta = const VerificationMeta(
    'syncSeq',
  );
  @override
  late final GeneratedColumn<int> syncSeq = GeneratedColumn<int>(
    'sync_seq',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _syncScopeMeta = const VerificationMeta(
    'syncScope',
  );
  @override
  late final GeneratedColumn<String> syncScope = GeneratedColumn<String>(
    'sync_scope',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('cloud_private'),
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _natureMeta = const VerificationMeta('nature');
  @override
  late final GeneratedColumn<String> nature = GeneratedColumn<String>(
    'nature',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  List<GeneratedColumn> get $columns => [
    uuid,
    ownerId,
    syncSeq,
    updatedAt,
    deletedAt,
    syncScope,
    name,
    nature,
    sortOrder,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'account_groups';
  @override
  VerificationContext validateIntegrity(
    Insertable<AccountGroupRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uuid')) {
      context.handle(
        _uuidMeta,
        uuid.isAcceptableOrUnknown(data['uuid']!, _uuidMeta),
      );
    } else if (isInserting) {
      context.missing(_uuidMeta);
    }
    if (data.containsKey('owner_id')) {
      context.handle(
        _ownerIdMeta,
        ownerId.isAcceptableOrUnknown(data['owner_id']!, _ownerIdMeta),
      );
    }
    if (data.containsKey('sync_seq')) {
      context.handle(
        _syncSeqMeta,
        syncSeq.isAcceptableOrUnknown(data['sync_seq']!, _syncSeqMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('sync_scope')) {
      context.handle(
        _syncScopeMeta,
        syncScope.isAcceptableOrUnknown(data['sync_scope']!, _syncScopeMeta),
      );
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('nature')) {
      context.handle(
        _natureMeta,
        nature.isAcceptableOrUnknown(data['nature']!, _natureMeta),
      );
    } else if (isInserting) {
      context.missing(_natureMeta);
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uuid};
  @override
  AccountGroupRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AccountGroupRow(
      uuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uuid'],
      )!,
      ownerId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}owner_id'],
      )!,
      syncSeq: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sync_seq'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      syncScope: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sync_scope'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      nature: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}nature'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
    );
  }

  @override
  $AccountGroupsTable createAlias(String alias) {
    return $AccountGroupsTable(attachedDatabase, alias);
  }
}

class AccountGroupRow extends DataClass implements Insertable<AccountGroupRow> {
  /// Client-generated UUIDv7 primary key (never AUTOINCREMENT).
  final String uuid;

  /// Single-user placeholder; re-keyed on future cloud sign-in.
  final String ownerId;

  /// Monotonic server cursor watermark.
  final int syncSeq;

  /// Last modification timestamp in epoch milliseconds.
  final int updatedAt;

  /// Soft-delete tombstone in epoch milliseconds (`null` = live row).
  final int? deletedAt;

  /// `'local_only'` | `'cloud_private'`.
  final String syncScope;
  final String name;
  final String nature;
  final int sortOrder;
  const AccountGroupRow({
    required this.uuid,
    required this.ownerId,
    required this.syncSeq,
    required this.updatedAt,
    this.deletedAt,
    required this.syncScope,
    required this.name,
    required this.nature,
    required this.sortOrder,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uuid'] = Variable<String>(uuid);
    map['owner_id'] = Variable<String>(ownerId);
    map['sync_seq'] = Variable<int>(syncSeq);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['sync_scope'] = Variable<String>(syncScope);
    map['name'] = Variable<String>(name);
    map['nature'] = Variable<String>(nature);
    map['sort_order'] = Variable<int>(sortOrder);
    return map;
  }

  AccountGroupsCompanion toCompanion(bool nullToAbsent) {
    return AccountGroupsCompanion(
      uuid: Value(uuid),
      ownerId: Value(ownerId),
      syncSeq: Value(syncSeq),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      syncScope: Value(syncScope),
      name: Value(name),
      nature: Value(nature),
      sortOrder: Value(sortOrder),
    );
  }

  factory AccountGroupRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AccountGroupRow(
      uuid: serializer.fromJson<String>(json['uuid']),
      ownerId: serializer.fromJson<String>(json['ownerId']),
      syncSeq: serializer.fromJson<int>(json['syncSeq']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      deletedAt: serializer.fromJson<int?>(json['deletedAt']),
      syncScope: serializer.fromJson<String>(json['syncScope']),
      name: serializer.fromJson<String>(json['name']),
      nature: serializer.fromJson<String>(json['nature']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uuid': serializer.toJson<String>(uuid),
      'ownerId': serializer.toJson<String>(ownerId),
      'syncSeq': serializer.toJson<int>(syncSeq),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'deletedAt': serializer.toJson<int?>(deletedAt),
      'syncScope': serializer.toJson<String>(syncScope),
      'name': serializer.toJson<String>(name),
      'nature': serializer.toJson<String>(nature),
      'sortOrder': serializer.toJson<int>(sortOrder),
    };
  }

  AccountGroupRow copyWith({
    String? uuid,
    String? ownerId,
    int? syncSeq,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    String? syncScope,
    String? name,
    String? nature,
    int? sortOrder,
  }) => AccountGroupRow(
    uuid: uuid ?? this.uuid,
    ownerId: ownerId ?? this.ownerId,
    syncSeq: syncSeq ?? this.syncSeq,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    syncScope: syncScope ?? this.syncScope,
    name: name ?? this.name,
    nature: nature ?? this.nature,
    sortOrder: sortOrder ?? this.sortOrder,
  );
  AccountGroupRow copyWithCompanion(AccountGroupsCompanion data) {
    return AccountGroupRow(
      uuid: data.uuid.present ? data.uuid.value : this.uuid,
      ownerId: data.ownerId.present ? data.ownerId.value : this.ownerId,
      syncSeq: data.syncSeq.present ? data.syncSeq.value : this.syncSeq,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      syncScope: data.syncScope.present ? data.syncScope.value : this.syncScope,
      name: data.name.present ? data.name.value : this.name,
      nature: data.nature.present ? data.nature.value : this.nature,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AccountGroupRow(')
          ..write('uuid: $uuid, ')
          ..write('ownerId: $ownerId, ')
          ..write('syncSeq: $syncSeq, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('syncScope: $syncScope, ')
          ..write('name: $name, ')
          ..write('nature: $nature, ')
          ..write('sortOrder: $sortOrder')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    uuid,
    ownerId,
    syncSeq,
    updatedAt,
    deletedAt,
    syncScope,
    name,
    nature,
    sortOrder,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AccountGroupRow &&
          other.uuid == this.uuid &&
          other.ownerId == this.ownerId &&
          other.syncSeq == this.syncSeq &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.syncScope == this.syncScope &&
          other.name == this.name &&
          other.nature == this.nature &&
          other.sortOrder == this.sortOrder);
}

class AccountGroupsCompanion extends UpdateCompanion<AccountGroupRow> {
  final Value<String> uuid;
  final Value<String> ownerId;
  final Value<int> syncSeq;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<String> syncScope;
  final Value<String> name;
  final Value<String> nature;
  final Value<int> sortOrder;
  final Value<int> rowid;
  const AccountGroupsCompanion({
    this.uuid = const Value.absent(),
    this.ownerId = const Value.absent(),
    this.syncSeq = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.syncScope = const Value.absent(),
    this.name = const Value.absent(),
    this.nature = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AccountGroupsCompanion.insert({
    required String uuid,
    this.ownerId = const Value.absent(),
    this.syncSeq = const Value.absent(),
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    this.syncScope = const Value.absent(),
    required String name,
    required String nature,
    this.sortOrder = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : uuid = Value(uuid),
       updatedAt = Value(updatedAt),
       name = Value(name),
       nature = Value(nature);
  static Insertable<AccountGroupRow> custom({
    Expression<String>? uuid,
    Expression<String>? ownerId,
    Expression<int>? syncSeq,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<String>? syncScope,
    Expression<String>? name,
    Expression<String>? nature,
    Expression<int>? sortOrder,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uuid != null) 'uuid': uuid,
      if (ownerId != null) 'owner_id': ownerId,
      if (syncSeq != null) 'sync_seq': syncSeq,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (syncScope != null) 'sync_scope': syncScope,
      if (name != null) 'name': name,
      if (nature != null) 'nature': nature,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AccountGroupsCompanion copyWith({
    Value<String>? uuid,
    Value<String>? ownerId,
    Value<int>? syncSeq,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<String>? syncScope,
    Value<String>? name,
    Value<String>? nature,
    Value<int>? sortOrder,
    Value<int>? rowid,
  }) {
    return AccountGroupsCompanion(
      uuid: uuid ?? this.uuid,
      ownerId: ownerId ?? this.ownerId,
      syncSeq: syncSeq ?? this.syncSeq,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      syncScope: syncScope ?? this.syncScope,
      name: name ?? this.name,
      nature: nature ?? this.nature,
      sortOrder: sortOrder ?? this.sortOrder,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uuid.present) {
      map['uuid'] = Variable<String>(uuid.value);
    }
    if (ownerId.present) {
      map['owner_id'] = Variable<String>(ownerId.value);
    }
    if (syncSeq.present) {
      map['sync_seq'] = Variable<int>(syncSeq.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (syncScope.present) {
      map['sync_scope'] = Variable<String>(syncScope.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (nature.present) {
      map['nature'] = Variable<String>(nature.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AccountGroupsCompanion(')
          ..write('uuid: $uuid, ')
          ..write('ownerId: $ownerId, ')
          ..write('syncSeq: $syncSeq, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('syncScope: $syncScope, ')
          ..write('name: $name, ')
          ..write('nature: $nature, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ProvidersTable extends Providers
    with TableInfo<$ProvidersTable, ProviderRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ProvidersTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uuidMeta = const VerificationMeta('uuid');
  @override
  late final GeneratedColumn<String> uuid = GeneratedColumn<String>(
    'uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ownerIdMeta = const VerificationMeta(
    'ownerId',
  );
  @override
  late final GeneratedColumn<String> ownerId = GeneratedColumn<String>(
    'owner_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('local'),
  );
  static const VerificationMeta _syncSeqMeta = const VerificationMeta(
    'syncSeq',
  );
  @override
  late final GeneratedColumn<int> syncSeq = GeneratedColumn<int>(
    'sync_seq',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _syncScopeMeta = const VerificationMeta(
    'syncScope',
  );
  @override
  late final GeneratedColumn<String> syncScope = GeneratedColumn<String>(
    'sync_scope',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('cloud_private'),
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _iconKeyMeta = const VerificationMeta(
    'iconKey',
  );
  @override
  late final GeneratedColumn<String> iconKey = GeneratedColumn<String>(
    'icon_key',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _colorHexMeta = const VerificationMeta(
    'colorHex',
  );
  @override
  late final GeneratedColumn<String> colorHex = GeneratedColumn<String>(
    'color_hex',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _archivedMeta = const VerificationMeta(
    'archived',
  );
  @override
  late final GeneratedColumn<bool> archived = GeneratedColumn<bool>(
    'archived',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("archived" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    uuid,
    ownerId,
    syncSeq,
    updatedAt,
    deletedAt,
    syncScope,
    name,
    iconKey,
    colorHex,
    archived,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'providers';
  @override
  VerificationContext validateIntegrity(
    Insertable<ProviderRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uuid')) {
      context.handle(
        _uuidMeta,
        uuid.isAcceptableOrUnknown(data['uuid']!, _uuidMeta),
      );
    } else if (isInserting) {
      context.missing(_uuidMeta);
    }
    if (data.containsKey('owner_id')) {
      context.handle(
        _ownerIdMeta,
        ownerId.isAcceptableOrUnknown(data['owner_id']!, _ownerIdMeta),
      );
    }
    if (data.containsKey('sync_seq')) {
      context.handle(
        _syncSeqMeta,
        syncSeq.isAcceptableOrUnknown(data['sync_seq']!, _syncSeqMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('sync_scope')) {
      context.handle(
        _syncScopeMeta,
        syncScope.isAcceptableOrUnknown(data['sync_scope']!, _syncScopeMeta),
      );
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('icon_key')) {
      context.handle(
        _iconKeyMeta,
        iconKey.isAcceptableOrUnknown(data['icon_key']!, _iconKeyMeta),
      );
    }
    if (data.containsKey('color_hex')) {
      context.handle(
        _colorHexMeta,
        colorHex.isAcceptableOrUnknown(data['color_hex']!, _colorHexMeta),
      );
    }
    if (data.containsKey('archived')) {
      context.handle(
        _archivedMeta,
        archived.isAcceptableOrUnknown(data['archived']!, _archivedMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uuid};
  @override
  ProviderRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ProviderRow(
      uuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uuid'],
      )!,
      ownerId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}owner_id'],
      )!,
      syncSeq: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sync_seq'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      syncScope: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sync_scope'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      iconKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}icon_key'],
      ),
      colorHex: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}color_hex'],
      ),
      archived: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}archived'],
      )!,
    );
  }

  @override
  $ProvidersTable createAlias(String alias) {
    return $ProvidersTable(attachedDatabase, alias);
  }
}

class ProviderRow extends DataClass implements Insertable<ProviderRow> {
  /// Client-generated UUIDv7 primary key (never AUTOINCREMENT).
  final String uuid;

  /// Single-user placeholder; re-keyed on future cloud sign-in.
  final String ownerId;

  /// Monotonic server cursor watermark.
  final int syncSeq;

  /// Last modification timestamp in epoch milliseconds.
  final int updatedAt;

  /// Soft-delete tombstone in epoch milliseconds (`null` = live row).
  final int? deletedAt;

  /// `'local_only'` | `'cloud_private'`.
  final String syncScope;
  final String name;
  final String? iconKey;
  final String? colorHex;
  final bool archived;
  const ProviderRow({
    required this.uuid,
    required this.ownerId,
    required this.syncSeq,
    required this.updatedAt,
    this.deletedAt,
    required this.syncScope,
    required this.name,
    this.iconKey,
    this.colorHex,
    required this.archived,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uuid'] = Variable<String>(uuid);
    map['owner_id'] = Variable<String>(ownerId);
    map['sync_seq'] = Variable<int>(syncSeq);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['sync_scope'] = Variable<String>(syncScope);
    map['name'] = Variable<String>(name);
    if (!nullToAbsent || iconKey != null) {
      map['icon_key'] = Variable<String>(iconKey);
    }
    if (!nullToAbsent || colorHex != null) {
      map['color_hex'] = Variable<String>(colorHex);
    }
    map['archived'] = Variable<bool>(archived);
    return map;
  }

  ProvidersCompanion toCompanion(bool nullToAbsent) {
    return ProvidersCompanion(
      uuid: Value(uuid),
      ownerId: Value(ownerId),
      syncSeq: Value(syncSeq),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      syncScope: Value(syncScope),
      name: Value(name),
      iconKey: iconKey == null && nullToAbsent
          ? const Value.absent()
          : Value(iconKey),
      colorHex: colorHex == null && nullToAbsent
          ? const Value.absent()
          : Value(colorHex),
      archived: Value(archived),
    );
  }

  factory ProviderRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ProviderRow(
      uuid: serializer.fromJson<String>(json['uuid']),
      ownerId: serializer.fromJson<String>(json['ownerId']),
      syncSeq: serializer.fromJson<int>(json['syncSeq']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      deletedAt: serializer.fromJson<int?>(json['deletedAt']),
      syncScope: serializer.fromJson<String>(json['syncScope']),
      name: serializer.fromJson<String>(json['name']),
      iconKey: serializer.fromJson<String?>(json['iconKey']),
      colorHex: serializer.fromJson<String?>(json['colorHex']),
      archived: serializer.fromJson<bool>(json['archived']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uuid': serializer.toJson<String>(uuid),
      'ownerId': serializer.toJson<String>(ownerId),
      'syncSeq': serializer.toJson<int>(syncSeq),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'deletedAt': serializer.toJson<int?>(deletedAt),
      'syncScope': serializer.toJson<String>(syncScope),
      'name': serializer.toJson<String>(name),
      'iconKey': serializer.toJson<String?>(iconKey),
      'colorHex': serializer.toJson<String?>(colorHex),
      'archived': serializer.toJson<bool>(archived),
    };
  }

  ProviderRow copyWith({
    String? uuid,
    String? ownerId,
    int? syncSeq,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    String? syncScope,
    String? name,
    Value<String?> iconKey = const Value.absent(),
    Value<String?> colorHex = const Value.absent(),
    bool? archived,
  }) => ProviderRow(
    uuid: uuid ?? this.uuid,
    ownerId: ownerId ?? this.ownerId,
    syncSeq: syncSeq ?? this.syncSeq,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    syncScope: syncScope ?? this.syncScope,
    name: name ?? this.name,
    iconKey: iconKey.present ? iconKey.value : this.iconKey,
    colorHex: colorHex.present ? colorHex.value : this.colorHex,
    archived: archived ?? this.archived,
  );
  ProviderRow copyWithCompanion(ProvidersCompanion data) {
    return ProviderRow(
      uuid: data.uuid.present ? data.uuid.value : this.uuid,
      ownerId: data.ownerId.present ? data.ownerId.value : this.ownerId,
      syncSeq: data.syncSeq.present ? data.syncSeq.value : this.syncSeq,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      syncScope: data.syncScope.present ? data.syncScope.value : this.syncScope,
      name: data.name.present ? data.name.value : this.name,
      iconKey: data.iconKey.present ? data.iconKey.value : this.iconKey,
      colorHex: data.colorHex.present ? data.colorHex.value : this.colorHex,
      archived: data.archived.present ? data.archived.value : this.archived,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ProviderRow(')
          ..write('uuid: $uuid, ')
          ..write('ownerId: $ownerId, ')
          ..write('syncSeq: $syncSeq, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('syncScope: $syncScope, ')
          ..write('name: $name, ')
          ..write('iconKey: $iconKey, ')
          ..write('colorHex: $colorHex, ')
          ..write('archived: $archived')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    uuid,
    ownerId,
    syncSeq,
    updatedAt,
    deletedAt,
    syncScope,
    name,
    iconKey,
    colorHex,
    archived,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ProviderRow &&
          other.uuid == this.uuid &&
          other.ownerId == this.ownerId &&
          other.syncSeq == this.syncSeq &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.syncScope == this.syncScope &&
          other.name == this.name &&
          other.iconKey == this.iconKey &&
          other.colorHex == this.colorHex &&
          other.archived == this.archived);
}

class ProvidersCompanion extends UpdateCompanion<ProviderRow> {
  final Value<String> uuid;
  final Value<String> ownerId;
  final Value<int> syncSeq;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<String> syncScope;
  final Value<String> name;
  final Value<String?> iconKey;
  final Value<String?> colorHex;
  final Value<bool> archived;
  final Value<int> rowid;
  const ProvidersCompanion({
    this.uuid = const Value.absent(),
    this.ownerId = const Value.absent(),
    this.syncSeq = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.syncScope = const Value.absent(),
    this.name = const Value.absent(),
    this.iconKey = const Value.absent(),
    this.colorHex = const Value.absent(),
    this.archived = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ProvidersCompanion.insert({
    required String uuid,
    this.ownerId = const Value.absent(),
    this.syncSeq = const Value.absent(),
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    this.syncScope = const Value.absent(),
    required String name,
    this.iconKey = const Value.absent(),
    this.colorHex = const Value.absent(),
    this.archived = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : uuid = Value(uuid),
       updatedAt = Value(updatedAt),
       name = Value(name);
  static Insertable<ProviderRow> custom({
    Expression<String>? uuid,
    Expression<String>? ownerId,
    Expression<int>? syncSeq,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<String>? syncScope,
    Expression<String>? name,
    Expression<String>? iconKey,
    Expression<String>? colorHex,
    Expression<bool>? archived,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uuid != null) 'uuid': uuid,
      if (ownerId != null) 'owner_id': ownerId,
      if (syncSeq != null) 'sync_seq': syncSeq,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (syncScope != null) 'sync_scope': syncScope,
      if (name != null) 'name': name,
      if (iconKey != null) 'icon_key': iconKey,
      if (colorHex != null) 'color_hex': colorHex,
      if (archived != null) 'archived': archived,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ProvidersCompanion copyWith({
    Value<String>? uuid,
    Value<String>? ownerId,
    Value<int>? syncSeq,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<String>? syncScope,
    Value<String>? name,
    Value<String?>? iconKey,
    Value<String?>? colorHex,
    Value<bool>? archived,
    Value<int>? rowid,
  }) {
    return ProvidersCompanion(
      uuid: uuid ?? this.uuid,
      ownerId: ownerId ?? this.ownerId,
      syncSeq: syncSeq ?? this.syncSeq,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      syncScope: syncScope ?? this.syncScope,
      name: name ?? this.name,
      iconKey: iconKey ?? this.iconKey,
      colorHex: colorHex ?? this.colorHex,
      archived: archived ?? this.archived,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uuid.present) {
      map['uuid'] = Variable<String>(uuid.value);
    }
    if (ownerId.present) {
      map['owner_id'] = Variable<String>(ownerId.value);
    }
    if (syncSeq.present) {
      map['sync_seq'] = Variable<int>(syncSeq.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (syncScope.present) {
      map['sync_scope'] = Variable<String>(syncScope.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (iconKey.present) {
      map['icon_key'] = Variable<String>(iconKey.value);
    }
    if (colorHex.present) {
      map['color_hex'] = Variable<String>(colorHex.value);
    }
    if (archived.present) {
      map['archived'] = Variable<bool>(archived.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ProvidersCompanion(')
          ..write('uuid: $uuid, ')
          ..write('ownerId: $ownerId, ')
          ..write('syncSeq: $syncSeq, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('syncScope: $syncScope, ')
          ..write('name: $name, ')
          ..write('iconKey: $iconKey, ')
          ..write('colorHex: $colorHex, ')
          ..write('archived: $archived, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AccountsTable extends Accounts
    with TableInfo<$AccountsTable, AccountRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AccountsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uuidMeta = const VerificationMeta('uuid');
  @override
  late final GeneratedColumn<String> uuid = GeneratedColumn<String>(
    'uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ownerIdMeta = const VerificationMeta(
    'ownerId',
  );
  @override
  late final GeneratedColumn<String> ownerId = GeneratedColumn<String>(
    'owner_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('local'),
  );
  static const VerificationMeta _syncSeqMeta = const VerificationMeta(
    'syncSeq',
  );
  @override
  late final GeneratedColumn<int> syncSeq = GeneratedColumn<int>(
    'sync_seq',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _syncScopeMeta = const VerificationMeta(
    'syncScope',
  );
  @override
  late final GeneratedColumn<String> syncScope = GeneratedColumn<String>(
    'sync_scope',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('cloud_private'),
  );
  static const VerificationMeta _parentUuidMeta = const VerificationMeta(
    'parentUuid',
  );
  @override
  late final GeneratedColumn<String> parentUuid = GeneratedColumn<String>(
    'parent_uuid',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES accounts (uuid) ON DELETE SET NULL',
    ),
  );
  static const VerificationMeta _providerUuidMeta = const VerificationMeta(
    'providerUuid',
  );
  @override
  late final GeneratedColumn<String> providerUuid = GeneratedColumn<String>(
    'provider_uuid',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES providers (uuid) ON DELETE RESTRICT',
    ),
  );
  static const VerificationMeta _accountGroupUuidMeta = const VerificationMeta(
    'accountGroupUuid',
  );
  @override
  late final GeneratedColumn<String> accountGroupUuid = GeneratedColumn<String>(
    'account_group_uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES account_groups (uuid) ON DELETE RESTRICT',
    ),
  );
  static const VerificationMeta _currencyCodeMeta = const VerificationMeta(
    'currencyCode',
  );
  @override
  late final GeneratedColumn<String> currencyCode = GeneratedColumn<String>(
    'currency_code',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES currencies (code) ON DELETE RESTRICT',
    ),
  );
  static const VerificationMeta _codeMeta = const VerificationMeta('code');
  @override
  late final GeneratedColumn<String> code = GeneratedColumn<String>(
    'code',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _natureMeta = const VerificationMeta('nature');
  @override
  late final GeneratedColumn<String> nature = GeneratedColumn<String>(
    'nature',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _taxTagMeta = const VerificationMeta('taxTag');
  @override
  late final GeneratedColumn<String> taxTag = GeneratedColumn<String>(
    'tax_tag',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('none'),
  );
  static const VerificationMeta _creditLimitMinorMeta = const VerificationMeta(
    'creditLimitMinor',
  );
  @override
  late final GeneratedColumn<int> creditLimitMinor = GeneratedColumn<int>(
    'credit_limit_minor',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _statementDayMeta = const VerificationMeta(
    'statementDay',
  );
  @override
  late final GeneratedColumn<int> statementDay = GeneratedColumn<int>(
    'statement_day',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _dueDayMeta = const VerificationMeta('dueDay');
  @override
  late final GeneratedColumn<int> dueDay = GeneratedColumn<int>(
    'due_day',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _iconKeyMeta = const VerificationMeta(
    'iconKey',
  );
  @override
  late final GeneratedColumn<String> iconKey = GeneratedColumn<String>(
    'icon_key',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _colorHexMeta = const VerificationMeta(
    'colorHex',
  );
  @override
  late final GeneratedColumn<String> colorHex = GeneratedColumn<String>(
    'color_hex',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastFourDigitsMeta = const VerificationMeta(
    'lastFourDigits',
  );
  @override
  late final GeneratedColumn<String> lastFourDigits = GeneratedColumn<String>(
    'last_four_digits',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _matchKeywordsJsonMeta = const VerificationMeta(
    'matchKeywordsJson',
  );
  @override
  late final GeneratedColumn<String> matchKeywordsJson =
      GeneratedColumn<String>(
        'match_keywords_json',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _showOnHomeMeta = const VerificationMeta(
    'showOnHome',
  );
  @override
  late final GeneratedColumn<bool> showOnHome = GeneratedColumn<bool>(
    'show_on_home',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("show_on_home" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _isSystemMeta = const VerificationMeta(
    'isSystem',
  );
  @override
  late final GeneratedColumn<bool> isSystem = GeneratedColumn<bool>(
    'is_system',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_system" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _archivedMeta = const VerificationMeta(
    'archived',
  );
  @override
  late final GeneratedColumn<bool> archived = GeneratedColumn<bool>(
    'archived',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("archived" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    uuid,
    ownerId,
    syncSeq,
    updatedAt,
    deletedAt,
    syncScope,
    parentUuid,
    providerUuid,
    accountGroupUuid,
    currencyCode,
    code,
    name,
    nature,
    taxTag,
    creditLimitMinor,
    statementDay,
    dueDay,
    iconKey,
    colorHex,
    lastFourDigits,
    matchKeywordsJson,
    showOnHome,
    sortOrder,
    isSystem,
    archived,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'accounts';
  @override
  VerificationContext validateIntegrity(
    Insertable<AccountRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uuid')) {
      context.handle(
        _uuidMeta,
        uuid.isAcceptableOrUnknown(data['uuid']!, _uuidMeta),
      );
    } else if (isInserting) {
      context.missing(_uuidMeta);
    }
    if (data.containsKey('owner_id')) {
      context.handle(
        _ownerIdMeta,
        ownerId.isAcceptableOrUnknown(data['owner_id']!, _ownerIdMeta),
      );
    }
    if (data.containsKey('sync_seq')) {
      context.handle(
        _syncSeqMeta,
        syncSeq.isAcceptableOrUnknown(data['sync_seq']!, _syncSeqMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('sync_scope')) {
      context.handle(
        _syncScopeMeta,
        syncScope.isAcceptableOrUnknown(data['sync_scope']!, _syncScopeMeta),
      );
    }
    if (data.containsKey('parent_uuid')) {
      context.handle(
        _parentUuidMeta,
        parentUuid.isAcceptableOrUnknown(data['parent_uuid']!, _parentUuidMeta),
      );
    }
    if (data.containsKey('provider_uuid')) {
      context.handle(
        _providerUuidMeta,
        providerUuid.isAcceptableOrUnknown(
          data['provider_uuid']!,
          _providerUuidMeta,
        ),
      );
    }
    if (data.containsKey('account_group_uuid')) {
      context.handle(
        _accountGroupUuidMeta,
        accountGroupUuid.isAcceptableOrUnknown(
          data['account_group_uuid']!,
          _accountGroupUuidMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_accountGroupUuidMeta);
    }
    if (data.containsKey('currency_code')) {
      context.handle(
        _currencyCodeMeta,
        currencyCode.isAcceptableOrUnknown(
          data['currency_code']!,
          _currencyCodeMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_currencyCodeMeta);
    }
    if (data.containsKey('code')) {
      context.handle(
        _codeMeta,
        code.isAcceptableOrUnknown(data['code']!, _codeMeta),
      );
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('nature')) {
      context.handle(
        _natureMeta,
        nature.isAcceptableOrUnknown(data['nature']!, _natureMeta),
      );
    } else if (isInserting) {
      context.missing(_natureMeta);
    }
    if (data.containsKey('tax_tag')) {
      context.handle(
        _taxTagMeta,
        taxTag.isAcceptableOrUnknown(data['tax_tag']!, _taxTagMeta),
      );
    }
    if (data.containsKey('credit_limit_minor')) {
      context.handle(
        _creditLimitMinorMeta,
        creditLimitMinor.isAcceptableOrUnknown(
          data['credit_limit_minor']!,
          _creditLimitMinorMeta,
        ),
      );
    }
    if (data.containsKey('statement_day')) {
      context.handle(
        _statementDayMeta,
        statementDay.isAcceptableOrUnknown(
          data['statement_day']!,
          _statementDayMeta,
        ),
      );
    }
    if (data.containsKey('due_day')) {
      context.handle(
        _dueDayMeta,
        dueDay.isAcceptableOrUnknown(data['due_day']!, _dueDayMeta),
      );
    }
    if (data.containsKey('icon_key')) {
      context.handle(
        _iconKeyMeta,
        iconKey.isAcceptableOrUnknown(data['icon_key']!, _iconKeyMeta),
      );
    }
    if (data.containsKey('color_hex')) {
      context.handle(
        _colorHexMeta,
        colorHex.isAcceptableOrUnknown(data['color_hex']!, _colorHexMeta),
      );
    }
    if (data.containsKey('last_four_digits')) {
      context.handle(
        _lastFourDigitsMeta,
        lastFourDigits.isAcceptableOrUnknown(
          data['last_four_digits']!,
          _lastFourDigitsMeta,
        ),
      );
    }
    if (data.containsKey('match_keywords_json')) {
      context.handle(
        _matchKeywordsJsonMeta,
        matchKeywordsJson.isAcceptableOrUnknown(
          data['match_keywords_json']!,
          _matchKeywordsJsonMeta,
        ),
      );
    }
    if (data.containsKey('show_on_home')) {
      context.handle(
        _showOnHomeMeta,
        showOnHome.isAcceptableOrUnknown(
          data['show_on_home']!,
          _showOnHomeMeta,
        ),
      );
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    }
    if (data.containsKey('is_system')) {
      context.handle(
        _isSystemMeta,
        isSystem.isAcceptableOrUnknown(data['is_system']!, _isSystemMeta),
      );
    }
    if (data.containsKey('archived')) {
      context.handle(
        _archivedMeta,
        archived.isAcceptableOrUnknown(data['archived']!, _archivedMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uuid};
  @override
  AccountRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AccountRow(
      uuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uuid'],
      )!,
      ownerId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}owner_id'],
      )!,
      syncSeq: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sync_seq'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      syncScope: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sync_scope'],
      )!,
      parentUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}parent_uuid'],
      ),
      providerUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}provider_uuid'],
      ),
      accountGroupUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}account_group_uuid'],
      )!,
      currencyCode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}currency_code'],
      )!,
      code: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}code'],
      ),
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      nature: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}nature'],
      )!,
      taxTag: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tax_tag'],
      )!,
      creditLimitMinor: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}credit_limit_minor'],
      ),
      statementDay: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}statement_day'],
      ),
      dueDay: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}due_day'],
      ),
      iconKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}icon_key'],
      ),
      colorHex: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}color_hex'],
      ),
      lastFourDigits: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_four_digits'],
      ),
      matchKeywordsJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}match_keywords_json'],
      ),
      showOnHome: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}show_on_home'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
      isSystem: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_system'],
      )!,
      archived: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}archived'],
      )!,
    );
  }

  @override
  $AccountsTable createAlias(String alias) {
    return $AccountsTable(attachedDatabase, alias);
  }
}

class AccountRow extends DataClass implements Insertable<AccountRow> {
  /// Client-generated UUIDv7 primary key (never AUTOINCREMENT).
  final String uuid;

  /// Single-user placeholder; re-keyed on future cloud sign-in.
  final String ownerId;

  /// Monotonic server cursor watermark.
  final int syncSeq;

  /// Last modification timestamp in epoch milliseconds.
  final int updatedAt;

  /// Soft-delete tombstone in epoch milliseconds (`null` = live row).
  final int? deletedAt;

  /// `'local_only'` | `'cloud_private'`.
  final String syncScope;
  final String? parentUuid;
  final String? providerUuid;
  final String accountGroupUuid;
  final String currencyCode;
  final String? code;
  final String name;
  final String nature;
  final String taxTag;
  final int? creditLimitMinor;
  final int? statementDay;
  final int? dueDay;
  final String? iconKey;
  final String? colorHex;
  final String? lastFourDigits;
  final String? matchKeywordsJson;
  final bool showOnHome;
  final int sortOrder;
  final bool isSystem;
  final bool archived;
  const AccountRow({
    required this.uuid,
    required this.ownerId,
    required this.syncSeq,
    required this.updatedAt,
    this.deletedAt,
    required this.syncScope,
    this.parentUuid,
    this.providerUuid,
    required this.accountGroupUuid,
    required this.currencyCode,
    this.code,
    required this.name,
    required this.nature,
    required this.taxTag,
    this.creditLimitMinor,
    this.statementDay,
    this.dueDay,
    this.iconKey,
    this.colorHex,
    this.lastFourDigits,
    this.matchKeywordsJson,
    required this.showOnHome,
    required this.sortOrder,
    required this.isSystem,
    required this.archived,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uuid'] = Variable<String>(uuid);
    map['owner_id'] = Variable<String>(ownerId);
    map['sync_seq'] = Variable<int>(syncSeq);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['sync_scope'] = Variable<String>(syncScope);
    if (!nullToAbsent || parentUuid != null) {
      map['parent_uuid'] = Variable<String>(parentUuid);
    }
    if (!nullToAbsent || providerUuid != null) {
      map['provider_uuid'] = Variable<String>(providerUuid);
    }
    map['account_group_uuid'] = Variable<String>(accountGroupUuid);
    map['currency_code'] = Variable<String>(currencyCode);
    if (!nullToAbsent || code != null) {
      map['code'] = Variable<String>(code);
    }
    map['name'] = Variable<String>(name);
    map['nature'] = Variable<String>(nature);
    map['tax_tag'] = Variable<String>(taxTag);
    if (!nullToAbsent || creditLimitMinor != null) {
      map['credit_limit_minor'] = Variable<int>(creditLimitMinor);
    }
    if (!nullToAbsent || statementDay != null) {
      map['statement_day'] = Variable<int>(statementDay);
    }
    if (!nullToAbsent || dueDay != null) {
      map['due_day'] = Variable<int>(dueDay);
    }
    if (!nullToAbsent || iconKey != null) {
      map['icon_key'] = Variable<String>(iconKey);
    }
    if (!nullToAbsent || colorHex != null) {
      map['color_hex'] = Variable<String>(colorHex);
    }
    if (!nullToAbsent || lastFourDigits != null) {
      map['last_four_digits'] = Variable<String>(lastFourDigits);
    }
    if (!nullToAbsent || matchKeywordsJson != null) {
      map['match_keywords_json'] = Variable<String>(matchKeywordsJson);
    }
    map['show_on_home'] = Variable<bool>(showOnHome);
    map['sort_order'] = Variable<int>(sortOrder);
    map['is_system'] = Variable<bool>(isSystem);
    map['archived'] = Variable<bool>(archived);
    return map;
  }

  AccountsCompanion toCompanion(bool nullToAbsent) {
    return AccountsCompanion(
      uuid: Value(uuid),
      ownerId: Value(ownerId),
      syncSeq: Value(syncSeq),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      syncScope: Value(syncScope),
      parentUuid: parentUuid == null && nullToAbsent
          ? const Value.absent()
          : Value(parentUuid),
      providerUuid: providerUuid == null && nullToAbsent
          ? const Value.absent()
          : Value(providerUuid),
      accountGroupUuid: Value(accountGroupUuid),
      currencyCode: Value(currencyCode),
      code: code == null && nullToAbsent ? const Value.absent() : Value(code),
      name: Value(name),
      nature: Value(nature),
      taxTag: Value(taxTag),
      creditLimitMinor: creditLimitMinor == null && nullToAbsent
          ? const Value.absent()
          : Value(creditLimitMinor),
      statementDay: statementDay == null && nullToAbsent
          ? const Value.absent()
          : Value(statementDay),
      dueDay: dueDay == null && nullToAbsent
          ? const Value.absent()
          : Value(dueDay),
      iconKey: iconKey == null && nullToAbsent
          ? const Value.absent()
          : Value(iconKey),
      colorHex: colorHex == null && nullToAbsent
          ? const Value.absent()
          : Value(colorHex),
      lastFourDigits: lastFourDigits == null && nullToAbsent
          ? const Value.absent()
          : Value(lastFourDigits),
      matchKeywordsJson: matchKeywordsJson == null && nullToAbsent
          ? const Value.absent()
          : Value(matchKeywordsJson),
      showOnHome: Value(showOnHome),
      sortOrder: Value(sortOrder),
      isSystem: Value(isSystem),
      archived: Value(archived),
    );
  }

  factory AccountRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AccountRow(
      uuid: serializer.fromJson<String>(json['uuid']),
      ownerId: serializer.fromJson<String>(json['ownerId']),
      syncSeq: serializer.fromJson<int>(json['syncSeq']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      deletedAt: serializer.fromJson<int?>(json['deletedAt']),
      syncScope: serializer.fromJson<String>(json['syncScope']),
      parentUuid: serializer.fromJson<String?>(json['parentUuid']),
      providerUuid: serializer.fromJson<String?>(json['providerUuid']),
      accountGroupUuid: serializer.fromJson<String>(json['accountGroupUuid']),
      currencyCode: serializer.fromJson<String>(json['currencyCode']),
      code: serializer.fromJson<String?>(json['code']),
      name: serializer.fromJson<String>(json['name']),
      nature: serializer.fromJson<String>(json['nature']),
      taxTag: serializer.fromJson<String>(json['taxTag']),
      creditLimitMinor: serializer.fromJson<int?>(json['creditLimitMinor']),
      statementDay: serializer.fromJson<int?>(json['statementDay']),
      dueDay: serializer.fromJson<int?>(json['dueDay']),
      iconKey: serializer.fromJson<String?>(json['iconKey']),
      colorHex: serializer.fromJson<String?>(json['colorHex']),
      lastFourDigits: serializer.fromJson<String?>(json['lastFourDigits']),
      matchKeywordsJson: serializer.fromJson<String?>(
        json['matchKeywordsJson'],
      ),
      showOnHome: serializer.fromJson<bool>(json['showOnHome']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      isSystem: serializer.fromJson<bool>(json['isSystem']),
      archived: serializer.fromJson<bool>(json['archived']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uuid': serializer.toJson<String>(uuid),
      'ownerId': serializer.toJson<String>(ownerId),
      'syncSeq': serializer.toJson<int>(syncSeq),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'deletedAt': serializer.toJson<int?>(deletedAt),
      'syncScope': serializer.toJson<String>(syncScope),
      'parentUuid': serializer.toJson<String?>(parentUuid),
      'providerUuid': serializer.toJson<String?>(providerUuid),
      'accountGroupUuid': serializer.toJson<String>(accountGroupUuid),
      'currencyCode': serializer.toJson<String>(currencyCode),
      'code': serializer.toJson<String?>(code),
      'name': serializer.toJson<String>(name),
      'nature': serializer.toJson<String>(nature),
      'taxTag': serializer.toJson<String>(taxTag),
      'creditLimitMinor': serializer.toJson<int?>(creditLimitMinor),
      'statementDay': serializer.toJson<int?>(statementDay),
      'dueDay': serializer.toJson<int?>(dueDay),
      'iconKey': serializer.toJson<String?>(iconKey),
      'colorHex': serializer.toJson<String?>(colorHex),
      'lastFourDigits': serializer.toJson<String?>(lastFourDigits),
      'matchKeywordsJson': serializer.toJson<String?>(matchKeywordsJson),
      'showOnHome': serializer.toJson<bool>(showOnHome),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'isSystem': serializer.toJson<bool>(isSystem),
      'archived': serializer.toJson<bool>(archived),
    };
  }

  AccountRow copyWith({
    String? uuid,
    String? ownerId,
    int? syncSeq,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    String? syncScope,
    Value<String?> parentUuid = const Value.absent(),
    Value<String?> providerUuid = const Value.absent(),
    String? accountGroupUuid,
    String? currencyCode,
    Value<String?> code = const Value.absent(),
    String? name,
    String? nature,
    String? taxTag,
    Value<int?> creditLimitMinor = const Value.absent(),
    Value<int?> statementDay = const Value.absent(),
    Value<int?> dueDay = const Value.absent(),
    Value<String?> iconKey = const Value.absent(),
    Value<String?> colorHex = const Value.absent(),
    Value<String?> lastFourDigits = const Value.absent(),
    Value<String?> matchKeywordsJson = const Value.absent(),
    bool? showOnHome,
    int? sortOrder,
    bool? isSystem,
    bool? archived,
  }) => AccountRow(
    uuid: uuid ?? this.uuid,
    ownerId: ownerId ?? this.ownerId,
    syncSeq: syncSeq ?? this.syncSeq,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    syncScope: syncScope ?? this.syncScope,
    parentUuid: parentUuid.present ? parentUuid.value : this.parentUuid,
    providerUuid: providerUuid.present ? providerUuid.value : this.providerUuid,
    accountGroupUuid: accountGroupUuid ?? this.accountGroupUuid,
    currencyCode: currencyCode ?? this.currencyCode,
    code: code.present ? code.value : this.code,
    name: name ?? this.name,
    nature: nature ?? this.nature,
    taxTag: taxTag ?? this.taxTag,
    creditLimitMinor: creditLimitMinor.present
        ? creditLimitMinor.value
        : this.creditLimitMinor,
    statementDay: statementDay.present ? statementDay.value : this.statementDay,
    dueDay: dueDay.present ? dueDay.value : this.dueDay,
    iconKey: iconKey.present ? iconKey.value : this.iconKey,
    colorHex: colorHex.present ? colorHex.value : this.colorHex,
    lastFourDigits: lastFourDigits.present
        ? lastFourDigits.value
        : this.lastFourDigits,
    matchKeywordsJson: matchKeywordsJson.present
        ? matchKeywordsJson.value
        : this.matchKeywordsJson,
    showOnHome: showOnHome ?? this.showOnHome,
    sortOrder: sortOrder ?? this.sortOrder,
    isSystem: isSystem ?? this.isSystem,
    archived: archived ?? this.archived,
  );
  AccountRow copyWithCompanion(AccountsCompanion data) {
    return AccountRow(
      uuid: data.uuid.present ? data.uuid.value : this.uuid,
      ownerId: data.ownerId.present ? data.ownerId.value : this.ownerId,
      syncSeq: data.syncSeq.present ? data.syncSeq.value : this.syncSeq,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      syncScope: data.syncScope.present ? data.syncScope.value : this.syncScope,
      parentUuid: data.parentUuid.present
          ? data.parentUuid.value
          : this.parentUuid,
      providerUuid: data.providerUuid.present
          ? data.providerUuid.value
          : this.providerUuid,
      accountGroupUuid: data.accountGroupUuid.present
          ? data.accountGroupUuid.value
          : this.accountGroupUuid,
      currencyCode: data.currencyCode.present
          ? data.currencyCode.value
          : this.currencyCode,
      code: data.code.present ? data.code.value : this.code,
      name: data.name.present ? data.name.value : this.name,
      nature: data.nature.present ? data.nature.value : this.nature,
      taxTag: data.taxTag.present ? data.taxTag.value : this.taxTag,
      creditLimitMinor: data.creditLimitMinor.present
          ? data.creditLimitMinor.value
          : this.creditLimitMinor,
      statementDay: data.statementDay.present
          ? data.statementDay.value
          : this.statementDay,
      dueDay: data.dueDay.present ? data.dueDay.value : this.dueDay,
      iconKey: data.iconKey.present ? data.iconKey.value : this.iconKey,
      colorHex: data.colorHex.present ? data.colorHex.value : this.colorHex,
      lastFourDigits: data.lastFourDigits.present
          ? data.lastFourDigits.value
          : this.lastFourDigits,
      matchKeywordsJson: data.matchKeywordsJson.present
          ? data.matchKeywordsJson.value
          : this.matchKeywordsJson,
      showOnHome: data.showOnHome.present
          ? data.showOnHome.value
          : this.showOnHome,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      isSystem: data.isSystem.present ? data.isSystem.value : this.isSystem,
      archived: data.archived.present ? data.archived.value : this.archived,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AccountRow(')
          ..write('uuid: $uuid, ')
          ..write('ownerId: $ownerId, ')
          ..write('syncSeq: $syncSeq, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('syncScope: $syncScope, ')
          ..write('parentUuid: $parentUuid, ')
          ..write('providerUuid: $providerUuid, ')
          ..write('accountGroupUuid: $accountGroupUuid, ')
          ..write('currencyCode: $currencyCode, ')
          ..write('code: $code, ')
          ..write('name: $name, ')
          ..write('nature: $nature, ')
          ..write('taxTag: $taxTag, ')
          ..write('creditLimitMinor: $creditLimitMinor, ')
          ..write('statementDay: $statementDay, ')
          ..write('dueDay: $dueDay, ')
          ..write('iconKey: $iconKey, ')
          ..write('colorHex: $colorHex, ')
          ..write('lastFourDigits: $lastFourDigits, ')
          ..write('matchKeywordsJson: $matchKeywordsJson, ')
          ..write('showOnHome: $showOnHome, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('isSystem: $isSystem, ')
          ..write('archived: $archived')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hashAll([
    uuid,
    ownerId,
    syncSeq,
    updatedAt,
    deletedAt,
    syncScope,
    parentUuid,
    providerUuid,
    accountGroupUuid,
    currencyCode,
    code,
    name,
    nature,
    taxTag,
    creditLimitMinor,
    statementDay,
    dueDay,
    iconKey,
    colorHex,
    lastFourDigits,
    matchKeywordsJson,
    showOnHome,
    sortOrder,
    isSystem,
    archived,
  ]);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AccountRow &&
          other.uuid == this.uuid &&
          other.ownerId == this.ownerId &&
          other.syncSeq == this.syncSeq &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.syncScope == this.syncScope &&
          other.parentUuid == this.parentUuid &&
          other.providerUuid == this.providerUuid &&
          other.accountGroupUuid == this.accountGroupUuid &&
          other.currencyCode == this.currencyCode &&
          other.code == this.code &&
          other.name == this.name &&
          other.nature == this.nature &&
          other.taxTag == this.taxTag &&
          other.creditLimitMinor == this.creditLimitMinor &&
          other.statementDay == this.statementDay &&
          other.dueDay == this.dueDay &&
          other.iconKey == this.iconKey &&
          other.colorHex == this.colorHex &&
          other.lastFourDigits == this.lastFourDigits &&
          other.matchKeywordsJson == this.matchKeywordsJson &&
          other.showOnHome == this.showOnHome &&
          other.sortOrder == this.sortOrder &&
          other.isSystem == this.isSystem &&
          other.archived == this.archived);
}

class AccountsCompanion extends UpdateCompanion<AccountRow> {
  final Value<String> uuid;
  final Value<String> ownerId;
  final Value<int> syncSeq;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<String> syncScope;
  final Value<String?> parentUuid;
  final Value<String?> providerUuid;
  final Value<String> accountGroupUuid;
  final Value<String> currencyCode;
  final Value<String?> code;
  final Value<String> name;
  final Value<String> nature;
  final Value<String> taxTag;
  final Value<int?> creditLimitMinor;
  final Value<int?> statementDay;
  final Value<int?> dueDay;
  final Value<String?> iconKey;
  final Value<String?> colorHex;
  final Value<String?> lastFourDigits;
  final Value<String?> matchKeywordsJson;
  final Value<bool> showOnHome;
  final Value<int> sortOrder;
  final Value<bool> isSystem;
  final Value<bool> archived;
  final Value<int> rowid;
  const AccountsCompanion({
    this.uuid = const Value.absent(),
    this.ownerId = const Value.absent(),
    this.syncSeq = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.syncScope = const Value.absent(),
    this.parentUuid = const Value.absent(),
    this.providerUuid = const Value.absent(),
    this.accountGroupUuid = const Value.absent(),
    this.currencyCode = const Value.absent(),
    this.code = const Value.absent(),
    this.name = const Value.absent(),
    this.nature = const Value.absent(),
    this.taxTag = const Value.absent(),
    this.creditLimitMinor = const Value.absent(),
    this.statementDay = const Value.absent(),
    this.dueDay = const Value.absent(),
    this.iconKey = const Value.absent(),
    this.colorHex = const Value.absent(),
    this.lastFourDigits = const Value.absent(),
    this.matchKeywordsJson = const Value.absent(),
    this.showOnHome = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.isSystem = const Value.absent(),
    this.archived = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AccountsCompanion.insert({
    required String uuid,
    this.ownerId = const Value.absent(),
    this.syncSeq = const Value.absent(),
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    this.syncScope = const Value.absent(),
    this.parentUuid = const Value.absent(),
    this.providerUuid = const Value.absent(),
    required String accountGroupUuid,
    required String currencyCode,
    this.code = const Value.absent(),
    required String name,
    required String nature,
    this.taxTag = const Value.absent(),
    this.creditLimitMinor = const Value.absent(),
    this.statementDay = const Value.absent(),
    this.dueDay = const Value.absent(),
    this.iconKey = const Value.absent(),
    this.colorHex = const Value.absent(),
    this.lastFourDigits = const Value.absent(),
    this.matchKeywordsJson = const Value.absent(),
    this.showOnHome = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.isSystem = const Value.absent(),
    this.archived = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : uuid = Value(uuid),
       updatedAt = Value(updatedAt),
       accountGroupUuid = Value(accountGroupUuid),
       currencyCode = Value(currencyCode),
       name = Value(name),
       nature = Value(nature);
  static Insertable<AccountRow> custom({
    Expression<String>? uuid,
    Expression<String>? ownerId,
    Expression<int>? syncSeq,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<String>? syncScope,
    Expression<String>? parentUuid,
    Expression<String>? providerUuid,
    Expression<String>? accountGroupUuid,
    Expression<String>? currencyCode,
    Expression<String>? code,
    Expression<String>? name,
    Expression<String>? nature,
    Expression<String>? taxTag,
    Expression<int>? creditLimitMinor,
    Expression<int>? statementDay,
    Expression<int>? dueDay,
    Expression<String>? iconKey,
    Expression<String>? colorHex,
    Expression<String>? lastFourDigits,
    Expression<String>? matchKeywordsJson,
    Expression<bool>? showOnHome,
    Expression<int>? sortOrder,
    Expression<bool>? isSystem,
    Expression<bool>? archived,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uuid != null) 'uuid': uuid,
      if (ownerId != null) 'owner_id': ownerId,
      if (syncSeq != null) 'sync_seq': syncSeq,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (syncScope != null) 'sync_scope': syncScope,
      if (parentUuid != null) 'parent_uuid': parentUuid,
      if (providerUuid != null) 'provider_uuid': providerUuid,
      if (accountGroupUuid != null) 'account_group_uuid': accountGroupUuid,
      if (currencyCode != null) 'currency_code': currencyCode,
      if (code != null) 'code': code,
      if (name != null) 'name': name,
      if (nature != null) 'nature': nature,
      if (taxTag != null) 'tax_tag': taxTag,
      if (creditLimitMinor != null) 'credit_limit_minor': creditLimitMinor,
      if (statementDay != null) 'statement_day': statementDay,
      if (dueDay != null) 'due_day': dueDay,
      if (iconKey != null) 'icon_key': iconKey,
      if (colorHex != null) 'color_hex': colorHex,
      if (lastFourDigits != null) 'last_four_digits': lastFourDigits,
      if (matchKeywordsJson != null) 'match_keywords_json': matchKeywordsJson,
      if (showOnHome != null) 'show_on_home': showOnHome,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (isSystem != null) 'is_system': isSystem,
      if (archived != null) 'archived': archived,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AccountsCompanion copyWith({
    Value<String>? uuid,
    Value<String>? ownerId,
    Value<int>? syncSeq,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<String>? syncScope,
    Value<String?>? parentUuid,
    Value<String?>? providerUuid,
    Value<String>? accountGroupUuid,
    Value<String>? currencyCode,
    Value<String?>? code,
    Value<String>? name,
    Value<String>? nature,
    Value<String>? taxTag,
    Value<int?>? creditLimitMinor,
    Value<int?>? statementDay,
    Value<int?>? dueDay,
    Value<String?>? iconKey,
    Value<String?>? colorHex,
    Value<String?>? lastFourDigits,
    Value<String?>? matchKeywordsJson,
    Value<bool>? showOnHome,
    Value<int>? sortOrder,
    Value<bool>? isSystem,
    Value<bool>? archived,
    Value<int>? rowid,
  }) {
    return AccountsCompanion(
      uuid: uuid ?? this.uuid,
      ownerId: ownerId ?? this.ownerId,
      syncSeq: syncSeq ?? this.syncSeq,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      syncScope: syncScope ?? this.syncScope,
      parentUuid: parentUuid ?? this.parentUuid,
      providerUuid: providerUuid ?? this.providerUuid,
      accountGroupUuid: accountGroupUuid ?? this.accountGroupUuid,
      currencyCode: currencyCode ?? this.currencyCode,
      code: code ?? this.code,
      name: name ?? this.name,
      nature: nature ?? this.nature,
      taxTag: taxTag ?? this.taxTag,
      creditLimitMinor: creditLimitMinor ?? this.creditLimitMinor,
      statementDay: statementDay ?? this.statementDay,
      dueDay: dueDay ?? this.dueDay,
      iconKey: iconKey ?? this.iconKey,
      colorHex: colorHex ?? this.colorHex,
      lastFourDigits: lastFourDigits ?? this.lastFourDigits,
      matchKeywordsJson: matchKeywordsJson ?? this.matchKeywordsJson,
      showOnHome: showOnHome ?? this.showOnHome,
      sortOrder: sortOrder ?? this.sortOrder,
      isSystem: isSystem ?? this.isSystem,
      archived: archived ?? this.archived,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uuid.present) {
      map['uuid'] = Variable<String>(uuid.value);
    }
    if (ownerId.present) {
      map['owner_id'] = Variable<String>(ownerId.value);
    }
    if (syncSeq.present) {
      map['sync_seq'] = Variable<int>(syncSeq.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (syncScope.present) {
      map['sync_scope'] = Variable<String>(syncScope.value);
    }
    if (parentUuid.present) {
      map['parent_uuid'] = Variable<String>(parentUuid.value);
    }
    if (providerUuid.present) {
      map['provider_uuid'] = Variable<String>(providerUuid.value);
    }
    if (accountGroupUuid.present) {
      map['account_group_uuid'] = Variable<String>(accountGroupUuid.value);
    }
    if (currencyCode.present) {
      map['currency_code'] = Variable<String>(currencyCode.value);
    }
    if (code.present) {
      map['code'] = Variable<String>(code.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (nature.present) {
      map['nature'] = Variable<String>(nature.value);
    }
    if (taxTag.present) {
      map['tax_tag'] = Variable<String>(taxTag.value);
    }
    if (creditLimitMinor.present) {
      map['credit_limit_minor'] = Variable<int>(creditLimitMinor.value);
    }
    if (statementDay.present) {
      map['statement_day'] = Variable<int>(statementDay.value);
    }
    if (dueDay.present) {
      map['due_day'] = Variable<int>(dueDay.value);
    }
    if (iconKey.present) {
      map['icon_key'] = Variable<String>(iconKey.value);
    }
    if (colorHex.present) {
      map['color_hex'] = Variable<String>(colorHex.value);
    }
    if (lastFourDigits.present) {
      map['last_four_digits'] = Variable<String>(lastFourDigits.value);
    }
    if (matchKeywordsJson.present) {
      map['match_keywords_json'] = Variable<String>(matchKeywordsJson.value);
    }
    if (showOnHome.present) {
      map['show_on_home'] = Variable<bool>(showOnHome.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (isSystem.present) {
      map['is_system'] = Variable<bool>(isSystem.value);
    }
    if (archived.present) {
      map['archived'] = Variable<bool>(archived.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AccountsCompanion(')
          ..write('uuid: $uuid, ')
          ..write('ownerId: $ownerId, ')
          ..write('syncSeq: $syncSeq, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('syncScope: $syncScope, ')
          ..write('parentUuid: $parentUuid, ')
          ..write('providerUuid: $providerUuid, ')
          ..write('accountGroupUuid: $accountGroupUuid, ')
          ..write('currencyCode: $currencyCode, ')
          ..write('code: $code, ')
          ..write('name: $name, ')
          ..write('nature: $nature, ')
          ..write('taxTag: $taxTag, ')
          ..write('creditLimitMinor: $creditLimitMinor, ')
          ..write('statementDay: $statementDay, ')
          ..write('dueDay: $dueDay, ')
          ..write('iconKey: $iconKey, ')
          ..write('colorHex: $colorHex, ')
          ..write('lastFourDigits: $lastFourDigits, ')
          ..write('matchKeywordsJson: $matchKeywordsJson, ')
          ..write('showOnHome: $showOnHome, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('isSystem: $isSystem, ')
          ..write('archived: $archived, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LedgerTagsTable extends LedgerTags
    with TableInfo<$LedgerTagsTable, LedgerTagRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LedgerTagsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uuidMeta = const VerificationMeta('uuid');
  @override
  late final GeneratedColumn<String> uuid = GeneratedColumn<String>(
    'uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ownerIdMeta = const VerificationMeta(
    'ownerId',
  );
  @override
  late final GeneratedColumn<String> ownerId = GeneratedColumn<String>(
    'owner_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('local'),
  );
  static const VerificationMeta _syncSeqMeta = const VerificationMeta(
    'syncSeq',
  );
  @override
  late final GeneratedColumn<int> syncSeq = GeneratedColumn<int>(
    'sync_seq',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _syncScopeMeta = const VerificationMeta(
    'syncScope',
  );
  @override
  late final GeneratedColumn<String> syncScope = GeneratedColumn<String>(
    'sync_scope',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('cloud_private'),
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _scopeMeta = const VerificationMeta('scope');
  @override
  late final GeneratedColumn<String> scope = GeneratedColumn<String>(
    'scope',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('posting'),
  );
  static const VerificationMeta _colorHexMeta = const VerificationMeta(
    'colorHex',
  );
  @override
  late final GeneratedColumn<String> colorHex = GeneratedColumn<String>(
    'color_hex',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _excludeFromDailyGaugeMeta =
      const VerificationMeta('excludeFromDailyGauge');
  @override
  late final GeneratedColumn<bool> excludeFromDailyGauge =
      GeneratedColumn<bool>(
        'exclude_from_daily_gauge',
        aliasedName,
        false,
        type: DriftSqlType.bool,
        requiredDuringInsert: false,
        defaultConstraints: GeneratedColumn.constraintIsAlways(
          'CHECK ("exclude_from_daily_gauge" IN (0, 1))',
        ),
        defaultValue: const Constant(false),
      );
  static const VerificationMeta _isTaxDeductibleMeta = const VerificationMeta(
    'isTaxDeductible',
  );
  @override
  late final GeneratedColumn<bool> isTaxDeductible = GeneratedColumn<bool>(
    'is_tax_deductible',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_tax_deductible" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _activeMeta = const VerificationMeta('active');
  @override
  late final GeneratedColumn<bool> active = GeneratedColumn<bool>(
    'active',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("active" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  @override
  List<GeneratedColumn> get $columns => [
    uuid,
    ownerId,
    syncSeq,
    updatedAt,
    deletedAt,
    syncScope,
    name,
    scope,
    colorHex,
    excludeFromDailyGauge,
    isTaxDeductible,
    active,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'ledger_tags';
  @override
  VerificationContext validateIntegrity(
    Insertable<LedgerTagRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uuid')) {
      context.handle(
        _uuidMeta,
        uuid.isAcceptableOrUnknown(data['uuid']!, _uuidMeta),
      );
    } else if (isInserting) {
      context.missing(_uuidMeta);
    }
    if (data.containsKey('owner_id')) {
      context.handle(
        _ownerIdMeta,
        ownerId.isAcceptableOrUnknown(data['owner_id']!, _ownerIdMeta),
      );
    }
    if (data.containsKey('sync_seq')) {
      context.handle(
        _syncSeqMeta,
        syncSeq.isAcceptableOrUnknown(data['sync_seq']!, _syncSeqMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('sync_scope')) {
      context.handle(
        _syncScopeMeta,
        syncScope.isAcceptableOrUnknown(data['sync_scope']!, _syncScopeMeta),
      );
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('scope')) {
      context.handle(
        _scopeMeta,
        scope.isAcceptableOrUnknown(data['scope']!, _scopeMeta),
      );
    }
    if (data.containsKey('color_hex')) {
      context.handle(
        _colorHexMeta,
        colorHex.isAcceptableOrUnknown(data['color_hex']!, _colorHexMeta),
      );
    }
    if (data.containsKey('exclude_from_daily_gauge')) {
      context.handle(
        _excludeFromDailyGaugeMeta,
        excludeFromDailyGauge.isAcceptableOrUnknown(
          data['exclude_from_daily_gauge']!,
          _excludeFromDailyGaugeMeta,
        ),
      );
    }
    if (data.containsKey('is_tax_deductible')) {
      context.handle(
        _isTaxDeductibleMeta,
        isTaxDeductible.isAcceptableOrUnknown(
          data['is_tax_deductible']!,
          _isTaxDeductibleMeta,
        ),
      );
    }
    if (data.containsKey('active')) {
      context.handle(
        _activeMeta,
        active.isAcceptableOrUnknown(data['active']!, _activeMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uuid};
  @override
  LedgerTagRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LedgerTagRow(
      uuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uuid'],
      )!,
      ownerId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}owner_id'],
      )!,
      syncSeq: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sync_seq'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      syncScope: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sync_scope'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      scope: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}scope'],
      )!,
      colorHex: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}color_hex'],
      ),
      excludeFromDailyGauge: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}exclude_from_daily_gauge'],
      )!,
      isTaxDeductible: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_tax_deductible'],
      )!,
      active: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}active'],
      )!,
    );
  }

  @override
  $LedgerTagsTable createAlias(String alias) {
    return $LedgerTagsTable(attachedDatabase, alias);
  }
}

class LedgerTagRow extends DataClass implements Insertable<LedgerTagRow> {
  /// Client-generated UUIDv7 primary key (never AUTOINCREMENT).
  final String uuid;

  /// Single-user placeholder; re-keyed on future cloud sign-in.
  final String ownerId;

  /// Monotonic server cursor watermark.
  final int syncSeq;

  /// Last modification timestamp in epoch milliseconds.
  final int updatedAt;

  /// Soft-delete tombstone in epoch milliseconds (`null` = live row).
  final int? deletedAt;

  /// `'local_only'` | `'cloud_private'`.
  final String syncScope;
  final String name;
  final String scope;
  final String? colorHex;
  final bool excludeFromDailyGauge;
  final bool isTaxDeductible;
  final bool active;
  const LedgerTagRow({
    required this.uuid,
    required this.ownerId,
    required this.syncSeq,
    required this.updatedAt,
    this.deletedAt,
    required this.syncScope,
    required this.name,
    required this.scope,
    this.colorHex,
    required this.excludeFromDailyGauge,
    required this.isTaxDeductible,
    required this.active,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uuid'] = Variable<String>(uuid);
    map['owner_id'] = Variable<String>(ownerId);
    map['sync_seq'] = Variable<int>(syncSeq);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['sync_scope'] = Variable<String>(syncScope);
    map['name'] = Variable<String>(name);
    map['scope'] = Variable<String>(scope);
    if (!nullToAbsent || colorHex != null) {
      map['color_hex'] = Variable<String>(colorHex);
    }
    map['exclude_from_daily_gauge'] = Variable<bool>(excludeFromDailyGauge);
    map['is_tax_deductible'] = Variable<bool>(isTaxDeductible);
    map['active'] = Variable<bool>(active);
    return map;
  }

  LedgerTagsCompanion toCompanion(bool nullToAbsent) {
    return LedgerTagsCompanion(
      uuid: Value(uuid),
      ownerId: Value(ownerId),
      syncSeq: Value(syncSeq),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      syncScope: Value(syncScope),
      name: Value(name),
      scope: Value(scope),
      colorHex: colorHex == null && nullToAbsent
          ? const Value.absent()
          : Value(colorHex),
      excludeFromDailyGauge: Value(excludeFromDailyGauge),
      isTaxDeductible: Value(isTaxDeductible),
      active: Value(active),
    );
  }

  factory LedgerTagRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LedgerTagRow(
      uuid: serializer.fromJson<String>(json['uuid']),
      ownerId: serializer.fromJson<String>(json['ownerId']),
      syncSeq: serializer.fromJson<int>(json['syncSeq']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      deletedAt: serializer.fromJson<int?>(json['deletedAt']),
      syncScope: serializer.fromJson<String>(json['syncScope']),
      name: serializer.fromJson<String>(json['name']),
      scope: serializer.fromJson<String>(json['scope']),
      colorHex: serializer.fromJson<String?>(json['colorHex']),
      excludeFromDailyGauge: serializer.fromJson<bool>(
        json['excludeFromDailyGauge'],
      ),
      isTaxDeductible: serializer.fromJson<bool>(json['isTaxDeductible']),
      active: serializer.fromJson<bool>(json['active']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uuid': serializer.toJson<String>(uuid),
      'ownerId': serializer.toJson<String>(ownerId),
      'syncSeq': serializer.toJson<int>(syncSeq),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'deletedAt': serializer.toJson<int?>(deletedAt),
      'syncScope': serializer.toJson<String>(syncScope),
      'name': serializer.toJson<String>(name),
      'scope': serializer.toJson<String>(scope),
      'colorHex': serializer.toJson<String?>(colorHex),
      'excludeFromDailyGauge': serializer.toJson<bool>(excludeFromDailyGauge),
      'isTaxDeductible': serializer.toJson<bool>(isTaxDeductible),
      'active': serializer.toJson<bool>(active),
    };
  }

  LedgerTagRow copyWith({
    String? uuid,
    String? ownerId,
    int? syncSeq,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    String? syncScope,
    String? name,
    String? scope,
    Value<String?> colorHex = const Value.absent(),
    bool? excludeFromDailyGauge,
    bool? isTaxDeductible,
    bool? active,
  }) => LedgerTagRow(
    uuid: uuid ?? this.uuid,
    ownerId: ownerId ?? this.ownerId,
    syncSeq: syncSeq ?? this.syncSeq,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    syncScope: syncScope ?? this.syncScope,
    name: name ?? this.name,
    scope: scope ?? this.scope,
    colorHex: colorHex.present ? colorHex.value : this.colorHex,
    excludeFromDailyGauge: excludeFromDailyGauge ?? this.excludeFromDailyGauge,
    isTaxDeductible: isTaxDeductible ?? this.isTaxDeductible,
    active: active ?? this.active,
  );
  LedgerTagRow copyWithCompanion(LedgerTagsCompanion data) {
    return LedgerTagRow(
      uuid: data.uuid.present ? data.uuid.value : this.uuid,
      ownerId: data.ownerId.present ? data.ownerId.value : this.ownerId,
      syncSeq: data.syncSeq.present ? data.syncSeq.value : this.syncSeq,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      syncScope: data.syncScope.present ? data.syncScope.value : this.syncScope,
      name: data.name.present ? data.name.value : this.name,
      scope: data.scope.present ? data.scope.value : this.scope,
      colorHex: data.colorHex.present ? data.colorHex.value : this.colorHex,
      excludeFromDailyGauge: data.excludeFromDailyGauge.present
          ? data.excludeFromDailyGauge.value
          : this.excludeFromDailyGauge,
      isTaxDeductible: data.isTaxDeductible.present
          ? data.isTaxDeductible.value
          : this.isTaxDeductible,
      active: data.active.present ? data.active.value : this.active,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LedgerTagRow(')
          ..write('uuid: $uuid, ')
          ..write('ownerId: $ownerId, ')
          ..write('syncSeq: $syncSeq, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('syncScope: $syncScope, ')
          ..write('name: $name, ')
          ..write('scope: $scope, ')
          ..write('colorHex: $colorHex, ')
          ..write('excludeFromDailyGauge: $excludeFromDailyGauge, ')
          ..write('isTaxDeductible: $isTaxDeductible, ')
          ..write('active: $active')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    uuid,
    ownerId,
    syncSeq,
    updatedAt,
    deletedAt,
    syncScope,
    name,
    scope,
    colorHex,
    excludeFromDailyGauge,
    isTaxDeductible,
    active,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LedgerTagRow &&
          other.uuid == this.uuid &&
          other.ownerId == this.ownerId &&
          other.syncSeq == this.syncSeq &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.syncScope == this.syncScope &&
          other.name == this.name &&
          other.scope == this.scope &&
          other.colorHex == this.colorHex &&
          other.excludeFromDailyGauge == this.excludeFromDailyGauge &&
          other.isTaxDeductible == this.isTaxDeductible &&
          other.active == this.active);
}

class LedgerTagsCompanion extends UpdateCompanion<LedgerTagRow> {
  final Value<String> uuid;
  final Value<String> ownerId;
  final Value<int> syncSeq;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<String> syncScope;
  final Value<String> name;
  final Value<String> scope;
  final Value<String?> colorHex;
  final Value<bool> excludeFromDailyGauge;
  final Value<bool> isTaxDeductible;
  final Value<bool> active;
  final Value<int> rowid;
  const LedgerTagsCompanion({
    this.uuid = const Value.absent(),
    this.ownerId = const Value.absent(),
    this.syncSeq = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.syncScope = const Value.absent(),
    this.name = const Value.absent(),
    this.scope = const Value.absent(),
    this.colorHex = const Value.absent(),
    this.excludeFromDailyGauge = const Value.absent(),
    this.isTaxDeductible = const Value.absent(),
    this.active = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LedgerTagsCompanion.insert({
    required String uuid,
    this.ownerId = const Value.absent(),
    this.syncSeq = const Value.absent(),
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    this.syncScope = const Value.absent(),
    required String name,
    this.scope = const Value.absent(),
    this.colorHex = const Value.absent(),
    this.excludeFromDailyGauge = const Value.absent(),
    this.isTaxDeductible = const Value.absent(),
    this.active = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : uuid = Value(uuid),
       updatedAt = Value(updatedAt),
       name = Value(name);
  static Insertable<LedgerTagRow> custom({
    Expression<String>? uuid,
    Expression<String>? ownerId,
    Expression<int>? syncSeq,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<String>? syncScope,
    Expression<String>? name,
    Expression<String>? scope,
    Expression<String>? colorHex,
    Expression<bool>? excludeFromDailyGauge,
    Expression<bool>? isTaxDeductible,
    Expression<bool>? active,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uuid != null) 'uuid': uuid,
      if (ownerId != null) 'owner_id': ownerId,
      if (syncSeq != null) 'sync_seq': syncSeq,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (syncScope != null) 'sync_scope': syncScope,
      if (name != null) 'name': name,
      if (scope != null) 'scope': scope,
      if (colorHex != null) 'color_hex': colorHex,
      if (excludeFromDailyGauge != null)
        'exclude_from_daily_gauge': excludeFromDailyGauge,
      if (isTaxDeductible != null) 'is_tax_deductible': isTaxDeductible,
      if (active != null) 'active': active,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LedgerTagsCompanion copyWith({
    Value<String>? uuid,
    Value<String>? ownerId,
    Value<int>? syncSeq,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<String>? syncScope,
    Value<String>? name,
    Value<String>? scope,
    Value<String?>? colorHex,
    Value<bool>? excludeFromDailyGauge,
    Value<bool>? isTaxDeductible,
    Value<bool>? active,
    Value<int>? rowid,
  }) {
    return LedgerTagsCompanion(
      uuid: uuid ?? this.uuid,
      ownerId: ownerId ?? this.ownerId,
      syncSeq: syncSeq ?? this.syncSeq,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      syncScope: syncScope ?? this.syncScope,
      name: name ?? this.name,
      scope: scope ?? this.scope,
      colorHex: colorHex ?? this.colorHex,
      excludeFromDailyGauge:
          excludeFromDailyGauge ?? this.excludeFromDailyGauge,
      isTaxDeductible: isTaxDeductible ?? this.isTaxDeductible,
      active: active ?? this.active,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uuid.present) {
      map['uuid'] = Variable<String>(uuid.value);
    }
    if (ownerId.present) {
      map['owner_id'] = Variable<String>(ownerId.value);
    }
    if (syncSeq.present) {
      map['sync_seq'] = Variable<int>(syncSeq.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (syncScope.present) {
      map['sync_scope'] = Variable<String>(syncScope.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (scope.present) {
      map['scope'] = Variable<String>(scope.value);
    }
    if (colorHex.present) {
      map['color_hex'] = Variable<String>(colorHex.value);
    }
    if (excludeFromDailyGauge.present) {
      map['exclude_from_daily_gauge'] = Variable<bool>(
        excludeFromDailyGauge.value,
      );
    }
    if (isTaxDeductible.present) {
      map['is_tax_deductible'] = Variable<bool>(isTaxDeductible.value);
    }
    if (active.present) {
      map['active'] = Variable<bool>(active.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LedgerTagsCompanion(')
          ..write('uuid: $uuid, ')
          ..write('ownerId: $ownerId, ')
          ..write('syncSeq: $syncSeq, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('syncScope: $syncScope, ')
          ..write('name: $name, ')
          ..write('scope: $scope, ')
          ..write('colorHex: $colorHex, ')
          ..write('excludeFromDailyGauge: $excludeFromDailyGauge, ')
          ..write('isTaxDeductible: $isTaxDeductible, ')
          ..write('active: $active, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $MerchantsTable extends Merchants
    with TableInfo<$MerchantsTable, MerchantRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MerchantsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uuidMeta = const VerificationMeta('uuid');
  @override
  late final GeneratedColumn<String> uuid = GeneratedColumn<String>(
    'uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ownerIdMeta = const VerificationMeta(
    'ownerId',
  );
  @override
  late final GeneratedColumn<String> ownerId = GeneratedColumn<String>(
    'owner_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('local'),
  );
  static const VerificationMeta _syncSeqMeta = const VerificationMeta(
    'syncSeq',
  );
  @override
  late final GeneratedColumn<int> syncSeq = GeneratedColumn<int>(
    'sync_seq',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _syncScopeMeta = const VerificationMeta(
    'syncScope',
  );
  @override
  late final GeneratedColumn<String> syncScope = GeneratedColumn<String>(
    'sync_scope',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('cloud_private'),
  );
  static const VerificationMeta _parentUuidMeta = const VerificationMeta(
    'parentUuid',
  );
  @override
  late final GeneratedColumn<String> parentUuid = GeneratedColumn<String>(
    'parent_uuid',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES merchants (uuid) ON DELETE SET NULL',
    ),
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _defaultExpenseAccountUuidMeta =
      const VerificationMeta('defaultExpenseAccountUuid');
  @override
  late final GeneratedColumn<String> defaultExpenseAccountUuid =
      GeneratedColumn<String>(
        'default_expense_account_uuid',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        defaultConstraints: GeneratedColumn.constraintIsAlways(
          'REFERENCES accounts (uuid) ON DELETE SET NULL',
        ),
      );
  static const VerificationMeta _defaultTagUuidMeta = const VerificationMeta(
    'defaultTagUuid',
  );
  @override
  late final GeneratedColumn<String> defaultTagUuid = GeneratedColumn<String>(
    'default_tag_uuid',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES ledger_tags (uuid) ON DELETE SET NULL',
    ),
  );
  static const VerificationMeta _archivedMeta = const VerificationMeta(
    'archived',
  );
  @override
  late final GeneratedColumn<bool> archived = GeneratedColumn<bool>(
    'archived',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("archived" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    uuid,
    ownerId,
    syncSeq,
    updatedAt,
    deletedAt,
    syncScope,
    parentUuid,
    name,
    defaultExpenseAccountUuid,
    defaultTagUuid,
    archived,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'merchants';
  @override
  VerificationContext validateIntegrity(
    Insertable<MerchantRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uuid')) {
      context.handle(
        _uuidMeta,
        uuid.isAcceptableOrUnknown(data['uuid']!, _uuidMeta),
      );
    } else if (isInserting) {
      context.missing(_uuidMeta);
    }
    if (data.containsKey('owner_id')) {
      context.handle(
        _ownerIdMeta,
        ownerId.isAcceptableOrUnknown(data['owner_id']!, _ownerIdMeta),
      );
    }
    if (data.containsKey('sync_seq')) {
      context.handle(
        _syncSeqMeta,
        syncSeq.isAcceptableOrUnknown(data['sync_seq']!, _syncSeqMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('sync_scope')) {
      context.handle(
        _syncScopeMeta,
        syncScope.isAcceptableOrUnknown(data['sync_scope']!, _syncScopeMeta),
      );
    }
    if (data.containsKey('parent_uuid')) {
      context.handle(
        _parentUuidMeta,
        parentUuid.isAcceptableOrUnknown(data['parent_uuid']!, _parentUuidMeta),
      );
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('default_expense_account_uuid')) {
      context.handle(
        _defaultExpenseAccountUuidMeta,
        defaultExpenseAccountUuid.isAcceptableOrUnknown(
          data['default_expense_account_uuid']!,
          _defaultExpenseAccountUuidMeta,
        ),
      );
    }
    if (data.containsKey('default_tag_uuid')) {
      context.handle(
        _defaultTagUuidMeta,
        defaultTagUuid.isAcceptableOrUnknown(
          data['default_tag_uuid']!,
          _defaultTagUuidMeta,
        ),
      );
    }
    if (data.containsKey('archived')) {
      context.handle(
        _archivedMeta,
        archived.isAcceptableOrUnknown(data['archived']!, _archivedMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uuid};
  @override
  MerchantRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MerchantRow(
      uuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uuid'],
      )!,
      ownerId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}owner_id'],
      )!,
      syncSeq: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sync_seq'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      syncScope: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sync_scope'],
      )!,
      parentUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}parent_uuid'],
      ),
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      defaultExpenseAccountUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}default_expense_account_uuid'],
      ),
      defaultTagUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}default_tag_uuid'],
      ),
      archived: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}archived'],
      )!,
    );
  }

  @override
  $MerchantsTable createAlias(String alias) {
    return $MerchantsTable(attachedDatabase, alias);
  }
}

class MerchantRow extends DataClass implements Insertable<MerchantRow> {
  /// Client-generated UUIDv7 primary key (never AUTOINCREMENT).
  final String uuid;

  /// Single-user placeholder; re-keyed on future cloud sign-in.
  final String ownerId;

  /// Monotonic server cursor watermark.
  final int syncSeq;

  /// Last modification timestamp in epoch milliseconds.
  final int updatedAt;

  /// Soft-delete tombstone in epoch milliseconds (`null` = live row).
  final int? deletedAt;

  /// `'local_only'` | `'cloud_private'`.
  final String syncScope;
  final String? parentUuid;
  final String name;
  final String? defaultExpenseAccountUuid;
  final String? defaultTagUuid;
  final bool archived;
  const MerchantRow({
    required this.uuid,
    required this.ownerId,
    required this.syncSeq,
    required this.updatedAt,
    this.deletedAt,
    required this.syncScope,
    this.parentUuid,
    required this.name,
    this.defaultExpenseAccountUuid,
    this.defaultTagUuid,
    required this.archived,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uuid'] = Variable<String>(uuid);
    map['owner_id'] = Variable<String>(ownerId);
    map['sync_seq'] = Variable<int>(syncSeq);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['sync_scope'] = Variable<String>(syncScope);
    if (!nullToAbsent || parentUuid != null) {
      map['parent_uuid'] = Variable<String>(parentUuid);
    }
    map['name'] = Variable<String>(name);
    if (!nullToAbsent || defaultExpenseAccountUuid != null) {
      map['default_expense_account_uuid'] = Variable<String>(
        defaultExpenseAccountUuid,
      );
    }
    if (!nullToAbsent || defaultTagUuid != null) {
      map['default_tag_uuid'] = Variable<String>(defaultTagUuid);
    }
    map['archived'] = Variable<bool>(archived);
    return map;
  }

  MerchantsCompanion toCompanion(bool nullToAbsent) {
    return MerchantsCompanion(
      uuid: Value(uuid),
      ownerId: Value(ownerId),
      syncSeq: Value(syncSeq),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      syncScope: Value(syncScope),
      parentUuid: parentUuid == null && nullToAbsent
          ? const Value.absent()
          : Value(parentUuid),
      name: Value(name),
      defaultExpenseAccountUuid:
          defaultExpenseAccountUuid == null && nullToAbsent
          ? const Value.absent()
          : Value(defaultExpenseAccountUuid),
      defaultTagUuid: defaultTagUuid == null && nullToAbsent
          ? const Value.absent()
          : Value(defaultTagUuid),
      archived: Value(archived),
    );
  }

  factory MerchantRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MerchantRow(
      uuid: serializer.fromJson<String>(json['uuid']),
      ownerId: serializer.fromJson<String>(json['ownerId']),
      syncSeq: serializer.fromJson<int>(json['syncSeq']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      deletedAt: serializer.fromJson<int?>(json['deletedAt']),
      syncScope: serializer.fromJson<String>(json['syncScope']),
      parentUuid: serializer.fromJson<String?>(json['parentUuid']),
      name: serializer.fromJson<String>(json['name']),
      defaultExpenseAccountUuid: serializer.fromJson<String?>(
        json['defaultExpenseAccountUuid'],
      ),
      defaultTagUuid: serializer.fromJson<String?>(json['defaultTagUuid']),
      archived: serializer.fromJson<bool>(json['archived']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uuid': serializer.toJson<String>(uuid),
      'ownerId': serializer.toJson<String>(ownerId),
      'syncSeq': serializer.toJson<int>(syncSeq),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'deletedAt': serializer.toJson<int?>(deletedAt),
      'syncScope': serializer.toJson<String>(syncScope),
      'parentUuid': serializer.toJson<String?>(parentUuid),
      'name': serializer.toJson<String>(name),
      'defaultExpenseAccountUuid': serializer.toJson<String?>(
        defaultExpenseAccountUuid,
      ),
      'defaultTagUuid': serializer.toJson<String?>(defaultTagUuid),
      'archived': serializer.toJson<bool>(archived),
    };
  }

  MerchantRow copyWith({
    String? uuid,
    String? ownerId,
    int? syncSeq,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    String? syncScope,
    Value<String?> parentUuid = const Value.absent(),
    String? name,
    Value<String?> defaultExpenseAccountUuid = const Value.absent(),
    Value<String?> defaultTagUuid = const Value.absent(),
    bool? archived,
  }) => MerchantRow(
    uuid: uuid ?? this.uuid,
    ownerId: ownerId ?? this.ownerId,
    syncSeq: syncSeq ?? this.syncSeq,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    syncScope: syncScope ?? this.syncScope,
    parentUuid: parentUuid.present ? parentUuid.value : this.parentUuid,
    name: name ?? this.name,
    defaultExpenseAccountUuid: defaultExpenseAccountUuid.present
        ? defaultExpenseAccountUuid.value
        : this.defaultExpenseAccountUuid,
    defaultTagUuid: defaultTagUuid.present
        ? defaultTagUuid.value
        : this.defaultTagUuid,
    archived: archived ?? this.archived,
  );
  MerchantRow copyWithCompanion(MerchantsCompanion data) {
    return MerchantRow(
      uuid: data.uuid.present ? data.uuid.value : this.uuid,
      ownerId: data.ownerId.present ? data.ownerId.value : this.ownerId,
      syncSeq: data.syncSeq.present ? data.syncSeq.value : this.syncSeq,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      syncScope: data.syncScope.present ? data.syncScope.value : this.syncScope,
      parentUuid: data.parentUuid.present
          ? data.parentUuid.value
          : this.parentUuid,
      name: data.name.present ? data.name.value : this.name,
      defaultExpenseAccountUuid: data.defaultExpenseAccountUuid.present
          ? data.defaultExpenseAccountUuid.value
          : this.defaultExpenseAccountUuid,
      defaultTagUuid: data.defaultTagUuid.present
          ? data.defaultTagUuid.value
          : this.defaultTagUuid,
      archived: data.archived.present ? data.archived.value : this.archived,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MerchantRow(')
          ..write('uuid: $uuid, ')
          ..write('ownerId: $ownerId, ')
          ..write('syncSeq: $syncSeq, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('syncScope: $syncScope, ')
          ..write('parentUuid: $parentUuid, ')
          ..write('name: $name, ')
          ..write('defaultExpenseAccountUuid: $defaultExpenseAccountUuid, ')
          ..write('defaultTagUuid: $defaultTagUuid, ')
          ..write('archived: $archived')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    uuid,
    ownerId,
    syncSeq,
    updatedAt,
    deletedAt,
    syncScope,
    parentUuid,
    name,
    defaultExpenseAccountUuid,
    defaultTagUuid,
    archived,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MerchantRow &&
          other.uuid == this.uuid &&
          other.ownerId == this.ownerId &&
          other.syncSeq == this.syncSeq &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.syncScope == this.syncScope &&
          other.parentUuid == this.parentUuid &&
          other.name == this.name &&
          other.defaultExpenseAccountUuid == this.defaultExpenseAccountUuid &&
          other.defaultTagUuid == this.defaultTagUuid &&
          other.archived == this.archived);
}

class MerchantsCompanion extends UpdateCompanion<MerchantRow> {
  final Value<String> uuid;
  final Value<String> ownerId;
  final Value<int> syncSeq;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<String> syncScope;
  final Value<String?> parentUuid;
  final Value<String> name;
  final Value<String?> defaultExpenseAccountUuid;
  final Value<String?> defaultTagUuid;
  final Value<bool> archived;
  final Value<int> rowid;
  const MerchantsCompanion({
    this.uuid = const Value.absent(),
    this.ownerId = const Value.absent(),
    this.syncSeq = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.syncScope = const Value.absent(),
    this.parentUuid = const Value.absent(),
    this.name = const Value.absent(),
    this.defaultExpenseAccountUuid = const Value.absent(),
    this.defaultTagUuid = const Value.absent(),
    this.archived = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  MerchantsCompanion.insert({
    required String uuid,
    this.ownerId = const Value.absent(),
    this.syncSeq = const Value.absent(),
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    this.syncScope = const Value.absent(),
    this.parentUuid = const Value.absent(),
    required String name,
    this.defaultExpenseAccountUuid = const Value.absent(),
    this.defaultTagUuid = const Value.absent(),
    this.archived = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : uuid = Value(uuid),
       updatedAt = Value(updatedAt),
       name = Value(name);
  static Insertable<MerchantRow> custom({
    Expression<String>? uuid,
    Expression<String>? ownerId,
    Expression<int>? syncSeq,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<String>? syncScope,
    Expression<String>? parentUuid,
    Expression<String>? name,
    Expression<String>? defaultExpenseAccountUuid,
    Expression<String>? defaultTagUuid,
    Expression<bool>? archived,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uuid != null) 'uuid': uuid,
      if (ownerId != null) 'owner_id': ownerId,
      if (syncSeq != null) 'sync_seq': syncSeq,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (syncScope != null) 'sync_scope': syncScope,
      if (parentUuid != null) 'parent_uuid': parentUuid,
      if (name != null) 'name': name,
      if (defaultExpenseAccountUuid != null)
        'default_expense_account_uuid': defaultExpenseAccountUuid,
      if (defaultTagUuid != null) 'default_tag_uuid': defaultTagUuid,
      if (archived != null) 'archived': archived,
      if (rowid != null) 'rowid': rowid,
    });
  }

  MerchantsCompanion copyWith({
    Value<String>? uuid,
    Value<String>? ownerId,
    Value<int>? syncSeq,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<String>? syncScope,
    Value<String?>? parentUuid,
    Value<String>? name,
    Value<String?>? defaultExpenseAccountUuid,
    Value<String?>? defaultTagUuid,
    Value<bool>? archived,
    Value<int>? rowid,
  }) {
    return MerchantsCompanion(
      uuid: uuid ?? this.uuid,
      ownerId: ownerId ?? this.ownerId,
      syncSeq: syncSeq ?? this.syncSeq,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      syncScope: syncScope ?? this.syncScope,
      parentUuid: parentUuid ?? this.parentUuid,
      name: name ?? this.name,
      defaultExpenseAccountUuid:
          defaultExpenseAccountUuid ?? this.defaultExpenseAccountUuid,
      defaultTagUuid: defaultTagUuid ?? this.defaultTagUuid,
      archived: archived ?? this.archived,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uuid.present) {
      map['uuid'] = Variable<String>(uuid.value);
    }
    if (ownerId.present) {
      map['owner_id'] = Variable<String>(ownerId.value);
    }
    if (syncSeq.present) {
      map['sync_seq'] = Variable<int>(syncSeq.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (syncScope.present) {
      map['sync_scope'] = Variable<String>(syncScope.value);
    }
    if (parentUuid.present) {
      map['parent_uuid'] = Variable<String>(parentUuid.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (defaultExpenseAccountUuid.present) {
      map['default_expense_account_uuid'] = Variable<String>(
        defaultExpenseAccountUuid.value,
      );
    }
    if (defaultTagUuid.present) {
      map['default_tag_uuid'] = Variable<String>(defaultTagUuid.value);
    }
    if (archived.present) {
      map['archived'] = Variable<bool>(archived.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MerchantsCompanion(')
          ..write('uuid: $uuid, ')
          ..write('ownerId: $ownerId, ')
          ..write('syncSeq: $syncSeq, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('syncScope: $syncScope, ')
          ..write('parentUuid: $parentUuid, ')
          ..write('name: $name, ')
          ..write('defaultExpenseAccountUuid: $defaultExpenseAccountUuid, ')
          ..write('defaultTagUuid: $defaultTagUuid, ')
          ..write('archived: $archived, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $EntriesTable extends Entries with TableInfo<$EntriesTable, EntryRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $EntriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uuidMeta = const VerificationMeta('uuid');
  @override
  late final GeneratedColumn<String> uuid = GeneratedColumn<String>(
    'uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ownerIdMeta = const VerificationMeta(
    'ownerId',
  );
  @override
  late final GeneratedColumn<String> ownerId = GeneratedColumn<String>(
    'owner_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('local'),
  );
  static const VerificationMeta _syncSeqMeta = const VerificationMeta(
    'syncSeq',
  );
  @override
  late final GeneratedColumn<int> syncSeq = GeneratedColumn<int>(
    'sync_seq',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _syncScopeMeta = const VerificationMeta(
    'syncScope',
  );
  @override
  late final GeneratedColumn<String> syncScope = GeneratedColumn<String>(
    'sync_scope',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('cloud_private'),
  );
  static const VerificationMeta _dateMeta = const VerificationMeta('date');
  @override
  late final GeneratedColumn<String> date = GeneratedColumn<String>(
    'date',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('draft'),
  );
  static const VerificationMeta _merchantUuidMeta = const VerificationMeta(
    'merchantUuid',
  );
  @override
  late final GeneratedColumn<String> merchantUuid = GeneratedColumn<String>(
    'merchant_uuid',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES merchants (uuid) ON DELETE SET NULL',
    ),
  );
  static const VerificationMeta _memoMeta = const VerificationMeta('memo');
  @override
  late final GeneratedColumn<String> memo = GeneratedColumn<String>(
    'memo',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _externalRefMeta = const VerificationMeta(
    'externalRef',
  );
  @override
  late final GeneratedColumn<String> externalRef = GeneratedColumn<String>(
    'external_ref',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _reversedEntryUuidMeta = const VerificationMeta(
    'reversedEntryUuid',
  );
  @override
  late final GeneratedColumn<String> reversedEntryUuid =
      GeneratedColumn<String>(
        'reversed_entry_uuid',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        defaultConstraints: GeneratedColumn.constraintIsAlways(
          'REFERENCES entries (uuid) ON DELETE SET NULL',
        ),
      );
  @override
  List<GeneratedColumn> get $columns => [
    uuid,
    ownerId,
    syncSeq,
    updatedAt,
    deletedAt,
    syncScope,
    date,
    kind,
    status,
    merchantUuid,
    memo,
    externalRef,
    reversedEntryUuid,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'entries';
  @override
  VerificationContext validateIntegrity(
    Insertable<EntryRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uuid')) {
      context.handle(
        _uuidMeta,
        uuid.isAcceptableOrUnknown(data['uuid']!, _uuidMeta),
      );
    } else if (isInserting) {
      context.missing(_uuidMeta);
    }
    if (data.containsKey('owner_id')) {
      context.handle(
        _ownerIdMeta,
        ownerId.isAcceptableOrUnknown(data['owner_id']!, _ownerIdMeta),
      );
    }
    if (data.containsKey('sync_seq')) {
      context.handle(
        _syncSeqMeta,
        syncSeq.isAcceptableOrUnknown(data['sync_seq']!, _syncSeqMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('sync_scope')) {
      context.handle(
        _syncScopeMeta,
        syncScope.isAcceptableOrUnknown(data['sync_scope']!, _syncScopeMeta),
      );
    }
    if (data.containsKey('date')) {
      context.handle(
        _dateMeta,
        date.isAcceptableOrUnknown(data['date']!, _dateMeta),
      );
    } else if (isInserting) {
      context.missing(_dateMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    }
    if (data.containsKey('merchant_uuid')) {
      context.handle(
        _merchantUuidMeta,
        merchantUuid.isAcceptableOrUnknown(
          data['merchant_uuid']!,
          _merchantUuidMeta,
        ),
      );
    }
    if (data.containsKey('memo')) {
      context.handle(
        _memoMeta,
        memo.isAcceptableOrUnknown(data['memo']!, _memoMeta),
      );
    }
    if (data.containsKey('external_ref')) {
      context.handle(
        _externalRefMeta,
        externalRef.isAcceptableOrUnknown(
          data['external_ref']!,
          _externalRefMeta,
        ),
      );
    }
    if (data.containsKey('reversed_entry_uuid')) {
      context.handle(
        _reversedEntryUuidMeta,
        reversedEntryUuid.isAcceptableOrUnknown(
          data['reversed_entry_uuid']!,
          _reversedEntryUuidMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uuid};
  @override
  EntryRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return EntryRow(
      uuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uuid'],
      )!,
      ownerId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}owner_id'],
      )!,
      syncSeq: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sync_seq'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      syncScope: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sync_scope'],
      )!,
      date: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}date'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      merchantUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}merchant_uuid'],
      ),
      memo: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}memo'],
      ),
      externalRef: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}external_ref'],
      ),
      reversedEntryUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}reversed_entry_uuid'],
      ),
    );
  }

  @override
  $EntriesTable createAlias(String alias) {
    return $EntriesTable(attachedDatabase, alias);
  }
}

class EntryRow extends DataClass implements Insertable<EntryRow> {
  /// Client-generated UUIDv7 primary key (never AUTOINCREMENT).
  final String uuid;

  /// Single-user placeholder; re-keyed on future cloud sign-in.
  final String ownerId;

  /// Monotonic server cursor watermark.
  final int syncSeq;

  /// Last modification timestamp in epoch milliseconds.
  final int updatedAt;

  /// Soft-delete tombstone in epoch milliseconds (`null` = live row).
  final int? deletedAt;

  /// `'local_only'` | `'cloud_private'`.
  final String syncScope;
  final String date;
  final String kind;
  final String status;
  final String? merchantUuid;
  final String? memo;
  final String? externalRef;
  final String? reversedEntryUuid;
  const EntryRow({
    required this.uuid,
    required this.ownerId,
    required this.syncSeq,
    required this.updatedAt,
    this.deletedAt,
    required this.syncScope,
    required this.date,
    required this.kind,
    required this.status,
    this.merchantUuid,
    this.memo,
    this.externalRef,
    this.reversedEntryUuid,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uuid'] = Variable<String>(uuid);
    map['owner_id'] = Variable<String>(ownerId);
    map['sync_seq'] = Variable<int>(syncSeq);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['sync_scope'] = Variable<String>(syncScope);
    map['date'] = Variable<String>(date);
    map['kind'] = Variable<String>(kind);
    map['status'] = Variable<String>(status);
    if (!nullToAbsent || merchantUuid != null) {
      map['merchant_uuid'] = Variable<String>(merchantUuid);
    }
    if (!nullToAbsent || memo != null) {
      map['memo'] = Variable<String>(memo);
    }
    if (!nullToAbsent || externalRef != null) {
      map['external_ref'] = Variable<String>(externalRef);
    }
    if (!nullToAbsent || reversedEntryUuid != null) {
      map['reversed_entry_uuid'] = Variable<String>(reversedEntryUuid);
    }
    return map;
  }

  EntriesCompanion toCompanion(bool nullToAbsent) {
    return EntriesCompanion(
      uuid: Value(uuid),
      ownerId: Value(ownerId),
      syncSeq: Value(syncSeq),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      syncScope: Value(syncScope),
      date: Value(date),
      kind: Value(kind),
      status: Value(status),
      merchantUuid: merchantUuid == null && nullToAbsent
          ? const Value.absent()
          : Value(merchantUuid),
      memo: memo == null && nullToAbsent ? const Value.absent() : Value(memo),
      externalRef: externalRef == null && nullToAbsent
          ? const Value.absent()
          : Value(externalRef),
      reversedEntryUuid: reversedEntryUuid == null && nullToAbsent
          ? const Value.absent()
          : Value(reversedEntryUuid),
    );
  }

  factory EntryRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return EntryRow(
      uuid: serializer.fromJson<String>(json['uuid']),
      ownerId: serializer.fromJson<String>(json['ownerId']),
      syncSeq: serializer.fromJson<int>(json['syncSeq']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      deletedAt: serializer.fromJson<int?>(json['deletedAt']),
      syncScope: serializer.fromJson<String>(json['syncScope']),
      date: serializer.fromJson<String>(json['date']),
      kind: serializer.fromJson<String>(json['kind']),
      status: serializer.fromJson<String>(json['status']),
      merchantUuid: serializer.fromJson<String?>(json['merchantUuid']),
      memo: serializer.fromJson<String?>(json['memo']),
      externalRef: serializer.fromJson<String?>(json['externalRef']),
      reversedEntryUuid: serializer.fromJson<String?>(
        json['reversedEntryUuid'],
      ),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uuid': serializer.toJson<String>(uuid),
      'ownerId': serializer.toJson<String>(ownerId),
      'syncSeq': serializer.toJson<int>(syncSeq),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'deletedAt': serializer.toJson<int?>(deletedAt),
      'syncScope': serializer.toJson<String>(syncScope),
      'date': serializer.toJson<String>(date),
      'kind': serializer.toJson<String>(kind),
      'status': serializer.toJson<String>(status),
      'merchantUuid': serializer.toJson<String?>(merchantUuid),
      'memo': serializer.toJson<String?>(memo),
      'externalRef': serializer.toJson<String?>(externalRef),
      'reversedEntryUuid': serializer.toJson<String?>(reversedEntryUuid),
    };
  }

  EntryRow copyWith({
    String? uuid,
    String? ownerId,
    int? syncSeq,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    String? syncScope,
    String? date,
    String? kind,
    String? status,
    Value<String?> merchantUuid = const Value.absent(),
    Value<String?> memo = const Value.absent(),
    Value<String?> externalRef = const Value.absent(),
    Value<String?> reversedEntryUuid = const Value.absent(),
  }) => EntryRow(
    uuid: uuid ?? this.uuid,
    ownerId: ownerId ?? this.ownerId,
    syncSeq: syncSeq ?? this.syncSeq,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    syncScope: syncScope ?? this.syncScope,
    date: date ?? this.date,
    kind: kind ?? this.kind,
    status: status ?? this.status,
    merchantUuid: merchantUuid.present ? merchantUuid.value : this.merchantUuid,
    memo: memo.present ? memo.value : this.memo,
    externalRef: externalRef.present ? externalRef.value : this.externalRef,
    reversedEntryUuid: reversedEntryUuid.present
        ? reversedEntryUuid.value
        : this.reversedEntryUuid,
  );
  EntryRow copyWithCompanion(EntriesCompanion data) {
    return EntryRow(
      uuid: data.uuid.present ? data.uuid.value : this.uuid,
      ownerId: data.ownerId.present ? data.ownerId.value : this.ownerId,
      syncSeq: data.syncSeq.present ? data.syncSeq.value : this.syncSeq,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      syncScope: data.syncScope.present ? data.syncScope.value : this.syncScope,
      date: data.date.present ? data.date.value : this.date,
      kind: data.kind.present ? data.kind.value : this.kind,
      status: data.status.present ? data.status.value : this.status,
      merchantUuid: data.merchantUuid.present
          ? data.merchantUuid.value
          : this.merchantUuid,
      memo: data.memo.present ? data.memo.value : this.memo,
      externalRef: data.externalRef.present
          ? data.externalRef.value
          : this.externalRef,
      reversedEntryUuid: data.reversedEntryUuid.present
          ? data.reversedEntryUuid.value
          : this.reversedEntryUuid,
    );
  }

  @override
  String toString() {
    return (StringBuffer('EntryRow(')
          ..write('uuid: $uuid, ')
          ..write('ownerId: $ownerId, ')
          ..write('syncSeq: $syncSeq, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('syncScope: $syncScope, ')
          ..write('date: $date, ')
          ..write('kind: $kind, ')
          ..write('status: $status, ')
          ..write('merchantUuid: $merchantUuid, ')
          ..write('memo: $memo, ')
          ..write('externalRef: $externalRef, ')
          ..write('reversedEntryUuid: $reversedEntryUuid')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    uuid,
    ownerId,
    syncSeq,
    updatedAt,
    deletedAt,
    syncScope,
    date,
    kind,
    status,
    merchantUuid,
    memo,
    externalRef,
    reversedEntryUuid,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is EntryRow &&
          other.uuid == this.uuid &&
          other.ownerId == this.ownerId &&
          other.syncSeq == this.syncSeq &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.syncScope == this.syncScope &&
          other.date == this.date &&
          other.kind == this.kind &&
          other.status == this.status &&
          other.merchantUuid == this.merchantUuid &&
          other.memo == this.memo &&
          other.externalRef == this.externalRef &&
          other.reversedEntryUuid == this.reversedEntryUuid);
}

class EntriesCompanion extends UpdateCompanion<EntryRow> {
  final Value<String> uuid;
  final Value<String> ownerId;
  final Value<int> syncSeq;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<String> syncScope;
  final Value<String> date;
  final Value<String> kind;
  final Value<String> status;
  final Value<String?> merchantUuid;
  final Value<String?> memo;
  final Value<String?> externalRef;
  final Value<String?> reversedEntryUuid;
  final Value<int> rowid;
  const EntriesCompanion({
    this.uuid = const Value.absent(),
    this.ownerId = const Value.absent(),
    this.syncSeq = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.syncScope = const Value.absent(),
    this.date = const Value.absent(),
    this.kind = const Value.absent(),
    this.status = const Value.absent(),
    this.merchantUuid = const Value.absent(),
    this.memo = const Value.absent(),
    this.externalRef = const Value.absent(),
    this.reversedEntryUuid = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  EntriesCompanion.insert({
    required String uuid,
    this.ownerId = const Value.absent(),
    this.syncSeq = const Value.absent(),
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    this.syncScope = const Value.absent(),
    required String date,
    required String kind,
    this.status = const Value.absent(),
    this.merchantUuid = const Value.absent(),
    this.memo = const Value.absent(),
    this.externalRef = const Value.absent(),
    this.reversedEntryUuid = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : uuid = Value(uuid),
       updatedAt = Value(updatedAt),
       date = Value(date),
       kind = Value(kind);
  static Insertable<EntryRow> custom({
    Expression<String>? uuid,
    Expression<String>? ownerId,
    Expression<int>? syncSeq,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<String>? syncScope,
    Expression<String>? date,
    Expression<String>? kind,
    Expression<String>? status,
    Expression<String>? merchantUuid,
    Expression<String>? memo,
    Expression<String>? externalRef,
    Expression<String>? reversedEntryUuid,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uuid != null) 'uuid': uuid,
      if (ownerId != null) 'owner_id': ownerId,
      if (syncSeq != null) 'sync_seq': syncSeq,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (syncScope != null) 'sync_scope': syncScope,
      if (date != null) 'date': date,
      if (kind != null) 'kind': kind,
      if (status != null) 'status': status,
      if (merchantUuid != null) 'merchant_uuid': merchantUuid,
      if (memo != null) 'memo': memo,
      if (externalRef != null) 'external_ref': externalRef,
      if (reversedEntryUuid != null) 'reversed_entry_uuid': reversedEntryUuid,
      if (rowid != null) 'rowid': rowid,
    });
  }

  EntriesCompanion copyWith({
    Value<String>? uuid,
    Value<String>? ownerId,
    Value<int>? syncSeq,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<String>? syncScope,
    Value<String>? date,
    Value<String>? kind,
    Value<String>? status,
    Value<String?>? merchantUuid,
    Value<String?>? memo,
    Value<String?>? externalRef,
    Value<String?>? reversedEntryUuid,
    Value<int>? rowid,
  }) {
    return EntriesCompanion(
      uuid: uuid ?? this.uuid,
      ownerId: ownerId ?? this.ownerId,
      syncSeq: syncSeq ?? this.syncSeq,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      syncScope: syncScope ?? this.syncScope,
      date: date ?? this.date,
      kind: kind ?? this.kind,
      status: status ?? this.status,
      merchantUuid: merchantUuid ?? this.merchantUuid,
      memo: memo ?? this.memo,
      externalRef: externalRef ?? this.externalRef,
      reversedEntryUuid: reversedEntryUuid ?? this.reversedEntryUuid,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uuid.present) {
      map['uuid'] = Variable<String>(uuid.value);
    }
    if (ownerId.present) {
      map['owner_id'] = Variable<String>(ownerId.value);
    }
    if (syncSeq.present) {
      map['sync_seq'] = Variable<int>(syncSeq.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (syncScope.present) {
      map['sync_scope'] = Variable<String>(syncScope.value);
    }
    if (date.present) {
      map['date'] = Variable<String>(date.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (merchantUuid.present) {
      map['merchant_uuid'] = Variable<String>(merchantUuid.value);
    }
    if (memo.present) {
      map['memo'] = Variable<String>(memo.value);
    }
    if (externalRef.present) {
      map['external_ref'] = Variable<String>(externalRef.value);
    }
    if (reversedEntryUuid.present) {
      map['reversed_entry_uuid'] = Variable<String>(reversedEntryUuid.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('EntriesCompanion(')
          ..write('uuid: $uuid, ')
          ..write('ownerId: $ownerId, ')
          ..write('syncSeq: $syncSeq, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('syncScope: $syncScope, ')
          ..write('date: $date, ')
          ..write('kind: $kind, ')
          ..write('status: $status, ')
          ..write('merchantUuid: $merchantUuid, ')
          ..write('memo: $memo, ')
          ..write('externalRef: $externalRef, ')
          ..write('reversedEntryUuid: $reversedEntryUuid, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PeopleTable extends People with TableInfo<$PeopleTable, PersonRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PeopleTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uuidMeta = const VerificationMeta('uuid');
  @override
  late final GeneratedColumn<String> uuid = GeneratedColumn<String>(
    'uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ownerIdMeta = const VerificationMeta(
    'ownerId',
  );
  @override
  late final GeneratedColumn<String> ownerId = GeneratedColumn<String>(
    'owner_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('local'),
  );
  static const VerificationMeta _syncSeqMeta = const VerificationMeta(
    'syncSeq',
  );
  @override
  late final GeneratedColumn<int> syncSeq = GeneratedColumn<int>(
    'sync_seq',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _syncScopeMeta = const VerificationMeta(
    'syncScope',
  );
  @override
  late final GeneratedColumn<String> syncScope = GeneratedColumn<String>(
    'sync_scope',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('cloud_private'),
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _isSelfMeta = const VerificationMeta('isSelf');
  @override
  late final GeneratedColumn<bool> isSelf = GeneratedColumn<bool>(
    'is_self',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_self" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _avatarColorMeta = const VerificationMeta(
    'avatarColor',
  );
  @override
  late final GeneratedColumn<String> avatarColor = GeneratedColumn<String>(
    'avatar_color',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _archivedMeta = const VerificationMeta(
    'archived',
  );
  @override
  late final GeneratedColumn<bool> archived = GeneratedColumn<bool>(
    'archived',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("archived" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    uuid,
    ownerId,
    syncSeq,
    updatedAt,
    deletedAt,
    syncScope,
    name,
    isSelf,
    avatarColor,
    archived,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'people';
  @override
  VerificationContext validateIntegrity(
    Insertable<PersonRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uuid')) {
      context.handle(
        _uuidMeta,
        uuid.isAcceptableOrUnknown(data['uuid']!, _uuidMeta),
      );
    } else if (isInserting) {
      context.missing(_uuidMeta);
    }
    if (data.containsKey('owner_id')) {
      context.handle(
        _ownerIdMeta,
        ownerId.isAcceptableOrUnknown(data['owner_id']!, _ownerIdMeta),
      );
    }
    if (data.containsKey('sync_seq')) {
      context.handle(
        _syncSeqMeta,
        syncSeq.isAcceptableOrUnknown(data['sync_seq']!, _syncSeqMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('sync_scope')) {
      context.handle(
        _syncScopeMeta,
        syncScope.isAcceptableOrUnknown(data['sync_scope']!, _syncScopeMeta),
      );
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('is_self')) {
      context.handle(
        _isSelfMeta,
        isSelf.isAcceptableOrUnknown(data['is_self']!, _isSelfMeta),
      );
    }
    if (data.containsKey('avatar_color')) {
      context.handle(
        _avatarColorMeta,
        avatarColor.isAcceptableOrUnknown(
          data['avatar_color']!,
          _avatarColorMeta,
        ),
      );
    }
    if (data.containsKey('archived')) {
      context.handle(
        _archivedMeta,
        archived.isAcceptableOrUnknown(data['archived']!, _archivedMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uuid};
  @override
  PersonRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PersonRow(
      uuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uuid'],
      )!,
      ownerId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}owner_id'],
      )!,
      syncSeq: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sync_seq'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      syncScope: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sync_scope'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      isSelf: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_self'],
      )!,
      avatarColor: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}avatar_color'],
      ),
      archived: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}archived'],
      )!,
    );
  }

  @override
  $PeopleTable createAlias(String alias) {
    return $PeopleTable(attachedDatabase, alias);
  }
}

class PersonRow extends DataClass implements Insertable<PersonRow> {
  /// Client-generated UUIDv7 primary key (never AUTOINCREMENT).
  final String uuid;

  /// Single-user placeholder; re-keyed on future cloud sign-in.
  final String ownerId;

  /// Monotonic server cursor watermark.
  final int syncSeq;

  /// Last modification timestamp in epoch milliseconds.
  final int updatedAt;

  /// Soft-delete tombstone in epoch milliseconds (`null` = live row).
  final int? deletedAt;

  /// `'local_only'` | `'cloud_private'`.
  final String syncScope;
  final String name;
  final bool isSelf;
  final String? avatarColor;
  final bool archived;
  const PersonRow({
    required this.uuid,
    required this.ownerId,
    required this.syncSeq,
    required this.updatedAt,
    this.deletedAt,
    required this.syncScope,
    required this.name,
    required this.isSelf,
    this.avatarColor,
    required this.archived,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uuid'] = Variable<String>(uuid);
    map['owner_id'] = Variable<String>(ownerId);
    map['sync_seq'] = Variable<int>(syncSeq);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['sync_scope'] = Variable<String>(syncScope);
    map['name'] = Variable<String>(name);
    map['is_self'] = Variable<bool>(isSelf);
    if (!nullToAbsent || avatarColor != null) {
      map['avatar_color'] = Variable<String>(avatarColor);
    }
    map['archived'] = Variable<bool>(archived);
    return map;
  }

  PeopleCompanion toCompanion(bool nullToAbsent) {
    return PeopleCompanion(
      uuid: Value(uuid),
      ownerId: Value(ownerId),
      syncSeq: Value(syncSeq),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      syncScope: Value(syncScope),
      name: Value(name),
      isSelf: Value(isSelf),
      avatarColor: avatarColor == null && nullToAbsent
          ? const Value.absent()
          : Value(avatarColor),
      archived: Value(archived),
    );
  }

  factory PersonRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PersonRow(
      uuid: serializer.fromJson<String>(json['uuid']),
      ownerId: serializer.fromJson<String>(json['ownerId']),
      syncSeq: serializer.fromJson<int>(json['syncSeq']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      deletedAt: serializer.fromJson<int?>(json['deletedAt']),
      syncScope: serializer.fromJson<String>(json['syncScope']),
      name: serializer.fromJson<String>(json['name']),
      isSelf: serializer.fromJson<bool>(json['isSelf']),
      avatarColor: serializer.fromJson<String?>(json['avatarColor']),
      archived: serializer.fromJson<bool>(json['archived']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uuid': serializer.toJson<String>(uuid),
      'ownerId': serializer.toJson<String>(ownerId),
      'syncSeq': serializer.toJson<int>(syncSeq),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'deletedAt': serializer.toJson<int?>(deletedAt),
      'syncScope': serializer.toJson<String>(syncScope),
      'name': serializer.toJson<String>(name),
      'isSelf': serializer.toJson<bool>(isSelf),
      'avatarColor': serializer.toJson<String?>(avatarColor),
      'archived': serializer.toJson<bool>(archived),
    };
  }

  PersonRow copyWith({
    String? uuid,
    String? ownerId,
    int? syncSeq,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    String? syncScope,
    String? name,
    bool? isSelf,
    Value<String?> avatarColor = const Value.absent(),
    bool? archived,
  }) => PersonRow(
    uuid: uuid ?? this.uuid,
    ownerId: ownerId ?? this.ownerId,
    syncSeq: syncSeq ?? this.syncSeq,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    syncScope: syncScope ?? this.syncScope,
    name: name ?? this.name,
    isSelf: isSelf ?? this.isSelf,
    avatarColor: avatarColor.present ? avatarColor.value : this.avatarColor,
    archived: archived ?? this.archived,
  );
  PersonRow copyWithCompanion(PeopleCompanion data) {
    return PersonRow(
      uuid: data.uuid.present ? data.uuid.value : this.uuid,
      ownerId: data.ownerId.present ? data.ownerId.value : this.ownerId,
      syncSeq: data.syncSeq.present ? data.syncSeq.value : this.syncSeq,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      syncScope: data.syncScope.present ? data.syncScope.value : this.syncScope,
      name: data.name.present ? data.name.value : this.name,
      isSelf: data.isSelf.present ? data.isSelf.value : this.isSelf,
      avatarColor: data.avatarColor.present
          ? data.avatarColor.value
          : this.avatarColor,
      archived: data.archived.present ? data.archived.value : this.archived,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PersonRow(')
          ..write('uuid: $uuid, ')
          ..write('ownerId: $ownerId, ')
          ..write('syncSeq: $syncSeq, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('syncScope: $syncScope, ')
          ..write('name: $name, ')
          ..write('isSelf: $isSelf, ')
          ..write('avatarColor: $avatarColor, ')
          ..write('archived: $archived')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    uuid,
    ownerId,
    syncSeq,
    updatedAt,
    deletedAt,
    syncScope,
    name,
    isSelf,
    avatarColor,
    archived,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PersonRow &&
          other.uuid == this.uuid &&
          other.ownerId == this.ownerId &&
          other.syncSeq == this.syncSeq &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.syncScope == this.syncScope &&
          other.name == this.name &&
          other.isSelf == this.isSelf &&
          other.avatarColor == this.avatarColor &&
          other.archived == this.archived);
}

class PeopleCompanion extends UpdateCompanion<PersonRow> {
  final Value<String> uuid;
  final Value<String> ownerId;
  final Value<int> syncSeq;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<String> syncScope;
  final Value<String> name;
  final Value<bool> isSelf;
  final Value<String?> avatarColor;
  final Value<bool> archived;
  final Value<int> rowid;
  const PeopleCompanion({
    this.uuid = const Value.absent(),
    this.ownerId = const Value.absent(),
    this.syncSeq = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.syncScope = const Value.absent(),
    this.name = const Value.absent(),
    this.isSelf = const Value.absent(),
    this.avatarColor = const Value.absent(),
    this.archived = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PeopleCompanion.insert({
    required String uuid,
    this.ownerId = const Value.absent(),
    this.syncSeq = const Value.absent(),
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    this.syncScope = const Value.absent(),
    required String name,
    this.isSelf = const Value.absent(),
    this.avatarColor = const Value.absent(),
    this.archived = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : uuid = Value(uuid),
       updatedAt = Value(updatedAt),
       name = Value(name);
  static Insertable<PersonRow> custom({
    Expression<String>? uuid,
    Expression<String>? ownerId,
    Expression<int>? syncSeq,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<String>? syncScope,
    Expression<String>? name,
    Expression<bool>? isSelf,
    Expression<String>? avatarColor,
    Expression<bool>? archived,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uuid != null) 'uuid': uuid,
      if (ownerId != null) 'owner_id': ownerId,
      if (syncSeq != null) 'sync_seq': syncSeq,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (syncScope != null) 'sync_scope': syncScope,
      if (name != null) 'name': name,
      if (isSelf != null) 'is_self': isSelf,
      if (avatarColor != null) 'avatar_color': avatarColor,
      if (archived != null) 'archived': archived,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PeopleCompanion copyWith({
    Value<String>? uuid,
    Value<String>? ownerId,
    Value<int>? syncSeq,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<String>? syncScope,
    Value<String>? name,
    Value<bool>? isSelf,
    Value<String?>? avatarColor,
    Value<bool>? archived,
    Value<int>? rowid,
  }) {
    return PeopleCompanion(
      uuid: uuid ?? this.uuid,
      ownerId: ownerId ?? this.ownerId,
      syncSeq: syncSeq ?? this.syncSeq,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      syncScope: syncScope ?? this.syncScope,
      name: name ?? this.name,
      isSelf: isSelf ?? this.isSelf,
      avatarColor: avatarColor ?? this.avatarColor,
      archived: archived ?? this.archived,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uuid.present) {
      map['uuid'] = Variable<String>(uuid.value);
    }
    if (ownerId.present) {
      map['owner_id'] = Variable<String>(ownerId.value);
    }
    if (syncSeq.present) {
      map['sync_seq'] = Variable<int>(syncSeq.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (syncScope.present) {
      map['sync_scope'] = Variable<String>(syncScope.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (isSelf.present) {
      map['is_self'] = Variable<bool>(isSelf.value);
    }
    if (avatarColor.present) {
      map['avatar_color'] = Variable<String>(avatarColor.value);
    }
    if (archived.present) {
      map['archived'] = Variable<bool>(archived.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PeopleCompanion(')
          ..write('uuid: $uuid, ')
          ..write('ownerId: $ownerId, ')
          ..write('syncSeq: $syncSeq, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('syncScope: $syncScope, ')
          ..write('name: $name, ')
          ..write('isSelf: $isSelf, ')
          ..write('avatarColor: $avatarColor, ')
          ..write('archived: $archived, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PostingsTable extends Postings
    with TableInfo<$PostingsTable, PostingRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PostingsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uuidMeta = const VerificationMeta('uuid');
  @override
  late final GeneratedColumn<String> uuid = GeneratedColumn<String>(
    'uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ownerIdMeta = const VerificationMeta(
    'ownerId',
  );
  @override
  late final GeneratedColumn<String> ownerId = GeneratedColumn<String>(
    'owner_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('local'),
  );
  static const VerificationMeta _syncSeqMeta = const VerificationMeta(
    'syncSeq',
  );
  @override
  late final GeneratedColumn<int> syncSeq = GeneratedColumn<int>(
    'sync_seq',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _syncScopeMeta = const VerificationMeta(
    'syncScope',
  );
  @override
  late final GeneratedColumn<String> syncScope = GeneratedColumn<String>(
    'sync_scope',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('cloud_private'),
  );
  static const VerificationMeta _entryUuidMeta = const VerificationMeta(
    'entryUuid',
  );
  @override
  late final GeneratedColumn<String> entryUuid = GeneratedColumn<String>(
    'entry_uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES entries (uuid) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _accountUuidMeta = const VerificationMeta(
    'accountUuid',
  );
  @override
  late final GeneratedColumn<String> accountUuid = GeneratedColumn<String>(
    'account_uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES accounts (uuid) ON DELETE RESTRICT',
    ),
  );
  static const VerificationMeta _personUuidMeta = const VerificationMeta(
    'personUuid',
  );
  @override
  late final GeneratedColumn<String> personUuid = GeneratedColumn<String>(
    'person_uuid',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES people (uuid) ON DELETE RESTRICT',
    ),
  );
  static const VerificationMeta _debitMinorMeta = const VerificationMeta(
    'debitMinor',
  );
  @override
  late final GeneratedColumn<int> debitMinor = GeneratedColumn<int>(
    'debit_minor',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _creditMinorMeta = const VerificationMeta(
    'creditMinor',
  );
  @override
  late final GeneratedColumn<int> creditMinor = GeneratedColumn<int>(
    'credit_minor',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _currencyCodeMeta = const VerificationMeta(
    'currencyCode',
  );
  @override
  late final GeneratedColumn<String> currencyCode = GeneratedColumn<String>(
    'currency_code',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES currencies (code) ON DELETE RESTRICT',
    ),
  );
  static const VerificationMeta _dueDateMeta = const VerificationMeta(
    'dueDate',
  );
  @override
  late final GeneratedColumn<String> dueDate = GeneratedColumn<String>(
    'due_date',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    uuid,
    ownerId,
    syncSeq,
    updatedAt,
    deletedAt,
    syncScope,
    entryUuid,
    accountUuid,
    personUuid,
    debitMinor,
    creditMinor,
    currencyCode,
    dueDate,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'postings';
  @override
  VerificationContext validateIntegrity(
    Insertable<PostingRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uuid')) {
      context.handle(
        _uuidMeta,
        uuid.isAcceptableOrUnknown(data['uuid']!, _uuidMeta),
      );
    } else if (isInserting) {
      context.missing(_uuidMeta);
    }
    if (data.containsKey('owner_id')) {
      context.handle(
        _ownerIdMeta,
        ownerId.isAcceptableOrUnknown(data['owner_id']!, _ownerIdMeta),
      );
    }
    if (data.containsKey('sync_seq')) {
      context.handle(
        _syncSeqMeta,
        syncSeq.isAcceptableOrUnknown(data['sync_seq']!, _syncSeqMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('sync_scope')) {
      context.handle(
        _syncScopeMeta,
        syncScope.isAcceptableOrUnknown(data['sync_scope']!, _syncScopeMeta),
      );
    }
    if (data.containsKey('entry_uuid')) {
      context.handle(
        _entryUuidMeta,
        entryUuid.isAcceptableOrUnknown(data['entry_uuid']!, _entryUuidMeta),
      );
    } else if (isInserting) {
      context.missing(_entryUuidMeta);
    }
    if (data.containsKey('account_uuid')) {
      context.handle(
        _accountUuidMeta,
        accountUuid.isAcceptableOrUnknown(
          data['account_uuid']!,
          _accountUuidMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_accountUuidMeta);
    }
    if (data.containsKey('person_uuid')) {
      context.handle(
        _personUuidMeta,
        personUuid.isAcceptableOrUnknown(data['person_uuid']!, _personUuidMeta),
      );
    }
    if (data.containsKey('debit_minor')) {
      context.handle(
        _debitMinorMeta,
        debitMinor.isAcceptableOrUnknown(data['debit_minor']!, _debitMinorMeta),
      );
    }
    if (data.containsKey('credit_minor')) {
      context.handle(
        _creditMinorMeta,
        creditMinor.isAcceptableOrUnknown(
          data['credit_minor']!,
          _creditMinorMeta,
        ),
      );
    }
    if (data.containsKey('currency_code')) {
      context.handle(
        _currencyCodeMeta,
        currencyCode.isAcceptableOrUnknown(
          data['currency_code']!,
          _currencyCodeMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_currencyCodeMeta);
    }
    if (data.containsKey('due_date')) {
      context.handle(
        _dueDateMeta,
        dueDate.isAcceptableOrUnknown(data['due_date']!, _dueDateMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uuid};
  @override
  PostingRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PostingRow(
      uuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uuid'],
      )!,
      ownerId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}owner_id'],
      )!,
      syncSeq: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sync_seq'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      syncScope: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sync_scope'],
      )!,
      entryUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}entry_uuid'],
      )!,
      accountUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}account_uuid'],
      )!,
      personUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}person_uuid'],
      ),
      debitMinor: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}debit_minor'],
      )!,
      creditMinor: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}credit_minor'],
      )!,
      currencyCode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}currency_code'],
      )!,
      dueDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}due_date'],
      ),
    );
  }

  @override
  $PostingsTable createAlias(String alias) {
    return $PostingsTable(attachedDatabase, alias);
  }
}

class PostingRow extends DataClass implements Insertable<PostingRow> {
  /// Client-generated UUIDv7 primary key (never AUTOINCREMENT).
  final String uuid;

  /// Single-user placeholder; re-keyed on future cloud sign-in.
  final String ownerId;

  /// Monotonic server cursor watermark.
  final int syncSeq;

  /// Last modification timestamp in epoch milliseconds.
  final int updatedAt;

  /// Soft-delete tombstone in epoch milliseconds (`null` = live row).
  final int? deletedAt;

  /// `'local_only'` | `'cloud_private'`.
  final String syncScope;
  final String entryUuid;
  final String accountUuid;
  final String? personUuid;
  final int debitMinor;
  final int creditMinor;
  final String currencyCode;
  final String? dueDate;
  const PostingRow({
    required this.uuid,
    required this.ownerId,
    required this.syncSeq,
    required this.updatedAt,
    this.deletedAt,
    required this.syncScope,
    required this.entryUuid,
    required this.accountUuid,
    this.personUuid,
    required this.debitMinor,
    required this.creditMinor,
    required this.currencyCode,
    this.dueDate,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uuid'] = Variable<String>(uuid);
    map['owner_id'] = Variable<String>(ownerId);
    map['sync_seq'] = Variable<int>(syncSeq);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['sync_scope'] = Variable<String>(syncScope);
    map['entry_uuid'] = Variable<String>(entryUuid);
    map['account_uuid'] = Variable<String>(accountUuid);
    if (!nullToAbsent || personUuid != null) {
      map['person_uuid'] = Variable<String>(personUuid);
    }
    map['debit_minor'] = Variable<int>(debitMinor);
    map['credit_minor'] = Variable<int>(creditMinor);
    map['currency_code'] = Variable<String>(currencyCode);
    if (!nullToAbsent || dueDate != null) {
      map['due_date'] = Variable<String>(dueDate);
    }
    return map;
  }

  PostingsCompanion toCompanion(bool nullToAbsent) {
    return PostingsCompanion(
      uuid: Value(uuid),
      ownerId: Value(ownerId),
      syncSeq: Value(syncSeq),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      syncScope: Value(syncScope),
      entryUuid: Value(entryUuid),
      accountUuid: Value(accountUuid),
      personUuid: personUuid == null && nullToAbsent
          ? const Value.absent()
          : Value(personUuid),
      debitMinor: Value(debitMinor),
      creditMinor: Value(creditMinor),
      currencyCode: Value(currencyCode),
      dueDate: dueDate == null && nullToAbsent
          ? const Value.absent()
          : Value(dueDate),
    );
  }

  factory PostingRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PostingRow(
      uuid: serializer.fromJson<String>(json['uuid']),
      ownerId: serializer.fromJson<String>(json['ownerId']),
      syncSeq: serializer.fromJson<int>(json['syncSeq']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      deletedAt: serializer.fromJson<int?>(json['deletedAt']),
      syncScope: serializer.fromJson<String>(json['syncScope']),
      entryUuid: serializer.fromJson<String>(json['entryUuid']),
      accountUuid: serializer.fromJson<String>(json['accountUuid']),
      personUuid: serializer.fromJson<String?>(json['personUuid']),
      debitMinor: serializer.fromJson<int>(json['debitMinor']),
      creditMinor: serializer.fromJson<int>(json['creditMinor']),
      currencyCode: serializer.fromJson<String>(json['currencyCode']),
      dueDate: serializer.fromJson<String?>(json['dueDate']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uuid': serializer.toJson<String>(uuid),
      'ownerId': serializer.toJson<String>(ownerId),
      'syncSeq': serializer.toJson<int>(syncSeq),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'deletedAt': serializer.toJson<int?>(deletedAt),
      'syncScope': serializer.toJson<String>(syncScope),
      'entryUuid': serializer.toJson<String>(entryUuid),
      'accountUuid': serializer.toJson<String>(accountUuid),
      'personUuid': serializer.toJson<String?>(personUuid),
      'debitMinor': serializer.toJson<int>(debitMinor),
      'creditMinor': serializer.toJson<int>(creditMinor),
      'currencyCode': serializer.toJson<String>(currencyCode),
      'dueDate': serializer.toJson<String?>(dueDate),
    };
  }

  PostingRow copyWith({
    String? uuid,
    String? ownerId,
    int? syncSeq,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    String? syncScope,
    String? entryUuid,
    String? accountUuid,
    Value<String?> personUuid = const Value.absent(),
    int? debitMinor,
    int? creditMinor,
    String? currencyCode,
    Value<String?> dueDate = const Value.absent(),
  }) => PostingRow(
    uuid: uuid ?? this.uuid,
    ownerId: ownerId ?? this.ownerId,
    syncSeq: syncSeq ?? this.syncSeq,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    syncScope: syncScope ?? this.syncScope,
    entryUuid: entryUuid ?? this.entryUuid,
    accountUuid: accountUuid ?? this.accountUuid,
    personUuid: personUuid.present ? personUuid.value : this.personUuid,
    debitMinor: debitMinor ?? this.debitMinor,
    creditMinor: creditMinor ?? this.creditMinor,
    currencyCode: currencyCode ?? this.currencyCode,
    dueDate: dueDate.present ? dueDate.value : this.dueDate,
  );
  PostingRow copyWithCompanion(PostingsCompanion data) {
    return PostingRow(
      uuid: data.uuid.present ? data.uuid.value : this.uuid,
      ownerId: data.ownerId.present ? data.ownerId.value : this.ownerId,
      syncSeq: data.syncSeq.present ? data.syncSeq.value : this.syncSeq,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      syncScope: data.syncScope.present ? data.syncScope.value : this.syncScope,
      entryUuid: data.entryUuid.present ? data.entryUuid.value : this.entryUuid,
      accountUuid: data.accountUuid.present
          ? data.accountUuid.value
          : this.accountUuid,
      personUuid: data.personUuid.present
          ? data.personUuid.value
          : this.personUuid,
      debitMinor: data.debitMinor.present
          ? data.debitMinor.value
          : this.debitMinor,
      creditMinor: data.creditMinor.present
          ? data.creditMinor.value
          : this.creditMinor,
      currencyCode: data.currencyCode.present
          ? data.currencyCode.value
          : this.currencyCode,
      dueDate: data.dueDate.present ? data.dueDate.value : this.dueDate,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PostingRow(')
          ..write('uuid: $uuid, ')
          ..write('ownerId: $ownerId, ')
          ..write('syncSeq: $syncSeq, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('syncScope: $syncScope, ')
          ..write('entryUuid: $entryUuid, ')
          ..write('accountUuid: $accountUuid, ')
          ..write('personUuid: $personUuid, ')
          ..write('debitMinor: $debitMinor, ')
          ..write('creditMinor: $creditMinor, ')
          ..write('currencyCode: $currencyCode, ')
          ..write('dueDate: $dueDate')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    uuid,
    ownerId,
    syncSeq,
    updatedAt,
    deletedAt,
    syncScope,
    entryUuid,
    accountUuid,
    personUuid,
    debitMinor,
    creditMinor,
    currencyCode,
    dueDate,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PostingRow &&
          other.uuid == this.uuid &&
          other.ownerId == this.ownerId &&
          other.syncSeq == this.syncSeq &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.syncScope == this.syncScope &&
          other.entryUuid == this.entryUuid &&
          other.accountUuid == this.accountUuid &&
          other.personUuid == this.personUuid &&
          other.debitMinor == this.debitMinor &&
          other.creditMinor == this.creditMinor &&
          other.currencyCode == this.currencyCode &&
          other.dueDate == this.dueDate);
}

class PostingsCompanion extends UpdateCompanion<PostingRow> {
  final Value<String> uuid;
  final Value<String> ownerId;
  final Value<int> syncSeq;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<String> syncScope;
  final Value<String> entryUuid;
  final Value<String> accountUuid;
  final Value<String?> personUuid;
  final Value<int> debitMinor;
  final Value<int> creditMinor;
  final Value<String> currencyCode;
  final Value<String?> dueDate;
  final Value<int> rowid;
  const PostingsCompanion({
    this.uuid = const Value.absent(),
    this.ownerId = const Value.absent(),
    this.syncSeq = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.syncScope = const Value.absent(),
    this.entryUuid = const Value.absent(),
    this.accountUuid = const Value.absent(),
    this.personUuid = const Value.absent(),
    this.debitMinor = const Value.absent(),
    this.creditMinor = const Value.absent(),
    this.currencyCode = const Value.absent(),
    this.dueDate = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PostingsCompanion.insert({
    required String uuid,
    this.ownerId = const Value.absent(),
    this.syncSeq = const Value.absent(),
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    this.syncScope = const Value.absent(),
    required String entryUuid,
    required String accountUuid,
    this.personUuid = const Value.absent(),
    this.debitMinor = const Value.absent(),
    this.creditMinor = const Value.absent(),
    required String currencyCode,
    this.dueDate = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : uuid = Value(uuid),
       updatedAt = Value(updatedAt),
       entryUuid = Value(entryUuid),
       accountUuid = Value(accountUuid),
       currencyCode = Value(currencyCode);
  static Insertable<PostingRow> custom({
    Expression<String>? uuid,
    Expression<String>? ownerId,
    Expression<int>? syncSeq,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<String>? syncScope,
    Expression<String>? entryUuid,
    Expression<String>? accountUuid,
    Expression<String>? personUuid,
    Expression<int>? debitMinor,
    Expression<int>? creditMinor,
    Expression<String>? currencyCode,
    Expression<String>? dueDate,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uuid != null) 'uuid': uuid,
      if (ownerId != null) 'owner_id': ownerId,
      if (syncSeq != null) 'sync_seq': syncSeq,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (syncScope != null) 'sync_scope': syncScope,
      if (entryUuid != null) 'entry_uuid': entryUuid,
      if (accountUuid != null) 'account_uuid': accountUuid,
      if (personUuid != null) 'person_uuid': personUuid,
      if (debitMinor != null) 'debit_minor': debitMinor,
      if (creditMinor != null) 'credit_minor': creditMinor,
      if (currencyCode != null) 'currency_code': currencyCode,
      if (dueDate != null) 'due_date': dueDate,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PostingsCompanion copyWith({
    Value<String>? uuid,
    Value<String>? ownerId,
    Value<int>? syncSeq,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<String>? syncScope,
    Value<String>? entryUuid,
    Value<String>? accountUuid,
    Value<String?>? personUuid,
    Value<int>? debitMinor,
    Value<int>? creditMinor,
    Value<String>? currencyCode,
    Value<String?>? dueDate,
    Value<int>? rowid,
  }) {
    return PostingsCompanion(
      uuid: uuid ?? this.uuid,
      ownerId: ownerId ?? this.ownerId,
      syncSeq: syncSeq ?? this.syncSeq,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      syncScope: syncScope ?? this.syncScope,
      entryUuid: entryUuid ?? this.entryUuid,
      accountUuid: accountUuid ?? this.accountUuid,
      personUuid: personUuid ?? this.personUuid,
      debitMinor: debitMinor ?? this.debitMinor,
      creditMinor: creditMinor ?? this.creditMinor,
      currencyCode: currencyCode ?? this.currencyCode,
      dueDate: dueDate ?? this.dueDate,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uuid.present) {
      map['uuid'] = Variable<String>(uuid.value);
    }
    if (ownerId.present) {
      map['owner_id'] = Variable<String>(ownerId.value);
    }
    if (syncSeq.present) {
      map['sync_seq'] = Variable<int>(syncSeq.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (syncScope.present) {
      map['sync_scope'] = Variable<String>(syncScope.value);
    }
    if (entryUuid.present) {
      map['entry_uuid'] = Variable<String>(entryUuid.value);
    }
    if (accountUuid.present) {
      map['account_uuid'] = Variable<String>(accountUuid.value);
    }
    if (personUuid.present) {
      map['person_uuid'] = Variable<String>(personUuid.value);
    }
    if (debitMinor.present) {
      map['debit_minor'] = Variable<int>(debitMinor.value);
    }
    if (creditMinor.present) {
      map['credit_minor'] = Variable<int>(creditMinor.value);
    }
    if (currencyCode.present) {
      map['currency_code'] = Variable<String>(currencyCode.value);
    }
    if (dueDate.present) {
      map['due_date'] = Variable<String>(dueDate.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PostingsCompanion(')
          ..write('uuid: $uuid, ')
          ..write('ownerId: $ownerId, ')
          ..write('syncSeq: $syncSeq, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('syncScope: $syncScope, ')
          ..write('entryUuid: $entryUuid, ')
          ..write('accountUuid: $accountUuid, ')
          ..write('personUuid: $personUuid, ')
          ..write('debitMinor: $debitMinor, ')
          ..write('creditMinor: $creditMinor, ')
          ..write('currencyCode: $currencyCode, ')
          ..write('dueDate: $dueDate, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PostingTagsTable extends PostingTags
    with TableInfo<$PostingTagsTable, PostingTagRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PostingTagsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _postingUuidMeta = const VerificationMeta(
    'postingUuid',
  );
  @override
  late final GeneratedColumn<String> postingUuid = GeneratedColumn<String>(
    'posting_uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES postings (uuid) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _tagUuidMeta = const VerificationMeta(
    'tagUuid',
  );
  @override
  late final GeneratedColumn<String> tagUuid = GeneratedColumn<String>(
    'tag_uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES ledger_tags (uuid) ON DELETE CASCADE',
    ),
  );
  @override
  List<GeneratedColumn> get $columns => [postingUuid, tagUuid];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'posting_tags';
  @override
  VerificationContext validateIntegrity(
    Insertable<PostingTagRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('posting_uuid')) {
      context.handle(
        _postingUuidMeta,
        postingUuid.isAcceptableOrUnknown(
          data['posting_uuid']!,
          _postingUuidMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_postingUuidMeta);
    }
    if (data.containsKey('tag_uuid')) {
      context.handle(
        _tagUuidMeta,
        tagUuid.isAcceptableOrUnknown(data['tag_uuid']!, _tagUuidMeta),
      );
    } else if (isInserting) {
      context.missing(_tagUuidMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {postingUuid, tagUuid};
  @override
  PostingTagRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PostingTagRow(
      postingUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}posting_uuid'],
      )!,
      tagUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tag_uuid'],
      )!,
    );
  }

  @override
  $PostingTagsTable createAlias(String alias) {
    return $PostingTagsTable(attachedDatabase, alias);
  }
}

class PostingTagRow extends DataClass implements Insertable<PostingTagRow> {
  final String postingUuid;
  final String tagUuid;
  const PostingTagRow({required this.postingUuid, required this.tagUuid});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['posting_uuid'] = Variable<String>(postingUuid);
    map['tag_uuid'] = Variable<String>(tagUuid);
    return map;
  }

  PostingTagsCompanion toCompanion(bool nullToAbsent) {
    return PostingTagsCompanion(
      postingUuid: Value(postingUuid),
      tagUuid: Value(tagUuid),
    );
  }

  factory PostingTagRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PostingTagRow(
      postingUuid: serializer.fromJson<String>(json['postingUuid']),
      tagUuid: serializer.fromJson<String>(json['tagUuid']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'postingUuid': serializer.toJson<String>(postingUuid),
      'tagUuid': serializer.toJson<String>(tagUuid),
    };
  }

  PostingTagRow copyWith({String? postingUuid, String? tagUuid}) =>
      PostingTagRow(
        postingUuid: postingUuid ?? this.postingUuid,
        tagUuid: tagUuid ?? this.tagUuid,
      );
  PostingTagRow copyWithCompanion(PostingTagsCompanion data) {
    return PostingTagRow(
      postingUuid: data.postingUuid.present
          ? data.postingUuid.value
          : this.postingUuid,
      tagUuid: data.tagUuid.present ? data.tagUuid.value : this.tagUuid,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PostingTagRow(')
          ..write('postingUuid: $postingUuid, ')
          ..write('tagUuid: $tagUuid')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(postingUuid, tagUuid);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PostingTagRow &&
          other.postingUuid == this.postingUuid &&
          other.tagUuid == this.tagUuid);
}

class PostingTagsCompanion extends UpdateCompanion<PostingTagRow> {
  final Value<String> postingUuid;
  final Value<String> tagUuid;
  final Value<int> rowid;
  const PostingTagsCompanion({
    this.postingUuid = const Value.absent(),
    this.tagUuid = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PostingTagsCompanion.insert({
    required String postingUuid,
    required String tagUuid,
    this.rowid = const Value.absent(),
  }) : postingUuid = Value(postingUuid),
       tagUuid = Value(tagUuid);
  static Insertable<PostingTagRow> custom({
    Expression<String>? postingUuid,
    Expression<String>? tagUuid,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (postingUuid != null) 'posting_uuid': postingUuid,
      if (tagUuid != null) 'tag_uuid': tagUuid,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PostingTagsCompanion copyWith({
    Value<String>? postingUuid,
    Value<String>? tagUuid,
    Value<int>? rowid,
  }) {
    return PostingTagsCompanion(
      postingUuid: postingUuid ?? this.postingUuid,
      tagUuid: tagUuid ?? this.tagUuid,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (postingUuid.present) {
      map['posting_uuid'] = Variable<String>(postingUuid.value);
    }
    if (tagUuid.present) {
      map['tag_uuid'] = Variable<String>(tagUuid.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PostingTagsCompanion(')
          ..write('postingUuid: $postingUuid, ')
          ..write('tagUuid: $tagUuid, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ScheduleCadencesTable extends ScheduleCadences
    with TableInfo<$ScheduleCadencesTable, ScheduleCadenceRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ScheduleCadencesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uuidMeta = const VerificationMeta('uuid');
  @override
  late final GeneratedColumn<String> uuid = GeneratedColumn<String>(
    'uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ownerIdMeta = const VerificationMeta(
    'ownerId',
  );
  @override
  late final GeneratedColumn<String> ownerId = GeneratedColumn<String>(
    'owner_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('local'),
  );
  static const VerificationMeta _syncSeqMeta = const VerificationMeta(
    'syncSeq',
  );
  @override
  late final GeneratedColumn<int> syncSeq = GeneratedColumn<int>(
    'sync_seq',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _syncScopeMeta = const VerificationMeta(
    'syncScope',
  );
  @override
  late final GeneratedColumn<String> syncScope = GeneratedColumn<String>(
    'sync_scope',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('cloud_private'),
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _intervalUnitMeta = const VerificationMeta(
    'intervalUnit',
  );
  @override
  late final GeneratedColumn<String> intervalUnit = GeneratedColumn<String>(
    'interval_unit',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _intervalCountMeta = const VerificationMeta(
    'intervalCount',
  );
  @override
  late final GeneratedColumn<int> intervalCount = GeneratedColumn<int>(
    'interval_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  static const VerificationMeta _dayOfMonthSpecMeta = const VerificationMeta(
    'dayOfMonthSpec',
  );
  @override
  late final GeneratedColumn<String> dayOfMonthSpec = GeneratedColumn<String>(
    'day_of_month_spec',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _activeMeta = const VerificationMeta('active');
  @override
  late final GeneratedColumn<bool> active = GeneratedColumn<bool>(
    'active',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("active" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  @override
  List<GeneratedColumn> get $columns => [
    uuid,
    ownerId,
    syncSeq,
    updatedAt,
    deletedAt,
    syncScope,
    name,
    intervalUnit,
    intervalCount,
    dayOfMonthSpec,
    active,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'schedule_cadences';
  @override
  VerificationContext validateIntegrity(
    Insertable<ScheduleCadenceRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uuid')) {
      context.handle(
        _uuidMeta,
        uuid.isAcceptableOrUnknown(data['uuid']!, _uuidMeta),
      );
    } else if (isInserting) {
      context.missing(_uuidMeta);
    }
    if (data.containsKey('owner_id')) {
      context.handle(
        _ownerIdMeta,
        ownerId.isAcceptableOrUnknown(data['owner_id']!, _ownerIdMeta),
      );
    }
    if (data.containsKey('sync_seq')) {
      context.handle(
        _syncSeqMeta,
        syncSeq.isAcceptableOrUnknown(data['sync_seq']!, _syncSeqMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('sync_scope')) {
      context.handle(
        _syncScopeMeta,
        syncScope.isAcceptableOrUnknown(data['sync_scope']!, _syncScopeMeta),
      );
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('interval_unit')) {
      context.handle(
        _intervalUnitMeta,
        intervalUnit.isAcceptableOrUnknown(
          data['interval_unit']!,
          _intervalUnitMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_intervalUnitMeta);
    }
    if (data.containsKey('interval_count')) {
      context.handle(
        _intervalCountMeta,
        intervalCount.isAcceptableOrUnknown(
          data['interval_count']!,
          _intervalCountMeta,
        ),
      );
    }
    if (data.containsKey('day_of_month_spec')) {
      context.handle(
        _dayOfMonthSpecMeta,
        dayOfMonthSpec.isAcceptableOrUnknown(
          data['day_of_month_spec']!,
          _dayOfMonthSpecMeta,
        ),
      );
    }
    if (data.containsKey('active')) {
      context.handle(
        _activeMeta,
        active.isAcceptableOrUnknown(data['active']!, _activeMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uuid};
  @override
  ScheduleCadenceRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ScheduleCadenceRow(
      uuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uuid'],
      )!,
      ownerId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}owner_id'],
      )!,
      syncSeq: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sync_seq'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      syncScope: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sync_scope'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      intervalUnit: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}interval_unit'],
      )!,
      intervalCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}interval_count'],
      )!,
      dayOfMonthSpec: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}day_of_month_spec'],
      ),
      active: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}active'],
      )!,
    );
  }

  @override
  $ScheduleCadencesTable createAlias(String alias) {
    return $ScheduleCadencesTable(attachedDatabase, alias);
  }
}

class ScheduleCadenceRow extends DataClass
    implements Insertable<ScheduleCadenceRow> {
  /// Client-generated UUIDv7 primary key (never AUTOINCREMENT).
  final String uuid;

  /// Single-user placeholder; re-keyed on future cloud sign-in.
  final String ownerId;

  /// Monotonic server cursor watermark.
  final int syncSeq;

  /// Last modification timestamp in epoch milliseconds.
  final int updatedAt;

  /// Soft-delete tombstone in epoch milliseconds (`null` = live row).
  final int? deletedAt;

  /// `'local_only'` | `'cloud_private'`.
  final String syncScope;
  final String name;
  final String intervalUnit;
  final int intervalCount;
  final String? dayOfMonthSpec;
  final bool active;
  const ScheduleCadenceRow({
    required this.uuid,
    required this.ownerId,
    required this.syncSeq,
    required this.updatedAt,
    this.deletedAt,
    required this.syncScope,
    required this.name,
    required this.intervalUnit,
    required this.intervalCount,
    this.dayOfMonthSpec,
    required this.active,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uuid'] = Variable<String>(uuid);
    map['owner_id'] = Variable<String>(ownerId);
    map['sync_seq'] = Variable<int>(syncSeq);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['sync_scope'] = Variable<String>(syncScope);
    map['name'] = Variable<String>(name);
    map['interval_unit'] = Variable<String>(intervalUnit);
    map['interval_count'] = Variable<int>(intervalCount);
    if (!nullToAbsent || dayOfMonthSpec != null) {
      map['day_of_month_spec'] = Variable<String>(dayOfMonthSpec);
    }
    map['active'] = Variable<bool>(active);
    return map;
  }

  ScheduleCadencesCompanion toCompanion(bool nullToAbsent) {
    return ScheduleCadencesCompanion(
      uuid: Value(uuid),
      ownerId: Value(ownerId),
      syncSeq: Value(syncSeq),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      syncScope: Value(syncScope),
      name: Value(name),
      intervalUnit: Value(intervalUnit),
      intervalCount: Value(intervalCount),
      dayOfMonthSpec: dayOfMonthSpec == null && nullToAbsent
          ? const Value.absent()
          : Value(dayOfMonthSpec),
      active: Value(active),
    );
  }

  factory ScheduleCadenceRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ScheduleCadenceRow(
      uuid: serializer.fromJson<String>(json['uuid']),
      ownerId: serializer.fromJson<String>(json['ownerId']),
      syncSeq: serializer.fromJson<int>(json['syncSeq']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      deletedAt: serializer.fromJson<int?>(json['deletedAt']),
      syncScope: serializer.fromJson<String>(json['syncScope']),
      name: serializer.fromJson<String>(json['name']),
      intervalUnit: serializer.fromJson<String>(json['intervalUnit']),
      intervalCount: serializer.fromJson<int>(json['intervalCount']),
      dayOfMonthSpec: serializer.fromJson<String?>(json['dayOfMonthSpec']),
      active: serializer.fromJson<bool>(json['active']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uuid': serializer.toJson<String>(uuid),
      'ownerId': serializer.toJson<String>(ownerId),
      'syncSeq': serializer.toJson<int>(syncSeq),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'deletedAt': serializer.toJson<int?>(deletedAt),
      'syncScope': serializer.toJson<String>(syncScope),
      'name': serializer.toJson<String>(name),
      'intervalUnit': serializer.toJson<String>(intervalUnit),
      'intervalCount': serializer.toJson<int>(intervalCount),
      'dayOfMonthSpec': serializer.toJson<String?>(dayOfMonthSpec),
      'active': serializer.toJson<bool>(active),
    };
  }

  ScheduleCadenceRow copyWith({
    String? uuid,
    String? ownerId,
    int? syncSeq,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    String? syncScope,
    String? name,
    String? intervalUnit,
    int? intervalCount,
    Value<String?> dayOfMonthSpec = const Value.absent(),
    bool? active,
  }) => ScheduleCadenceRow(
    uuid: uuid ?? this.uuid,
    ownerId: ownerId ?? this.ownerId,
    syncSeq: syncSeq ?? this.syncSeq,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    syncScope: syncScope ?? this.syncScope,
    name: name ?? this.name,
    intervalUnit: intervalUnit ?? this.intervalUnit,
    intervalCount: intervalCount ?? this.intervalCount,
    dayOfMonthSpec: dayOfMonthSpec.present
        ? dayOfMonthSpec.value
        : this.dayOfMonthSpec,
    active: active ?? this.active,
  );
  ScheduleCadenceRow copyWithCompanion(ScheduleCadencesCompanion data) {
    return ScheduleCadenceRow(
      uuid: data.uuid.present ? data.uuid.value : this.uuid,
      ownerId: data.ownerId.present ? data.ownerId.value : this.ownerId,
      syncSeq: data.syncSeq.present ? data.syncSeq.value : this.syncSeq,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      syncScope: data.syncScope.present ? data.syncScope.value : this.syncScope,
      name: data.name.present ? data.name.value : this.name,
      intervalUnit: data.intervalUnit.present
          ? data.intervalUnit.value
          : this.intervalUnit,
      intervalCount: data.intervalCount.present
          ? data.intervalCount.value
          : this.intervalCount,
      dayOfMonthSpec: data.dayOfMonthSpec.present
          ? data.dayOfMonthSpec.value
          : this.dayOfMonthSpec,
      active: data.active.present ? data.active.value : this.active,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ScheduleCadenceRow(')
          ..write('uuid: $uuid, ')
          ..write('ownerId: $ownerId, ')
          ..write('syncSeq: $syncSeq, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('syncScope: $syncScope, ')
          ..write('name: $name, ')
          ..write('intervalUnit: $intervalUnit, ')
          ..write('intervalCount: $intervalCount, ')
          ..write('dayOfMonthSpec: $dayOfMonthSpec, ')
          ..write('active: $active')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    uuid,
    ownerId,
    syncSeq,
    updatedAt,
    deletedAt,
    syncScope,
    name,
    intervalUnit,
    intervalCount,
    dayOfMonthSpec,
    active,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ScheduleCadenceRow &&
          other.uuid == this.uuid &&
          other.ownerId == this.ownerId &&
          other.syncSeq == this.syncSeq &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.syncScope == this.syncScope &&
          other.name == this.name &&
          other.intervalUnit == this.intervalUnit &&
          other.intervalCount == this.intervalCount &&
          other.dayOfMonthSpec == this.dayOfMonthSpec &&
          other.active == this.active);
}

class ScheduleCadencesCompanion extends UpdateCompanion<ScheduleCadenceRow> {
  final Value<String> uuid;
  final Value<String> ownerId;
  final Value<int> syncSeq;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<String> syncScope;
  final Value<String> name;
  final Value<String> intervalUnit;
  final Value<int> intervalCount;
  final Value<String?> dayOfMonthSpec;
  final Value<bool> active;
  final Value<int> rowid;
  const ScheduleCadencesCompanion({
    this.uuid = const Value.absent(),
    this.ownerId = const Value.absent(),
    this.syncSeq = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.syncScope = const Value.absent(),
    this.name = const Value.absent(),
    this.intervalUnit = const Value.absent(),
    this.intervalCount = const Value.absent(),
    this.dayOfMonthSpec = const Value.absent(),
    this.active = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ScheduleCadencesCompanion.insert({
    required String uuid,
    this.ownerId = const Value.absent(),
    this.syncSeq = const Value.absent(),
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    this.syncScope = const Value.absent(),
    required String name,
    required String intervalUnit,
    this.intervalCount = const Value.absent(),
    this.dayOfMonthSpec = const Value.absent(),
    this.active = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : uuid = Value(uuid),
       updatedAt = Value(updatedAt),
       name = Value(name),
       intervalUnit = Value(intervalUnit);
  static Insertable<ScheduleCadenceRow> custom({
    Expression<String>? uuid,
    Expression<String>? ownerId,
    Expression<int>? syncSeq,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<String>? syncScope,
    Expression<String>? name,
    Expression<String>? intervalUnit,
    Expression<int>? intervalCount,
    Expression<String>? dayOfMonthSpec,
    Expression<bool>? active,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uuid != null) 'uuid': uuid,
      if (ownerId != null) 'owner_id': ownerId,
      if (syncSeq != null) 'sync_seq': syncSeq,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (syncScope != null) 'sync_scope': syncScope,
      if (name != null) 'name': name,
      if (intervalUnit != null) 'interval_unit': intervalUnit,
      if (intervalCount != null) 'interval_count': intervalCount,
      if (dayOfMonthSpec != null) 'day_of_month_spec': dayOfMonthSpec,
      if (active != null) 'active': active,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ScheduleCadencesCompanion copyWith({
    Value<String>? uuid,
    Value<String>? ownerId,
    Value<int>? syncSeq,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<String>? syncScope,
    Value<String>? name,
    Value<String>? intervalUnit,
    Value<int>? intervalCount,
    Value<String?>? dayOfMonthSpec,
    Value<bool>? active,
    Value<int>? rowid,
  }) {
    return ScheduleCadencesCompanion(
      uuid: uuid ?? this.uuid,
      ownerId: ownerId ?? this.ownerId,
      syncSeq: syncSeq ?? this.syncSeq,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      syncScope: syncScope ?? this.syncScope,
      name: name ?? this.name,
      intervalUnit: intervalUnit ?? this.intervalUnit,
      intervalCount: intervalCount ?? this.intervalCount,
      dayOfMonthSpec: dayOfMonthSpec ?? this.dayOfMonthSpec,
      active: active ?? this.active,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uuid.present) {
      map['uuid'] = Variable<String>(uuid.value);
    }
    if (ownerId.present) {
      map['owner_id'] = Variable<String>(ownerId.value);
    }
    if (syncSeq.present) {
      map['sync_seq'] = Variable<int>(syncSeq.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (syncScope.present) {
      map['sync_scope'] = Variable<String>(syncScope.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (intervalUnit.present) {
      map['interval_unit'] = Variable<String>(intervalUnit.value);
    }
    if (intervalCount.present) {
      map['interval_count'] = Variable<int>(intervalCount.value);
    }
    if (dayOfMonthSpec.present) {
      map['day_of_month_spec'] = Variable<String>(dayOfMonthSpec.value);
    }
    if (active.present) {
      map['active'] = Variable<bool>(active.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ScheduleCadencesCompanion(')
          ..write('uuid: $uuid, ')
          ..write('ownerId: $ownerId, ')
          ..write('syncSeq: $syncSeq, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('syncScope: $syncScope, ')
          ..write('name: $name, ')
          ..write('intervalUnit: $intervalUnit, ')
          ..write('intervalCount: $intervalCount, ')
          ..write('dayOfMonthSpec: $dayOfMonthSpec, ')
          ..write('active: $active, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PersonContactsTable extends PersonContacts
    with TableInfo<$PersonContactsTable, PersonContactRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PersonContactsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uuidMeta = const VerificationMeta('uuid');
  @override
  late final GeneratedColumn<String> uuid = GeneratedColumn<String>(
    'uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ownerIdMeta = const VerificationMeta(
    'ownerId',
  );
  @override
  late final GeneratedColumn<String> ownerId = GeneratedColumn<String>(
    'owner_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('local'),
  );
  static const VerificationMeta _syncSeqMeta = const VerificationMeta(
    'syncSeq',
  );
  @override
  late final GeneratedColumn<int> syncSeq = GeneratedColumn<int>(
    'sync_seq',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _syncScopeMeta = const VerificationMeta(
    'syncScope',
  );
  @override
  late final GeneratedColumn<String> syncScope = GeneratedColumn<String>(
    'sync_scope',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('cloud_private'),
  );
  static const VerificationMeta _personUuidMeta = const VerificationMeta(
    'personUuid',
  );
  @override
  late final GeneratedColumn<String> personUuid = GeneratedColumn<String>(
    'person_uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES people (uuid) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _labelMeta = const VerificationMeta('label');
  @override
  late final GeneratedColumn<String> label = GeneratedColumn<String>(
    'label',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _phoneMeta = const VerificationMeta('phone');
  @override
  late final GeneratedColumn<String> phone = GeneratedColumn<String>(
    'phone',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _emailMeta = const VerificationMeta('email');
  @override
  late final GeneratedColumn<String> email = GeneratedColumn<String>(
    'email',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _isPrimaryMeta = const VerificationMeta(
    'isPrimary',
  );
  @override
  late final GeneratedColumn<bool> isPrimary = GeneratedColumn<bool>(
    'is_primary',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_primary" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    uuid,
    ownerId,
    syncSeq,
    updatedAt,
    deletedAt,
    syncScope,
    personUuid,
    label,
    phone,
    email,
    isPrimary,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'person_contacts';
  @override
  VerificationContext validateIntegrity(
    Insertable<PersonContactRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uuid')) {
      context.handle(
        _uuidMeta,
        uuid.isAcceptableOrUnknown(data['uuid']!, _uuidMeta),
      );
    } else if (isInserting) {
      context.missing(_uuidMeta);
    }
    if (data.containsKey('owner_id')) {
      context.handle(
        _ownerIdMeta,
        ownerId.isAcceptableOrUnknown(data['owner_id']!, _ownerIdMeta),
      );
    }
    if (data.containsKey('sync_seq')) {
      context.handle(
        _syncSeqMeta,
        syncSeq.isAcceptableOrUnknown(data['sync_seq']!, _syncSeqMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('sync_scope')) {
      context.handle(
        _syncScopeMeta,
        syncScope.isAcceptableOrUnknown(data['sync_scope']!, _syncScopeMeta),
      );
    }
    if (data.containsKey('person_uuid')) {
      context.handle(
        _personUuidMeta,
        personUuid.isAcceptableOrUnknown(data['person_uuid']!, _personUuidMeta),
      );
    } else if (isInserting) {
      context.missing(_personUuidMeta);
    }
    if (data.containsKey('label')) {
      context.handle(
        _labelMeta,
        label.isAcceptableOrUnknown(data['label']!, _labelMeta),
      );
    } else if (isInserting) {
      context.missing(_labelMeta);
    }
    if (data.containsKey('phone')) {
      context.handle(
        _phoneMeta,
        phone.isAcceptableOrUnknown(data['phone']!, _phoneMeta),
      );
    }
    if (data.containsKey('email')) {
      context.handle(
        _emailMeta,
        email.isAcceptableOrUnknown(data['email']!, _emailMeta),
      );
    }
    if (data.containsKey('is_primary')) {
      context.handle(
        _isPrimaryMeta,
        isPrimary.isAcceptableOrUnknown(data['is_primary']!, _isPrimaryMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uuid};
  @override
  PersonContactRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PersonContactRow(
      uuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uuid'],
      )!,
      ownerId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}owner_id'],
      )!,
      syncSeq: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sync_seq'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      syncScope: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sync_scope'],
      )!,
      personUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}person_uuid'],
      )!,
      label: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}label'],
      )!,
      phone: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}phone'],
      ),
      email: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}email'],
      ),
      isPrimary: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_primary'],
      )!,
    );
  }

  @override
  $PersonContactsTable createAlias(String alias) {
    return $PersonContactsTable(attachedDatabase, alias);
  }
}

class PersonContactRow extends DataClass
    implements Insertable<PersonContactRow> {
  /// Client-generated UUIDv7 primary key (never AUTOINCREMENT).
  final String uuid;

  /// Single-user placeholder; re-keyed on future cloud sign-in.
  final String ownerId;

  /// Monotonic server cursor watermark.
  final int syncSeq;

  /// Last modification timestamp in epoch milliseconds.
  final int updatedAt;

  /// Soft-delete tombstone in epoch milliseconds (`null` = live row).
  final int? deletedAt;

  /// `'local_only'` | `'cloud_private'`.
  final String syncScope;
  final String personUuid;
  final String label;
  final String? phone;
  final String? email;
  final bool isPrimary;
  const PersonContactRow({
    required this.uuid,
    required this.ownerId,
    required this.syncSeq,
    required this.updatedAt,
    this.deletedAt,
    required this.syncScope,
    required this.personUuid,
    required this.label,
    this.phone,
    this.email,
    required this.isPrimary,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uuid'] = Variable<String>(uuid);
    map['owner_id'] = Variable<String>(ownerId);
    map['sync_seq'] = Variable<int>(syncSeq);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['sync_scope'] = Variable<String>(syncScope);
    map['person_uuid'] = Variable<String>(personUuid);
    map['label'] = Variable<String>(label);
    if (!nullToAbsent || phone != null) {
      map['phone'] = Variable<String>(phone);
    }
    if (!nullToAbsent || email != null) {
      map['email'] = Variable<String>(email);
    }
    map['is_primary'] = Variable<bool>(isPrimary);
    return map;
  }

  PersonContactsCompanion toCompanion(bool nullToAbsent) {
    return PersonContactsCompanion(
      uuid: Value(uuid),
      ownerId: Value(ownerId),
      syncSeq: Value(syncSeq),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      syncScope: Value(syncScope),
      personUuid: Value(personUuid),
      label: Value(label),
      phone: phone == null && nullToAbsent
          ? const Value.absent()
          : Value(phone),
      email: email == null && nullToAbsent
          ? const Value.absent()
          : Value(email),
      isPrimary: Value(isPrimary),
    );
  }

  factory PersonContactRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PersonContactRow(
      uuid: serializer.fromJson<String>(json['uuid']),
      ownerId: serializer.fromJson<String>(json['ownerId']),
      syncSeq: serializer.fromJson<int>(json['syncSeq']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      deletedAt: serializer.fromJson<int?>(json['deletedAt']),
      syncScope: serializer.fromJson<String>(json['syncScope']),
      personUuid: serializer.fromJson<String>(json['personUuid']),
      label: serializer.fromJson<String>(json['label']),
      phone: serializer.fromJson<String?>(json['phone']),
      email: serializer.fromJson<String?>(json['email']),
      isPrimary: serializer.fromJson<bool>(json['isPrimary']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uuid': serializer.toJson<String>(uuid),
      'ownerId': serializer.toJson<String>(ownerId),
      'syncSeq': serializer.toJson<int>(syncSeq),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'deletedAt': serializer.toJson<int?>(deletedAt),
      'syncScope': serializer.toJson<String>(syncScope),
      'personUuid': serializer.toJson<String>(personUuid),
      'label': serializer.toJson<String>(label),
      'phone': serializer.toJson<String?>(phone),
      'email': serializer.toJson<String?>(email),
      'isPrimary': serializer.toJson<bool>(isPrimary),
    };
  }

  PersonContactRow copyWith({
    String? uuid,
    String? ownerId,
    int? syncSeq,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    String? syncScope,
    String? personUuid,
    String? label,
    Value<String?> phone = const Value.absent(),
    Value<String?> email = const Value.absent(),
    bool? isPrimary,
  }) => PersonContactRow(
    uuid: uuid ?? this.uuid,
    ownerId: ownerId ?? this.ownerId,
    syncSeq: syncSeq ?? this.syncSeq,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    syncScope: syncScope ?? this.syncScope,
    personUuid: personUuid ?? this.personUuid,
    label: label ?? this.label,
    phone: phone.present ? phone.value : this.phone,
    email: email.present ? email.value : this.email,
    isPrimary: isPrimary ?? this.isPrimary,
  );
  PersonContactRow copyWithCompanion(PersonContactsCompanion data) {
    return PersonContactRow(
      uuid: data.uuid.present ? data.uuid.value : this.uuid,
      ownerId: data.ownerId.present ? data.ownerId.value : this.ownerId,
      syncSeq: data.syncSeq.present ? data.syncSeq.value : this.syncSeq,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      syncScope: data.syncScope.present ? data.syncScope.value : this.syncScope,
      personUuid: data.personUuid.present
          ? data.personUuid.value
          : this.personUuid,
      label: data.label.present ? data.label.value : this.label,
      phone: data.phone.present ? data.phone.value : this.phone,
      email: data.email.present ? data.email.value : this.email,
      isPrimary: data.isPrimary.present ? data.isPrimary.value : this.isPrimary,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PersonContactRow(')
          ..write('uuid: $uuid, ')
          ..write('ownerId: $ownerId, ')
          ..write('syncSeq: $syncSeq, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('syncScope: $syncScope, ')
          ..write('personUuid: $personUuid, ')
          ..write('label: $label, ')
          ..write('phone: $phone, ')
          ..write('email: $email, ')
          ..write('isPrimary: $isPrimary')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    uuid,
    ownerId,
    syncSeq,
    updatedAt,
    deletedAt,
    syncScope,
    personUuid,
    label,
    phone,
    email,
    isPrimary,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PersonContactRow &&
          other.uuid == this.uuid &&
          other.ownerId == this.ownerId &&
          other.syncSeq == this.syncSeq &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.syncScope == this.syncScope &&
          other.personUuid == this.personUuid &&
          other.label == this.label &&
          other.phone == this.phone &&
          other.email == this.email &&
          other.isPrimary == this.isPrimary);
}

class PersonContactsCompanion extends UpdateCompanion<PersonContactRow> {
  final Value<String> uuid;
  final Value<String> ownerId;
  final Value<int> syncSeq;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<String> syncScope;
  final Value<String> personUuid;
  final Value<String> label;
  final Value<String?> phone;
  final Value<String?> email;
  final Value<bool> isPrimary;
  final Value<int> rowid;
  const PersonContactsCompanion({
    this.uuid = const Value.absent(),
    this.ownerId = const Value.absent(),
    this.syncSeq = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.syncScope = const Value.absent(),
    this.personUuid = const Value.absent(),
    this.label = const Value.absent(),
    this.phone = const Value.absent(),
    this.email = const Value.absent(),
    this.isPrimary = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PersonContactsCompanion.insert({
    required String uuid,
    this.ownerId = const Value.absent(),
    this.syncSeq = const Value.absent(),
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    this.syncScope = const Value.absent(),
    required String personUuid,
    required String label,
    this.phone = const Value.absent(),
    this.email = const Value.absent(),
    this.isPrimary = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : uuid = Value(uuid),
       updatedAt = Value(updatedAt),
       personUuid = Value(personUuid),
       label = Value(label);
  static Insertable<PersonContactRow> custom({
    Expression<String>? uuid,
    Expression<String>? ownerId,
    Expression<int>? syncSeq,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<String>? syncScope,
    Expression<String>? personUuid,
    Expression<String>? label,
    Expression<String>? phone,
    Expression<String>? email,
    Expression<bool>? isPrimary,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uuid != null) 'uuid': uuid,
      if (ownerId != null) 'owner_id': ownerId,
      if (syncSeq != null) 'sync_seq': syncSeq,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (syncScope != null) 'sync_scope': syncScope,
      if (personUuid != null) 'person_uuid': personUuid,
      if (label != null) 'label': label,
      if (phone != null) 'phone': phone,
      if (email != null) 'email': email,
      if (isPrimary != null) 'is_primary': isPrimary,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PersonContactsCompanion copyWith({
    Value<String>? uuid,
    Value<String>? ownerId,
    Value<int>? syncSeq,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<String>? syncScope,
    Value<String>? personUuid,
    Value<String>? label,
    Value<String?>? phone,
    Value<String?>? email,
    Value<bool>? isPrimary,
    Value<int>? rowid,
  }) {
    return PersonContactsCompanion(
      uuid: uuid ?? this.uuid,
      ownerId: ownerId ?? this.ownerId,
      syncSeq: syncSeq ?? this.syncSeq,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      syncScope: syncScope ?? this.syncScope,
      personUuid: personUuid ?? this.personUuid,
      label: label ?? this.label,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      isPrimary: isPrimary ?? this.isPrimary,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uuid.present) {
      map['uuid'] = Variable<String>(uuid.value);
    }
    if (ownerId.present) {
      map['owner_id'] = Variable<String>(ownerId.value);
    }
    if (syncSeq.present) {
      map['sync_seq'] = Variable<int>(syncSeq.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (syncScope.present) {
      map['sync_scope'] = Variable<String>(syncScope.value);
    }
    if (personUuid.present) {
      map['person_uuid'] = Variable<String>(personUuid.value);
    }
    if (label.present) {
      map['label'] = Variable<String>(label.value);
    }
    if (phone.present) {
      map['phone'] = Variable<String>(phone.value);
    }
    if (email.present) {
      map['email'] = Variable<String>(email.value);
    }
    if (isPrimary.present) {
      map['is_primary'] = Variable<bool>(isPrimary.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PersonContactsCompanion(')
          ..write('uuid: $uuid, ')
          ..write('ownerId: $ownerId, ')
          ..write('syncSeq: $syncSeq, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('syncScope: $syncScope, ')
          ..write('personUuid: $personUuid, ')
          ..write('label: $label, ')
          ..write('phone: $phone, ')
          ..write('email: $email, ')
          ..write('isPrimary: $isPrimary, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PersonChannelsTable extends PersonChannels
    with TableInfo<$PersonChannelsTable, PersonChannelRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PersonChannelsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uuidMeta = const VerificationMeta('uuid');
  @override
  late final GeneratedColumn<String> uuid = GeneratedColumn<String>(
    'uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ownerIdMeta = const VerificationMeta(
    'ownerId',
  );
  @override
  late final GeneratedColumn<String> ownerId = GeneratedColumn<String>(
    'owner_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('local'),
  );
  static const VerificationMeta _syncSeqMeta = const VerificationMeta(
    'syncSeq',
  );
  @override
  late final GeneratedColumn<int> syncSeq = GeneratedColumn<int>(
    'sync_seq',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _syncScopeMeta = const VerificationMeta(
    'syncScope',
  );
  @override
  late final GeneratedColumn<String> syncScope = GeneratedColumn<String>(
    'sync_scope',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('cloud_private'),
  );
  static const VerificationMeta _personUuidMeta = const VerificationMeta(
    'personUuid',
  );
  @override
  late final GeneratedColumn<String> personUuid = GeneratedColumn<String>(
    'person_uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES people (uuid) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _providerUuidMeta = const VerificationMeta(
    'providerUuid',
  );
  @override
  late final GeneratedColumn<String> providerUuid = GeneratedColumn<String>(
    'provider_uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES providers (uuid) ON DELETE RESTRICT',
    ),
  );
  static const VerificationMeta _accountNumberMeta = const VerificationMeta(
    'accountNumber',
  );
  @override
  late final GeneratedColumn<String> accountNumber = GeneratedColumn<String>(
    'account_number',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _accountNameMeta = const VerificationMeta(
    'accountName',
  );
  @override
  late final GeneratedColumn<String> accountName = GeneratedColumn<String>(
    'account_name',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _senderAliasMeta = const VerificationMeta(
    'senderAlias',
  );
  @override
  late final GeneratedColumn<String> senderAlias = GeneratedColumn<String>(
    'sender_alias',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    uuid,
    ownerId,
    syncSeq,
    updatedAt,
    deletedAt,
    syncScope,
    personUuid,
    providerUuid,
    accountNumber,
    accountName,
    senderAlias,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'person_channels';
  @override
  VerificationContext validateIntegrity(
    Insertable<PersonChannelRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uuid')) {
      context.handle(
        _uuidMeta,
        uuid.isAcceptableOrUnknown(data['uuid']!, _uuidMeta),
      );
    } else if (isInserting) {
      context.missing(_uuidMeta);
    }
    if (data.containsKey('owner_id')) {
      context.handle(
        _ownerIdMeta,
        ownerId.isAcceptableOrUnknown(data['owner_id']!, _ownerIdMeta),
      );
    }
    if (data.containsKey('sync_seq')) {
      context.handle(
        _syncSeqMeta,
        syncSeq.isAcceptableOrUnknown(data['sync_seq']!, _syncSeqMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('sync_scope')) {
      context.handle(
        _syncScopeMeta,
        syncScope.isAcceptableOrUnknown(data['sync_scope']!, _syncScopeMeta),
      );
    }
    if (data.containsKey('person_uuid')) {
      context.handle(
        _personUuidMeta,
        personUuid.isAcceptableOrUnknown(data['person_uuid']!, _personUuidMeta),
      );
    } else if (isInserting) {
      context.missing(_personUuidMeta);
    }
    if (data.containsKey('provider_uuid')) {
      context.handle(
        _providerUuidMeta,
        providerUuid.isAcceptableOrUnknown(
          data['provider_uuid']!,
          _providerUuidMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_providerUuidMeta);
    }
    if (data.containsKey('account_number')) {
      context.handle(
        _accountNumberMeta,
        accountNumber.isAcceptableOrUnknown(
          data['account_number']!,
          _accountNumberMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_accountNumberMeta);
    }
    if (data.containsKey('account_name')) {
      context.handle(
        _accountNameMeta,
        accountName.isAcceptableOrUnknown(
          data['account_name']!,
          _accountNameMeta,
        ),
      );
    }
    if (data.containsKey('sender_alias')) {
      context.handle(
        _senderAliasMeta,
        senderAlias.isAcceptableOrUnknown(
          data['sender_alias']!,
          _senderAliasMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uuid};
  @override
  PersonChannelRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PersonChannelRow(
      uuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uuid'],
      )!,
      ownerId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}owner_id'],
      )!,
      syncSeq: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sync_seq'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      syncScope: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sync_scope'],
      )!,
      personUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}person_uuid'],
      )!,
      providerUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}provider_uuid'],
      )!,
      accountNumber: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}account_number'],
      )!,
      accountName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}account_name'],
      ),
      senderAlias: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sender_alias'],
      ),
    );
  }

  @override
  $PersonChannelsTable createAlias(String alias) {
    return $PersonChannelsTable(attachedDatabase, alias);
  }
}

class PersonChannelRow extends DataClass
    implements Insertable<PersonChannelRow> {
  /// Client-generated UUIDv7 primary key (never AUTOINCREMENT).
  final String uuid;

  /// Single-user placeholder; re-keyed on future cloud sign-in.
  final String ownerId;

  /// Monotonic server cursor watermark.
  final int syncSeq;

  /// Last modification timestamp in epoch milliseconds.
  final int updatedAt;

  /// Soft-delete tombstone in epoch milliseconds (`null` = live row).
  final int? deletedAt;

  /// `'local_only'` | `'cloud_private'`.
  final String syncScope;
  final String personUuid;
  final String providerUuid;
  final String accountNumber;
  final String? accountName;
  final String? senderAlias;
  const PersonChannelRow({
    required this.uuid,
    required this.ownerId,
    required this.syncSeq,
    required this.updatedAt,
    this.deletedAt,
    required this.syncScope,
    required this.personUuid,
    required this.providerUuid,
    required this.accountNumber,
    this.accountName,
    this.senderAlias,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uuid'] = Variable<String>(uuid);
    map['owner_id'] = Variable<String>(ownerId);
    map['sync_seq'] = Variable<int>(syncSeq);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['sync_scope'] = Variable<String>(syncScope);
    map['person_uuid'] = Variable<String>(personUuid);
    map['provider_uuid'] = Variable<String>(providerUuid);
    map['account_number'] = Variable<String>(accountNumber);
    if (!nullToAbsent || accountName != null) {
      map['account_name'] = Variable<String>(accountName);
    }
    if (!nullToAbsent || senderAlias != null) {
      map['sender_alias'] = Variable<String>(senderAlias);
    }
    return map;
  }

  PersonChannelsCompanion toCompanion(bool nullToAbsent) {
    return PersonChannelsCompanion(
      uuid: Value(uuid),
      ownerId: Value(ownerId),
      syncSeq: Value(syncSeq),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      syncScope: Value(syncScope),
      personUuid: Value(personUuid),
      providerUuid: Value(providerUuid),
      accountNumber: Value(accountNumber),
      accountName: accountName == null && nullToAbsent
          ? const Value.absent()
          : Value(accountName),
      senderAlias: senderAlias == null && nullToAbsent
          ? const Value.absent()
          : Value(senderAlias),
    );
  }

  factory PersonChannelRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PersonChannelRow(
      uuid: serializer.fromJson<String>(json['uuid']),
      ownerId: serializer.fromJson<String>(json['ownerId']),
      syncSeq: serializer.fromJson<int>(json['syncSeq']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      deletedAt: serializer.fromJson<int?>(json['deletedAt']),
      syncScope: serializer.fromJson<String>(json['syncScope']),
      personUuid: serializer.fromJson<String>(json['personUuid']),
      providerUuid: serializer.fromJson<String>(json['providerUuid']),
      accountNumber: serializer.fromJson<String>(json['accountNumber']),
      accountName: serializer.fromJson<String?>(json['accountName']),
      senderAlias: serializer.fromJson<String?>(json['senderAlias']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uuid': serializer.toJson<String>(uuid),
      'ownerId': serializer.toJson<String>(ownerId),
      'syncSeq': serializer.toJson<int>(syncSeq),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'deletedAt': serializer.toJson<int?>(deletedAt),
      'syncScope': serializer.toJson<String>(syncScope),
      'personUuid': serializer.toJson<String>(personUuid),
      'providerUuid': serializer.toJson<String>(providerUuid),
      'accountNumber': serializer.toJson<String>(accountNumber),
      'accountName': serializer.toJson<String?>(accountName),
      'senderAlias': serializer.toJson<String?>(senderAlias),
    };
  }

  PersonChannelRow copyWith({
    String? uuid,
    String? ownerId,
    int? syncSeq,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    String? syncScope,
    String? personUuid,
    String? providerUuid,
    String? accountNumber,
    Value<String?> accountName = const Value.absent(),
    Value<String?> senderAlias = const Value.absent(),
  }) => PersonChannelRow(
    uuid: uuid ?? this.uuid,
    ownerId: ownerId ?? this.ownerId,
    syncSeq: syncSeq ?? this.syncSeq,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    syncScope: syncScope ?? this.syncScope,
    personUuid: personUuid ?? this.personUuid,
    providerUuid: providerUuid ?? this.providerUuid,
    accountNumber: accountNumber ?? this.accountNumber,
    accountName: accountName.present ? accountName.value : this.accountName,
    senderAlias: senderAlias.present ? senderAlias.value : this.senderAlias,
  );
  PersonChannelRow copyWithCompanion(PersonChannelsCompanion data) {
    return PersonChannelRow(
      uuid: data.uuid.present ? data.uuid.value : this.uuid,
      ownerId: data.ownerId.present ? data.ownerId.value : this.ownerId,
      syncSeq: data.syncSeq.present ? data.syncSeq.value : this.syncSeq,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      syncScope: data.syncScope.present ? data.syncScope.value : this.syncScope,
      personUuid: data.personUuid.present
          ? data.personUuid.value
          : this.personUuid,
      providerUuid: data.providerUuid.present
          ? data.providerUuid.value
          : this.providerUuid,
      accountNumber: data.accountNumber.present
          ? data.accountNumber.value
          : this.accountNumber,
      accountName: data.accountName.present
          ? data.accountName.value
          : this.accountName,
      senderAlias: data.senderAlias.present
          ? data.senderAlias.value
          : this.senderAlias,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PersonChannelRow(')
          ..write('uuid: $uuid, ')
          ..write('ownerId: $ownerId, ')
          ..write('syncSeq: $syncSeq, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('syncScope: $syncScope, ')
          ..write('personUuid: $personUuid, ')
          ..write('providerUuid: $providerUuid, ')
          ..write('accountNumber: $accountNumber, ')
          ..write('accountName: $accountName, ')
          ..write('senderAlias: $senderAlias')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    uuid,
    ownerId,
    syncSeq,
    updatedAt,
    deletedAt,
    syncScope,
    personUuid,
    providerUuid,
    accountNumber,
    accountName,
    senderAlias,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PersonChannelRow &&
          other.uuid == this.uuid &&
          other.ownerId == this.ownerId &&
          other.syncSeq == this.syncSeq &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.syncScope == this.syncScope &&
          other.personUuid == this.personUuid &&
          other.providerUuid == this.providerUuid &&
          other.accountNumber == this.accountNumber &&
          other.accountName == this.accountName &&
          other.senderAlias == this.senderAlias);
}

class PersonChannelsCompanion extends UpdateCompanion<PersonChannelRow> {
  final Value<String> uuid;
  final Value<String> ownerId;
  final Value<int> syncSeq;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<String> syncScope;
  final Value<String> personUuid;
  final Value<String> providerUuid;
  final Value<String> accountNumber;
  final Value<String?> accountName;
  final Value<String?> senderAlias;
  final Value<int> rowid;
  const PersonChannelsCompanion({
    this.uuid = const Value.absent(),
    this.ownerId = const Value.absent(),
    this.syncSeq = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.syncScope = const Value.absent(),
    this.personUuid = const Value.absent(),
    this.providerUuid = const Value.absent(),
    this.accountNumber = const Value.absent(),
    this.accountName = const Value.absent(),
    this.senderAlias = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PersonChannelsCompanion.insert({
    required String uuid,
    this.ownerId = const Value.absent(),
    this.syncSeq = const Value.absent(),
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    this.syncScope = const Value.absent(),
    required String personUuid,
    required String providerUuid,
    required String accountNumber,
    this.accountName = const Value.absent(),
    this.senderAlias = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : uuid = Value(uuid),
       updatedAt = Value(updatedAt),
       personUuid = Value(personUuid),
       providerUuid = Value(providerUuid),
       accountNumber = Value(accountNumber);
  static Insertable<PersonChannelRow> custom({
    Expression<String>? uuid,
    Expression<String>? ownerId,
    Expression<int>? syncSeq,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<String>? syncScope,
    Expression<String>? personUuid,
    Expression<String>? providerUuid,
    Expression<String>? accountNumber,
    Expression<String>? accountName,
    Expression<String>? senderAlias,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uuid != null) 'uuid': uuid,
      if (ownerId != null) 'owner_id': ownerId,
      if (syncSeq != null) 'sync_seq': syncSeq,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (syncScope != null) 'sync_scope': syncScope,
      if (personUuid != null) 'person_uuid': personUuid,
      if (providerUuid != null) 'provider_uuid': providerUuid,
      if (accountNumber != null) 'account_number': accountNumber,
      if (accountName != null) 'account_name': accountName,
      if (senderAlias != null) 'sender_alias': senderAlias,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PersonChannelsCompanion copyWith({
    Value<String>? uuid,
    Value<String>? ownerId,
    Value<int>? syncSeq,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<String>? syncScope,
    Value<String>? personUuid,
    Value<String>? providerUuid,
    Value<String>? accountNumber,
    Value<String?>? accountName,
    Value<String?>? senderAlias,
    Value<int>? rowid,
  }) {
    return PersonChannelsCompanion(
      uuid: uuid ?? this.uuid,
      ownerId: ownerId ?? this.ownerId,
      syncSeq: syncSeq ?? this.syncSeq,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      syncScope: syncScope ?? this.syncScope,
      personUuid: personUuid ?? this.personUuid,
      providerUuid: providerUuid ?? this.providerUuid,
      accountNumber: accountNumber ?? this.accountNumber,
      accountName: accountName ?? this.accountName,
      senderAlias: senderAlias ?? this.senderAlias,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uuid.present) {
      map['uuid'] = Variable<String>(uuid.value);
    }
    if (ownerId.present) {
      map['owner_id'] = Variable<String>(ownerId.value);
    }
    if (syncSeq.present) {
      map['sync_seq'] = Variable<int>(syncSeq.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (syncScope.present) {
      map['sync_scope'] = Variable<String>(syncScope.value);
    }
    if (personUuid.present) {
      map['person_uuid'] = Variable<String>(personUuid.value);
    }
    if (providerUuid.present) {
      map['provider_uuid'] = Variable<String>(providerUuid.value);
    }
    if (accountNumber.present) {
      map['account_number'] = Variable<String>(accountNumber.value);
    }
    if (accountName.present) {
      map['account_name'] = Variable<String>(accountName.value);
    }
    if (senderAlias.present) {
      map['sender_alias'] = Variable<String>(senderAlias.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PersonChannelsCompanion(')
          ..write('uuid: $uuid, ')
          ..write('ownerId: $ownerId, ')
          ..write('syncSeq: $syncSeq, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('syncScope: $syncScope, ')
          ..write('personUuid: $personUuid, ')
          ..write('providerUuid: $providerUuid, ')
          ..write('accountNumber: $accountNumber, ')
          ..write('accountName: $accountName, ')
          ..write('senderAlias: $senderAlias, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ProviderPackagesTable extends ProviderPackages
    with TableInfo<$ProviderPackagesTable, ProviderPackageRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ProviderPackagesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uuidMeta = const VerificationMeta('uuid');
  @override
  late final GeneratedColumn<String> uuid = GeneratedColumn<String>(
    'uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ownerIdMeta = const VerificationMeta(
    'ownerId',
  );
  @override
  late final GeneratedColumn<String> ownerId = GeneratedColumn<String>(
    'owner_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('local'),
  );
  static const VerificationMeta _syncSeqMeta = const VerificationMeta(
    'syncSeq',
  );
  @override
  late final GeneratedColumn<int> syncSeq = GeneratedColumn<int>(
    'sync_seq',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _syncScopeMeta = const VerificationMeta(
    'syncScope',
  );
  @override
  late final GeneratedColumn<String> syncScope = GeneratedColumn<String>(
    'sync_scope',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('cloud_private'),
  );
  static const VerificationMeta _providerUuidMeta = const VerificationMeta(
    'providerUuid',
  );
  @override
  late final GeneratedColumn<String> providerUuid = GeneratedColumn<String>(
    'provider_uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES providers (uuid) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _androidPackageMeta = const VerificationMeta(
    'androidPackage',
  );
  @override
  late final GeneratedColumn<String> androidPackage = GeneratedColumn<String>(
    'android_package',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways('UNIQUE'),
  );
  static const VerificationMeta _priorityMeta = const VerificationMeta(
    'priority',
  );
  @override
  late final GeneratedColumn<int> priority = GeneratedColumn<int>(
    'priority',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(10),
  );
  static const VerificationMeta _activeMeta = const VerificationMeta('active');
  @override
  late final GeneratedColumn<bool> active = GeneratedColumn<bool>(
    'active',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("active" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  @override
  List<GeneratedColumn> get $columns => [
    uuid,
    ownerId,
    syncSeq,
    updatedAt,
    deletedAt,
    syncScope,
    providerUuid,
    androidPackage,
    priority,
    active,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'provider_packages';
  @override
  VerificationContext validateIntegrity(
    Insertable<ProviderPackageRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uuid')) {
      context.handle(
        _uuidMeta,
        uuid.isAcceptableOrUnknown(data['uuid']!, _uuidMeta),
      );
    } else if (isInserting) {
      context.missing(_uuidMeta);
    }
    if (data.containsKey('owner_id')) {
      context.handle(
        _ownerIdMeta,
        ownerId.isAcceptableOrUnknown(data['owner_id']!, _ownerIdMeta),
      );
    }
    if (data.containsKey('sync_seq')) {
      context.handle(
        _syncSeqMeta,
        syncSeq.isAcceptableOrUnknown(data['sync_seq']!, _syncSeqMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('sync_scope')) {
      context.handle(
        _syncScopeMeta,
        syncScope.isAcceptableOrUnknown(data['sync_scope']!, _syncScopeMeta),
      );
    }
    if (data.containsKey('provider_uuid')) {
      context.handle(
        _providerUuidMeta,
        providerUuid.isAcceptableOrUnknown(
          data['provider_uuid']!,
          _providerUuidMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_providerUuidMeta);
    }
    if (data.containsKey('android_package')) {
      context.handle(
        _androidPackageMeta,
        androidPackage.isAcceptableOrUnknown(
          data['android_package']!,
          _androidPackageMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_androidPackageMeta);
    }
    if (data.containsKey('priority')) {
      context.handle(
        _priorityMeta,
        priority.isAcceptableOrUnknown(data['priority']!, _priorityMeta),
      );
    }
    if (data.containsKey('active')) {
      context.handle(
        _activeMeta,
        active.isAcceptableOrUnknown(data['active']!, _activeMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uuid};
  @override
  ProviderPackageRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ProviderPackageRow(
      uuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uuid'],
      )!,
      ownerId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}owner_id'],
      )!,
      syncSeq: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sync_seq'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      syncScope: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sync_scope'],
      )!,
      providerUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}provider_uuid'],
      )!,
      androidPackage: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}android_package'],
      )!,
      priority: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}priority'],
      )!,
      active: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}active'],
      )!,
    );
  }

  @override
  $ProviderPackagesTable createAlias(String alias) {
    return $ProviderPackagesTable(attachedDatabase, alias);
  }
}

class ProviderPackageRow extends DataClass
    implements Insertable<ProviderPackageRow> {
  /// Client-generated UUIDv7 primary key (never AUTOINCREMENT).
  final String uuid;

  /// Single-user placeholder; re-keyed on future cloud sign-in.
  final String ownerId;

  /// Monotonic server cursor watermark.
  final int syncSeq;

  /// Last modification timestamp in epoch milliseconds.
  final int updatedAt;

  /// Soft-delete tombstone in epoch milliseconds (`null` = live row).
  final int? deletedAt;

  /// `'local_only'` | `'cloud_private'`.
  final String syncScope;
  final String providerUuid;
  final String androidPackage;
  final int priority;
  final bool active;
  const ProviderPackageRow({
    required this.uuid,
    required this.ownerId,
    required this.syncSeq,
    required this.updatedAt,
    this.deletedAt,
    required this.syncScope,
    required this.providerUuid,
    required this.androidPackage,
    required this.priority,
    required this.active,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uuid'] = Variable<String>(uuid);
    map['owner_id'] = Variable<String>(ownerId);
    map['sync_seq'] = Variable<int>(syncSeq);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['sync_scope'] = Variable<String>(syncScope);
    map['provider_uuid'] = Variable<String>(providerUuid);
    map['android_package'] = Variable<String>(androidPackage);
    map['priority'] = Variable<int>(priority);
    map['active'] = Variable<bool>(active);
    return map;
  }

  ProviderPackagesCompanion toCompanion(bool nullToAbsent) {
    return ProviderPackagesCompanion(
      uuid: Value(uuid),
      ownerId: Value(ownerId),
      syncSeq: Value(syncSeq),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      syncScope: Value(syncScope),
      providerUuid: Value(providerUuid),
      androidPackage: Value(androidPackage),
      priority: Value(priority),
      active: Value(active),
    );
  }

  factory ProviderPackageRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ProviderPackageRow(
      uuid: serializer.fromJson<String>(json['uuid']),
      ownerId: serializer.fromJson<String>(json['ownerId']),
      syncSeq: serializer.fromJson<int>(json['syncSeq']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      deletedAt: serializer.fromJson<int?>(json['deletedAt']),
      syncScope: serializer.fromJson<String>(json['syncScope']),
      providerUuid: serializer.fromJson<String>(json['providerUuid']),
      androidPackage: serializer.fromJson<String>(json['androidPackage']),
      priority: serializer.fromJson<int>(json['priority']),
      active: serializer.fromJson<bool>(json['active']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uuid': serializer.toJson<String>(uuid),
      'ownerId': serializer.toJson<String>(ownerId),
      'syncSeq': serializer.toJson<int>(syncSeq),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'deletedAt': serializer.toJson<int?>(deletedAt),
      'syncScope': serializer.toJson<String>(syncScope),
      'providerUuid': serializer.toJson<String>(providerUuid),
      'androidPackage': serializer.toJson<String>(androidPackage),
      'priority': serializer.toJson<int>(priority),
      'active': serializer.toJson<bool>(active),
    };
  }

  ProviderPackageRow copyWith({
    String? uuid,
    String? ownerId,
    int? syncSeq,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    String? syncScope,
    String? providerUuid,
    String? androidPackage,
    int? priority,
    bool? active,
  }) => ProviderPackageRow(
    uuid: uuid ?? this.uuid,
    ownerId: ownerId ?? this.ownerId,
    syncSeq: syncSeq ?? this.syncSeq,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    syncScope: syncScope ?? this.syncScope,
    providerUuid: providerUuid ?? this.providerUuid,
    androidPackage: androidPackage ?? this.androidPackage,
    priority: priority ?? this.priority,
    active: active ?? this.active,
  );
  ProviderPackageRow copyWithCompanion(ProviderPackagesCompanion data) {
    return ProviderPackageRow(
      uuid: data.uuid.present ? data.uuid.value : this.uuid,
      ownerId: data.ownerId.present ? data.ownerId.value : this.ownerId,
      syncSeq: data.syncSeq.present ? data.syncSeq.value : this.syncSeq,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      syncScope: data.syncScope.present ? data.syncScope.value : this.syncScope,
      providerUuid: data.providerUuid.present
          ? data.providerUuid.value
          : this.providerUuid,
      androidPackage: data.androidPackage.present
          ? data.androidPackage.value
          : this.androidPackage,
      priority: data.priority.present ? data.priority.value : this.priority,
      active: data.active.present ? data.active.value : this.active,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ProviderPackageRow(')
          ..write('uuid: $uuid, ')
          ..write('ownerId: $ownerId, ')
          ..write('syncSeq: $syncSeq, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('syncScope: $syncScope, ')
          ..write('providerUuid: $providerUuid, ')
          ..write('androidPackage: $androidPackage, ')
          ..write('priority: $priority, ')
          ..write('active: $active')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    uuid,
    ownerId,
    syncSeq,
    updatedAt,
    deletedAt,
    syncScope,
    providerUuid,
    androidPackage,
    priority,
    active,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ProviderPackageRow &&
          other.uuid == this.uuid &&
          other.ownerId == this.ownerId &&
          other.syncSeq == this.syncSeq &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.syncScope == this.syncScope &&
          other.providerUuid == this.providerUuid &&
          other.androidPackage == this.androidPackage &&
          other.priority == this.priority &&
          other.active == this.active);
}

class ProviderPackagesCompanion extends UpdateCompanion<ProviderPackageRow> {
  final Value<String> uuid;
  final Value<String> ownerId;
  final Value<int> syncSeq;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<String> syncScope;
  final Value<String> providerUuid;
  final Value<String> androidPackage;
  final Value<int> priority;
  final Value<bool> active;
  final Value<int> rowid;
  const ProviderPackagesCompanion({
    this.uuid = const Value.absent(),
    this.ownerId = const Value.absent(),
    this.syncSeq = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.syncScope = const Value.absent(),
    this.providerUuid = const Value.absent(),
    this.androidPackage = const Value.absent(),
    this.priority = const Value.absent(),
    this.active = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ProviderPackagesCompanion.insert({
    required String uuid,
    this.ownerId = const Value.absent(),
    this.syncSeq = const Value.absent(),
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    this.syncScope = const Value.absent(),
    required String providerUuid,
    required String androidPackage,
    this.priority = const Value.absent(),
    this.active = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : uuid = Value(uuid),
       updatedAt = Value(updatedAt),
       providerUuid = Value(providerUuid),
       androidPackage = Value(androidPackage);
  static Insertable<ProviderPackageRow> custom({
    Expression<String>? uuid,
    Expression<String>? ownerId,
    Expression<int>? syncSeq,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<String>? syncScope,
    Expression<String>? providerUuid,
    Expression<String>? androidPackage,
    Expression<int>? priority,
    Expression<bool>? active,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uuid != null) 'uuid': uuid,
      if (ownerId != null) 'owner_id': ownerId,
      if (syncSeq != null) 'sync_seq': syncSeq,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (syncScope != null) 'sync_scope': syncScope,
      if (providerUuid != null) 'provider_uuid': providerUuid,
      if (androidPackage != null) 'android_package': androidPackage,
      if (priority != null) 'priority': priority,
      if (active != null) 'active': active,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ProviderPackagesCompanion copyWith({
    Value<String>? uuid,
    Value<String>? ownerId,
    Value<int>? syncSeq,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<String>? syncScope,
    Value<String>? providerUuid,
    Value<String>? androidPackage,
    Value<int>? priority,
    Value<bool>? active,
    Value<int>? rowid,
  }) {
    return ProviderPackagesCompanion(
      uuid: uuid ?? this.uuid,
      ownerId: ownerId ?? this.ownerId,
      syncSeq: syncSeq ?? this.syncSeq,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      syncScope: syncScope ?? this.syncScope,
      providerUuid: providerUuid ?? this.providerUuid,
      androidPackage: androidPackage ?? this.androidPackage,
      priority: priority ?? this.priority,
      active: active ?? this.active,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uuid.present) {
      map['uuid'] = Variable<String>(uuid.value);
    }
    if (ownerId.present) {
      map['owner_id'] = Variable<String>(ownerId.value);
    }
    if (syncSeq.present) {
      map['sync_seq'] = Variable<int>(syncSeq.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (syncScope.present) {
      map['sync_scope'] = Variable<String>(syncScope.value);
    }
    if (providerUuid.present) {
      map['provider_uuid'] = Variable<String>(providerUuid.value);
    }
    if (androidPackage.present) {
      map['android_package'] = Variable<String>(androidPackage.value);
    }
    if (priority.present) {
      map['priority'] = Variable<int>(priority.value);
    }
    if (active.present) {
      map['active'] = Variable<bool>(active.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ProviderPackagesCompanion(')
          ..write('uuid: $uuid, ')
          ..write('ownerId: $ownerId, ')
          ..write('syncSeq: $syncSeq, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('syncScope: $syncScope, ')
          ..write('providerUuid: $providerUuid, ')
          ..write('androidPackage: $androidPackage, ')
          ..write('priority: $priority, ')
          ..write('active: $active, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $MerchantAliasesTable extends MerchantAliases
    with TableInfo<$MerchantAliasesTable, MerchantAliasRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MerchantAliasesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uuidMeta = const VerificationMeta('uuid');
  @override
  late final GeneratedColumn<String> uuid = GeneratedColumn<String>(
    'uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ownerIdMeta = const VerificationMeta(
    'ownerId',
  );
  @override
  late final GeneratedColumn<String> ownerId = GeneratedColumn<String>(
    'owner_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('local'),
  );
  static const VerificationMeta _syncSeqMeta = const VerificationMeta(
    'syncSeq',
  );
  @override
  late final GeneratedColumn<int> syncSeq = GeneratedColumn<int>(
    'sync_seq',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _syncScopeMeta = const VerificationMeta(
    'syncScope',
  );
  @override
  late final GeneratedColumn<String> syncScope = GeneratedColumn<String>(
    'sync_scope',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('cloud_private'),
  );
  static const VerificationMeta _merchantUuidMeta = const VerificationMeta(
    'merchantUuid',
  );
  @override
  late final GeneratedColumn<String> merchantUuid = GeneratedColumn<String>(
    'merchant_uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES merchants (uuid) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _rawPatternMeta = const VerificationMeta(
    'rawPattern',
  );
  @override
  late final GeneratedColumn<String> rawPattern = GeneratedColumn<String>(
    'raw_pattern',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _defaultAccountUuidMeta =
      const VerificationMeta('defaultAccountUuid');
  @override
  late final GeneratedColumn<String> defaultAccountUuid =
      GeneratedColumn<String>(
        'default_account_uuid',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        defaultConstraints: GeneratedColumn.constraintIsAlways(
          'REFERENCES accounts (uuid) ON DELETE SET NULL',
        ),
      );
  @override
  List<GeneratedColumn> get $columns => [
    uuid,
    ownerId,
    syncSeq,
    updatedAt,
    deletedAt,
    syncScope,
    merchantUuid,
    rawPattern,
    defaultAccountUuid,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'merchant_aliases';
  @override
  VerificationContext validateIntegrity(
    Insertable<MerchantAliasRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uuid')) {
      context.handle(
        _uuidMeta,
        uuid.isAcceptableOrUnknown(data['uuid']!, _uuidMeta),
      );
    } else if (isInserting) {
      context.missing(_uuidMeta);
    }
    if (data.containsKey('owner_id')) {
      context.handle(
        _ownerIdMeta,
        ownerId.isAcceptableOrUnknown(data['owner_id']!, _ownerIdMeta),
      );
    }
    if (data.containsKey('sync_seq')) {
      context.handle(
        _syncSeqMeta,
        syncSeq.isAcceptableOrUnknown(data['sync_seq']!, _syncSeqMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('sync_scope')) {
      context.handle(
        _syncScopeMeta,
        syncScope.isAcceptableOrUnknown(data['sync_scope']!, _syncScopeMeta),
      );
    }
    if (data.containsKey('merchant_uuid')) {
      context.handle(
        _merchantUuidMeta,
        merchantUuid.isAcceptableOrUnknown(
          data['merchant_uuid']!,
          _merchantUuidMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_merchantUuidMeta);
    }
    if (data.containsKey('raw_pattern')) {
      context.handle(
        _rawPatternMeta,
        rawPattern.isAcceptableOrUnknown(data['raw_pattern']!, _rawPatternMeta),
      );
    } else if (isInserting) {
      context.missing(_rawPatternMeta);
    }
    if (data.containsKey('default_account_uuid')) {
      context.handle(
        _defaultAccountUuidMeta,
        defaultAccountUuid.isAcceptableOrUnknown(
          data['default_account_uuid']!,
          _defaultAccountUuidMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uuid};
  @override
  MerchantAliasRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MerchantAliasRow(
      uuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uuid'],
      )!,
      ownerId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}owner_id'],
      )!,
      syncSeq: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sync_seq'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      syncScope: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sync_scope'],
      )!,
      merchantUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}merchant_uuid'],
      )!,
      rawPattern: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}raw_pattern'],
      )!,
      defaultAccountUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}default_account_uuid'],
      ),
    );
  }

  @override
  $MerchantAliasesTable createAlias(String alias) {
    return $MerchantAliasesTable(attachedDatabase, alias);
  }
}

class MerchantAliasRow extends DataClass
    implements Insertable<MerchantAliasRow> {
  /// Client-generated UUIDv7 primary key (never AUTOINCREMENT).
  final String uuid;

  /// Single-user placeholder; re-keyed on future cloud sign-in.
  final String ownerId;

  /// Monotonic server cursor watermark.
  final int syncSeq;

  /// Last modification timestamp in epoch milliseconds.
  final int updatedAt;

  /// Soft-delete tombstone in epoch milliseconds (`null` = live row).
  final int? deletedAt;

  /// `'local_only'` | `'cloud_private'`.
  final String syncScope;
  final String merchantUuid;
  final String rawPattern;
  final String? defaultAccountUuid;
  const MerchantAliasRow({
    required this.uuid,
    required this.ownerId,
    required this.syncSeq,
    required this.updatedAt,
    this.deletedAt,
    required this.syncScope,
    required this.merchantUuid,
    required this.rawPattern,
    this.defaultAccountUuid,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uuid'] = Variable<String>(uuid);
    map['owner_id'] = Variable<String>(ownerId);
    map['sync_seq'] = Variable<int>(syncSeq);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['sync_scope'] = Variable<String>(syncScope);
    map['merchant_uuid'] = Variable<String>(merchantUuid);
    map['raw_pattern'] = Variable<String>(rawPattern);
    if (!nullToAbsent || defaultAccountUuid != null) {
      map['default_account_uuid'] = Variable<String>(defaultAccountUuid);
    }
    return map;
  }

  MerchantAliasesCompanion toCompanion(bool nullToAbsent) {
    return MerchantAliasesCompanion(
      uuid: Value(uuid),
      ownerId: Value(ownerId),
      syncSeq: Value(syncSeq),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      syncScope: Value(syncScope),
      merchantUuid: Value(merchantUuid),
      rawPattern: Value(rawPattern),
      defaultAccountUuid: defaultAccountUuid == null && nullToAbsent
          ? const Value.absent()
          : Value(defaultAccountUuid),
    );
  }

  factory MerchantAliasRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MerchantAliasRow(
      uuid: serializer.fromJson<String>(json['uuid']),
      ownerId: serializer.fromJson<String>(json['ownerId']),
      syncSeq: serializer.fromJson<int>(json['syncSeq']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      deletedAt: serializer.fromJson<int?>(json['deletedAt']),
      syncScope: serializer.fromJson<String>(json['syncScope']),
      merchantUuid: serializer.fromJson<String>(json['merchantUuid']),
      rawPattern: serializer.fromJson<String>(json['rawPattern']),
      defaultAccountUuid: serializer.fromJson<String?>(
        json['defaultAccountUuid'],
      ),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uuid': serializer.toJson<String>(uuid),
      'ownerId': serializer.toJson<String>(ownerId),
      'syncSeq': serializer.toJson<int>(syncSeq),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'deletedAt': serializer.toJson<int?>(deletedAt),
      'syncScope': serializer.toJson<String>(syncScope),
      'merchantUuid': serializer.toJson<String>(merchantUuid),
      'rawPattern': serializer.toJson<String>(rawPattern),
      'defaultAccountUuid': serializer.toJson<String?>(defaultAccountUuid),
    };
  }

  MerchantAliasRow copyWith({
    String? uuid,
    String? ownerId,
    int? syncSeq,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    String? syncScope,
    String? merchantUuid,
    String? rawPattern,
    Value<String?> defaultAccountUuid = const Value.absent(),
  }) => MerchantAliasRow(
    uuid: uuid ?? this.uuid,
    ownerId: ownerId ?? this.ownerId,
    syncSeq: syncSeq ?? this.syncSeq,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    syncScope: syncScope ?? this.syncScope,
    merchantUuid: merchantUuid ?? this.merchantUuid,
    rawPattern: rawPattern ?? this.rawPattern,
    defaultAccountUuid: defaultAccountUuid.present
        ? defaultAccountUuid.value
        : this.defaultAccountUuid,
  );
  MerchantAliasRow copyWithCompanion(MerchantAliasesCompanion data) {
    return MerchantAliasRow(
      uuid: data.uuid.present ? data.uuid.value : this.uuid,
      ownerId: data.ownerId.present ? data.ownerId.value : this.ownerId,
      syncSeq: data.syncSeq.present ? data.syncSeq.value : this.syncSeq,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      syncScope: data.syncScope.present ? data.syncScope.value : this.syncScope,
      merchantUuid: data.merchantUuid.present
          ? data.merchantUuid.value
          : this.merchantUuid,
      rawPattern: data.rawPattern.present
          ? data.rawPattern.value
          : this.rawPattern,
      defaultAccountUuid: data.defaultAccountUuid.present
          ? data.defaultAccountUuid.value
          : this.defaultAccountUuid,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MerchantAliasRow(')
          ..write('uuid: $uuid, ')
          ..write('ownerId: $ownerId, ')
          ..write('syncSeq: $syncSeq, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('syncScope: $syncScope, ')
          ..write('merchantUuid: $merchantUuid, ')
          ..write('rawPattern: $rawPattern, ')
          ..write('defaultAccountUuid: $defaultAccountUuid')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    uuid,
    ownerId,
    syncSeq,
    updatedAt,
    deletedAt,
    syncScope,
    merchantUuid,
    rawPattern,
    defaultAccountUuid,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MerchantAliasRow &&
          other.uuid == this.uuid &&
          other.ownerId == this.ownerId &&
          other.syncSeq == this.syncSeq &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.syncScope == this.syncScope &&
          other.merchantUuid == this.merchantUuid &&
          other.rawPattern == this.rawPattern &&
          other.defaultAccountUuid == this.defaultAccountUuid);
}

class MerchantAliasesCompanion extends UpdateCompanion<MerchantAliasRow> {
  final Value<String> uuid;
  final Value<String> ownerId;
  final Value<int> syncSeq;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<String> syncScope;
  final Value<String> merchantUuid;
  final Value<String> rawPattern;
  final Value<String?> defaultAccountUuid;
  final Value<int> rowid;
  const MerchantAliasesCompanion({
    this.uuid = const Value.absent(),
    this.ownerId = const Value.absent(),
    this.syncSeq = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.syncScope = const Value.absent(),
    this.merchantUuid = const Value.absent(),
    this.rawPattern = const Value.absent(),
    this.defaultAccountUuid = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  MerchantAliasesCompanion.insert({
    required String uuid,
    this.ownerId = const Value.absent(),
    this.syncSeq = const Value.absent(),
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    this.syncScope = const Value.absent(),
    required String merchantUuid,
    required String rawPattern,
    this.defaultAccountUuid = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : uuid = Value(uuid),
       updatedAt = Value(updatedAt),
       merchantUuid = Value(merchantUuid),
       rawPattern = Value(rawPattern);
  static Insertable<MerchantAliasRow> custom({
    Expression<String>? uuid,
    Expression<String>? ownerId,
    Expression<int>? syncSeq,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<String>? syncScope,
    Expression<String>? merchantUuid,
    Expression<String>? rawPattern,
    Expression<String>? defaultAccountUuid,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uuid != null) 'uuid': uuid,
      if (ownerId != null) 'owner_id': ownerId,
      if (syncSeq != null) 'sync_seq': syncSeq,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (syncScope != null) 'sync_scope': syncScope,
      if (merchantUuid != null) 'merchant_uuid': merchantUuid,
      if (rawPattern != null) 'raw_pattern': rawPattern,
      if (defaultAccountUuid != null)
        'default_account_uuid': defaultAccountUuid,
      if (rowid != null) 'rowid': rowid,
    });
  }

  MerchantAliasesCompanion copyWith({
    Value<String>? uuid,
    Value<String>? ownerId,
    Value<int>? syncSeq,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<String>? syncScope,
    Value<String>? merchantUuid,
    Value<String>? rawPattern,
    Value<String?>? defaultAccountUuid,
    Value<int>? rowid,
  }) {
    return MerchantAliasesCompanion(
      uuid: uuid ?? this.uuid,
      ownerId: ownerId ?? this.ownerId,
      syncSeq: syncSeq ?? this.syncSeq,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      syncScope: syncScope ?? this.syncScope,
      merchantUuid: merchantUuid ?? this.merchantUuid,
      rawPattern: rawPattern ?? this.rawPattern,
      defaultAccountUuid: defaultAccountUuid ?? this.defaultAccountUuid,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uuid.present) {
      map['uuid'] = Variable<String>(uuid.value);
    }
    if (ownerId.present) {
      map['owner_id'] = Variable<String>(ownerId.value);
    }
    if (syncSeq.present) {
      map['sync_seq'] = Variable<int>(syncSeq.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (syncScope.present) {
      map['sync_scope'] = Variable<String>(syncScope.value);
    }
    if (merchantUuid.present) {
      map['merchant_uuid'] = Variable<String>(merchantUuid.value);
    }
    if (rawPattern.present) {
      map['raw_pattern'] = Variable<String>(rawPattern.value);
    }
    if (defaultAccountUuid.present) {
      map['default_account_uuid'] = Variable<String>(defaultAccountUuid.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MerchantAliasesCompanion(')
          ..write('uuid: $uuid, ')
          ..write('ownerId: $ownerId, ')
          ..write('syncSeq: $syncSeq, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('syncScope: $syncScope, ')
          ..write('merchantUuid: $merchantUuid, ')
          ..write('rawPattern: $rawPattern, ')
          ..write('defaultAccountUuid: $defaultAccountUuid, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ReconciliationsTable extends Reconciliations
    with TableInfo<$ReconciliationsTable, ReconciliationRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ReconciliationsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uuidMeta = const VerificationMeta('uuid');
  @override
  late final GeneratedColumn<String> uuid = GeneratedColumn<String>(
    'uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ownerIdMeta = const VerificationMeta(
    'ownerId',
  );
  @override
  late final GeneratedColumn<String> ownerId = GeneratedColumn<String>(
    'owner_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('local'),
  );
  static const VerificationMeta _syncSeqMeta = const VerificationMeta(
    'syncSeq',
  );
  @override
  late final GeneratedColumn<int> syncSeq = GeneratedColumn<int>(
    'sync_seq',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _syncScopeMeta = const VerificationMeta(
    'syncScope',
  );
  @override
  late final GeneratedColumn<String> syncScope = GeneratedColumn<String>(
    'sync_scope',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('cloud_private'),
  );
  static const VerificationMeta _debitPostingUuidMeta = const VerificationMeta(
    'debitPostingUuid',
  );
  @override
  late final GeneratedColumn<String> debitPostingUuid = GeneratedColumn<String>(
    'debit_posting_uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES postings (uuid) ON DELETE RESTRICT',
    ),
  );
  static const VerificationMeta _creditPostingUuidMeta = const VerificationMeta(
    'creditPostingUuid',
  );
  @override
  late final GeneratedColumn<String> creditPostingUuid =
      GeneratedColumn<String>(
        'credit_posting_uuid',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
        defaultConstraints: GeneratedColumn.constraintIsAlways(
          'REFERENCES postings (uuid) ON DELETE RESTRICT',
        ),
      );
  static const VerificationMeta _amountMinorMeta = const VerificationMeta(
    'amountMinor',
  );
  @override
  late final GeneratedColumn<int> amountMinor = GeneratedColumn<int>(
    'amount_minor',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _reconciledAtMeta = const VerificationMeta(
    'reconciledAt',
  );
  @override
  late final GeneratedColumn<int> reconciledAt = GeneratedColumn<int>(
    'reconciled_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    uuid,
    ownerId,
    syncSeq,
    updatedAt,
    deletedAt,
    syncScope,
    debitPostingUuid,
    creditPostingUuid,
    amountMinor,
    reconciledAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'reconciliations';
  @override
  VerificationContext validateIntegrity(
    Insertable<ReconciliationRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uuid')) {
      context.handle(
        _uuidMeta,
        uuid.isAcceptableOrUnknown(data['uuid']!, _uuidMeta),
      );
    } else if (isInserting) {
      context.missing(_uuidMeta);
    }
    if (data.containsKey('owner_id')) {
      context.handle(
        _ownerIdMeta,
        ownerId.isAcceptableOrUnknown(data['owner_id']!, _ownerIdMeta),
      );
    }
    if (data.containsKey('sync_seq')) {
      context.handle(
        _syncSeqMeta,
        syncSeq.isAcceptableOrUnknown(data['sync_seq']!, _syncSeqMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('sync_scope')) {
      context.handle(
        _syncScopeMeta,
        syncScope.isAcceptableOrUnknown(data['sync_scope']!, _syncScopeMeta),
      );
    }
    if (data.containsKey('debit_posting_uuid')) {
      context.handle(
        _debitPostingUuidMeta,
        debitPostingUuid.isAcceptableOrUnknown(
          data['debit_posting_uuid']!,
          _debitPostingUuidMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_debitPostingUuidMeta);
    }
    if (data.containsKey('credit_posting_uuid')) {
      context.handle(
        _creditPostingUuidMeta,
        creditPostingUuid.isAcceptableOrUnknown(
          data['credit_posting_uuid']!,
          _creditPostingUuidMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_creditPostingUuidMeta);
    }
    if (data.containsKey('amount_minor')) {
      context.handle(
        _amountMinorMeta,
        amountMinor.isAcceptableOrUnknown(
          data['amount_minor']!,
          _amountMinorMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_amountMinorMeta);
    }
    if (data.containsKey('reconciled_at')) {
      context.handle(
        _reconciledAtMeta,
        reconciledAt.isAcceptableOrUnknown(
          data['reconciled_at']!,
          _reconciledAtMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_reconciledAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uuid};
  @override
  ReconciliationRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ReconciliationRow(
      uuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uuid'],
      )!,
      ownerId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}owner_id'],
      )!,
      syncSeq: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sync_seq'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      syncScope: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sync_scope'],
      )!,
      debitPostingUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}debit_posting_uuid'],
      )!,
      creditPostingUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}credit_posting_uuid'],
      )!,
      amountMinor: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}amount_minor'],
      )!,
      reconciledAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}reconciled_at'],
      )!,
    );
  }

  @override
  $ReconciliationsTable createAlias(String alias) {
    return $ReconciliationsTable(attachedDatabase, alias);
  }
}

class ReconciliationRow extends DataClass
    implements Insertable<ReconciliationRow> {
  /// Client-generated UUIDv7 primary key (never AUTOINCREMENT).
  final String uuid;

  /// Single-user placeholder; re-keyed on future cloud sign-in.
  final String ownerId;

  /// Monotonic server cursor watermark.
  final int syncSeq;

  /// Last modification timestamp in epoch milliseconds.
  final int updatedAt;

  /// Soft-delete tombstone in epoch milliseconds (`null` = live row).
  final int? deletedAt;

  /// `'local_only'` | `'cloud_private'`.
  final String syncScope;
  final String debitPostingUuid;
  final String creditPostingUuid;
  final int amountMinor;
  final int reconciledAt;
  const ReconciliationRow({
    required this.uuid,
    required this.ownerId,
    required this.syncSeq,
    required this.updatedAt,
    this.deletedAt,
    required this.syncScope,
    required this.debitPostingUuid,
    required this.creditPostingUuid,
    required this.amountMinor,
    required this.reconciledAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uuid'] = Variable<String>(uuid);
    map['owner_id'] = Variable<String>(ownerId);
    map['sync_seq'] = Variable<int>(syncSeq);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['sync_scope'] = Variable<String>(syncScope);
    map['debit_posting_uuid'] = Variable<String>(debitPostingUuid);
    map['credit_posting_uuid'] = Variable<String>(creditPostingUuid);
    map['amount_minor'] = Variable<int>(amountMinor);
    map['reconciled_at'] = Variable<int>(reconciledAt);
    return map;
  }

  ReconciliationsCompanion toCompanion(bool nullToAbsent) {
    return ReconciliationsCompanion(
      uuid: Value(uuid),
      ownerId: Value(ownerId),
      syncSeq: Value(syncSeq),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      syncScope: Value(syncScope),
      debitPostingUuid: Value(debitPostingUuid),
      creditPostingUuid: Value(creditPostingUuid),
      amountMinor: Value(amountMinor),
      reconciledAt: Value(reconciledAt),
    );
  }

  factory ReconciliationRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ReconciliationRow(
      uuid: serializer.fromJson<String>(json['uuid']),
      ownerId: serializer.fromJson<String>(json['ownerId']),
      syncSeq: serializer.fromJson<int>(json['syncSeq']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      deletedAt: serializer.fromJson<int?>(json['deletedAt']),
      syncScope: serializer.fromJson<String>(json['syncScope']),
      debitPostingUuid: serializer.fromJson<String>(json['debitPostingUuid']),
      creditPostingUuid: serializer.fromJson<String>(json['creditPostingUuid']),
      amountMinor: serializer.fromJson<int>(json['amountMinor']),
      reconciledAt: serializer.fromJson<int>(json['reconciledAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uuid': serializer.toJson<String>(uuid),
      'ownerId': serializer.toJson<String>(ownerId),
      'syncSeq': serializer.toJson<int>(syncSeq),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'deletedAt': serializer.toJson<int?>(deletedAt),
      'syncScope': serializer.toJson<String>(syncScope),
      'debitPostingUuid': serializer.toJson<String>(debitPostingUuid),
      'creditPostingUuid': serializer.toJson<String>(creditPostingUuid),
      'amountMinor': serializer.toJson<int>(amountMinor),
      'reconciledAt': serializer.toJson<int>(reconciledAt),
    };
  }

  ReconciliationRow copyWith({
    String? uuid,
    String? ownerId,
    int? syncSeq,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    String? syncScope,
    String? debitPostingUuid,
    String? creditPostingUuid,
    int? amountMinor,
    int? reconciledAt,
  }) => ReconciliationRow(
    uuid: uuid ?? this.uuid,
    ownerId: ownerId ?? this.ownerId,
    syncSeq: syncSeq ?? this.syncSeq,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    syncScope: syncScope ?? this.syncScope,
    debitPostingUuid: debitPostingUuid ?? this.debitPostingUuid,
    creditPostingUuid: creditPostingUuid ?? this.creditPostingUuid,
    amountMinor: amountMinor ?? this.amountMinor,
    reconciledAt: reconciledAt ?? this.reconciledAt,
  );
  ReconciliationRow copyWithCompanion(ReconciliationsCompanion data) {
    return ReconciliationRow(
      uuid: data.uuid.present ? data.uuid.value : this.uuid,
      ownerId: data.ownerId.present ? data.ownerId.value : this.ownerId,
      syncSeq: data.syncSeq.present ? data.syncSeq.value : this.syncSeq,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      syncScope: data.syncScope.present ? data.syncScope.value : this.syncScope,
      debitPostingUuid: data.debitPostingUuid.present
          ? data.debitPostingUuid.value
          : this.debitPostingUuid,
      creditPostingUuid: data.creditPostingUuid.present
          ? data.creditPostingUuid.value
          : this.creditPostingUuid,
      amountMinor: data.amountMinor.present
          ? data.amountMinor.value
          : this.amountMinor,
      reconciledAt: data.reconciledAt.present
          ? data.reconciledAt.value
          : this.reconciledAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ReconciliationRow(')
          ..write('uuid: $uuid, ')
          ..write('ownerId: $ownerId, ')
          ..write('syncSeq: $syncSeq, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('syncScope: $syncScope, ')
          ..write('debitPostingUuid: $debitPostingUuid, ')
          ..write('creditPostingUuid: $creditPostingUuid, ')
          ..write('amountMinor: $amountMinor, ')
          ..write('reconciledAt: $reconciledAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    uuid,
    ownerId,
    syncSeq,
    updatedAt,
    deletedAt,
    syncScope,
    debitPostingUuid,
    creditPostingUuid,
    amountMinor,
    reconciledAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ReconciliationRow &&
          other.uuid == this.uuid &&
          other.ownerId == this.ownerId &&
          other.syncSeq == this.syncSeq &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.syncScope == this.syncScope &&
          other.debitPostingUuid == this.debitPostingUuid &&
          other.creditPostingUuid == this.creditPostingUuid &&
          other.amountMinor == this.amountMinor &&
          other.reconciledAt == this.reconciledAt);
}

class ReconciliationsCompanion extends UpdateCompanion<ReconciliationRow> {
  final Value<String> uuid;
  final Value<String> ownerId;
  final Value<int> syncSeq;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<String> syncScope;
  final Value<String> debitPostingUuid;
  final Value<String> creditPostingUuid;
  final Value<int> amountMinor;
  final Value<int> reconciledAt;
  final Value<int> rowid;
  const ReconciliationsCompanion({
    this.uuid = const Value.absent(),
    this.ownerId = const Value.absent(),
    this.syncSeq = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.syncScope = const Value.absent(),
    this.debitPostingUuid = const Value.absent(),
    this.creditPostingUuid = const Value.absent(),
    this.amountMinor = const Value.absent(),
    this.reconciledAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ReconciliationsCompanion.insert({
    required String uuid,
    this.ownerId = const Value.absent(),
    this.syncSeq = const Value.absent(),
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    this.syncScope = const Value.absent(),
    required String debitPostingUuid,
    required String creditPostingUuid,
    required int amountMinor,
    required int reconciledAt,
    this.rowid = const Value.absent(),
  }) : uuid = Value(uuid),
       updatedAt = Value(updatedAt),
       debitPostingUuid = Value(debitPostingUuid),
       creditPostingUuid = Value(creditPostingUuid),
       amountMinor = Value(amountMinor),
       reconciledAt = Value(reconciledAt);
  static Insertable<ReconciliationRow> custom({
    Expression<String>? uuid,
    Expression<String>? ownerId,
    Expression<int>? syncSeq,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<String>? syncScope,
    Expression<String>? debitPostingUuid,
    Expression<String>? creditPostingUuid,
    Expression<int>? amountMinor,
    Expression<int>? reconciledAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uuid != null) 'uuid': uuid,
      if (ownerId != null) 'owner_id': ownerId,
      if (syncSeq != null) 'sync_seq': syncSeq,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (syncScope != null) 'sync_scope': syncScope,
      if (debitPostingUuid != null) 'debit_posting_uuid': debitPostingUuid,
      if (creditPostingUuid != null) 'credit_posting_uuid': creditPostingUuid,
      if (amountMinor != null) 'amount_minor': amountMinor,
      if (reconciledAt != null) 'reconciled_at': reconciledAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ReconciliationsCompanion copyWith({
    Value<String>? uuid,
    Value<String>? ownerId,
    Value<int>? syncSeq,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<String>? syncScope,
    Value<String>? debitPostingUuid,
    Value<String>? creditPostingUuid,
    Value<int>? amountMinor,
    Value<int>? reconciledAt,
    Value<int>? rowid,
  }) {
    return ReconciliationsCompanion(
      uuid: uuid ?? this.uuid,
      ownerId: ownerId ?? this.ownerId,
      syncSeq: syncSeq ?? this.syncSeq,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      syncScope: syncScope ?? this.syncScope,
      debitPostingUuid: debitPostingUuid ?? this.debitPostingUuid,
      creditPostingUuid: creditPostingUuid ?? this.creditPostingUuid,
      amountMinor: amountMinor ?? this.amountMinor,
      reconciledAt: reconciledAt ?? this.reconciledAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uuid.present) {
      map['uuid'] = Variable<String>(uuid.value);
    }
    if (ownerId.present) {
      map['owner_id'] = Variable<String>(ownerId.value);
    }
    if (syncSeq.present) {
      map['sync_seq'] = Variable<int>(syncSeq.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (syncScope.present) {
      map['sync_scope'] = Variable<String>(syncScope.value);
    }
    if (debitPostingUuid.present) {
      map['debit_posting_uuid'] = Variable<String>(debitPostingUuid.value);
    }
    if (creditPostingUuid.present) {
      map['credit_posting_uuid'] = Variable<String>(creditPostingUuid.value);
    }
    if (amountMinor.present) {
      map['amount_minor'] = Variable<int>(amountMinor.value);
    }
    if (reconciledAt.present) {
      map['reconciled_at'] = Variable<int>(reconciledAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ReconciliationsCompanion(')
          ..write('uuid: $uuid, ')
          ..write('ownerId: $ownerId, ')
          ..write('syncSeq: $syncSeq, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('syncScope: $syncScope, ')
          ..write('debitPostingUuid: $debitPostingUuid, ')
          ..write('creditPostingUuid: $creditPostingUuid, ')
          ..write('amountMinor: $amountMinor, ')
          ..write('reconciledAt: $reconciledAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ReceiptItemsTable extends ReceiptItems
    with TableInfo<$ReceiptItemsTable, ReceiptItemRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ReceiptItemsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uuidMeta = const VerificationMeta('uuid');
  @override
  late final GeneratedColumn<String> uuid = GeneratedColumn<String>(
    'uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ownerIdMeta = const VerificationMeta(
    'ownerId',
  );
  @override
  late final GeneratedColumn<String> ownerId = GeneratedColumn<String>(
    'owner_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('local'),
  );
  static const VerificationMeta _syncSeqMeta = const VerificationMeta(
    'syncSeq',
  );
  @override
  late final GeneratedColumn<int> syncSeq = GeneratedColumn<int>(
    'sync_seq',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _syncScopeMeta = const VerificationMeta(
    'syncScope',
  );
  @override
  late final GeneratedColumn<String> syncScope = GeneratedColumn<String>(
    'sync_scope',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('cloud_private'),
  );
  static const VerificationMeta _entryUuidMeta = const VerificationMeta(
    'entryUuid',
  );
  @override
  late final GeneratedColumn<String> entryUuid = GeneratedColumn<String>(
    'entry_uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES entries (uuid) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _qtyMeta = const VerificationMeta('qty');
  @override
  late final GeneratedColumn<double> qty = GeneratedColumn<double>(
    'qty',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(1.0),
  );
  static const VerificationMeta _unitPriceMinorMeta = const VerificationMeta(
    'unitPriceMinor',
  );
  @override
  late final GeneratedColumn<int> unitPriceMinor = GeneratedColumn<int>(
    'unit_price_minor',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _lineTotalMinorMeta = const VerificationMeta(
    'lineTotalMinor',
  );
  @override
  late final GeneratedColumn<int> lineTotalMinor = GeneratedColumn<int>(
    'line_total_minor',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _expenseAccountUuidMeta =
      const VerificationMeta('expenseAccountUuid');
  @override
  late final GeneratedColumn<String> expenseAccountUuid =
      GeneratedColumn<String>(
        'expense_account_uuid',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
        defaultConstraints: GeneratedColumn.constraintIsAlways(
          'REFERENCES accounts (uuid) ON DELETE RESTRICT',
        ),
      );
  static const VerificationMeta _componentsJsonMeta = const VerificationMeta(
    'componentsJson',
  );
  @override
  late final GeneratedColumn<String> componentsJson = GeneratedColumn<String>(
    'components_json',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    uuid,
    ownerId,
    syncSeq,
    updatedAt,
    deletedAt,
    syncScope,
    entryUuid,
    name,
    qty,
    unitPriceMinor,
    lineTotalMinor,
    expenseAccountUuid,
    componentsJson,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'receipt_items';
  @override
  VerificationContext validateIntegrity(
    Insertable<ReceiptItemRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uuid')) {
      context.handle(
        _uuidMeta,
        uuid.isAcceptableOrUnknown(data['uuid']!, _uuidMeta),
      );
    } else if (isInserting) {
      context.missing(_uuidMeta);
    }
    if (data.containsKey('owner_id')) {
      context.handle(
        _ownerIdMeta,
        ownerId.isAcceptableOrUnknown(data['owner_id']!, _ownerIdMeta),
      );
    }
    if (data.containsKey('sync_seq')) {
      context.handle(
        _syncSeqMeta,
        syncSeq.isAcceptableOrUnknown(data['sync_seq']!, _syncSeqMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('sync_scope')) {
      context.handle(
        _syncScopeMeta,
        syncScope.isAcceptableOrUnknown(data['sync_scope']!, _syncScopeMeta),
      );
    }
    if (data.containsKey('entry_uuid')) {
      context.handle(
        _entryUuidMeta,
        entryUuid.isAcceptableOrUnknown(data['entry_uuid']!, _entryUuidMeta),
      );
    } else if (isInserting) {
      context.missing(_entryUuidMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('qty')) {
      context.handle(
        _qtyMeta,
        qty.isAcceptableOrUnknown(data['qty']!, _qtyMeta),
      );
    }
    if (data.containsKey('unit_price_minor')) {
      context.handle(
        _unitPriceMinorMeta,
        unitPriceMinor.isAcceptableOrUnknown(
          data['unit_price_minor']!,
          _unitPriceMinorMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_unitPriceMinorMeta);
    }
    if (data.containsKey('line_total_minor')) {
      context.handle(
        _lineTotalMinorMeta,
        lineTotalMinor.isAcceptableOrUnknown(
          data['line_total_minor']!,
          _lineTotalMinorMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_lineTotalMinorMeta);
    }
    if (data.containsKey('expense_account_uuid')) {
      context.handle(
        _expenseAccountUuidMeta,
        expenseAccountUuid.isAcceptableOrUnknown(
          data['expense_account_uuid']!,
          _expenseAccountUuidMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_expenseAccountUuidMeta);
    }
    if (data.containsKey('components_json')) {
      context.handle(
        _componentsJsonMeta,
        componentsJson.isAcceptableOrUnknown(
          data['components_json']!,
          _componentsJsonMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uuid};
  @override
  ReceiptItemRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ReceiptItemRow(
      uuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uuid'],
      )!,
      ownerId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}owner_id'],
      )!,
      syncSeq: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sync_seq'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      syncScope: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sync_scope'],
      )!,
      entryUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}entry_uuid'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      qty: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}qty'],
      )!,
      unitPriceMinor: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}unit_price_minor'],
      )!,
      lineTotalMinor: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}line_total_minor'],
      )!,
      expenseAccountUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}expense_account_uuid'],
      )!,
      componentsJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}components_json'],
      ),
    );
  }

  @override
  $ReceiptItemsTable createAlias(String alias) {
    return $ReceiptItemsTable(attachedDatabase, alias);
  }
}

class ReceiptItemRow extends DataClass implements Insertable<ReceiptItemRow> {
  /// Client-generated UUIDv7 primary key (never AUTOINCREMENT).
  final String uuid;

  /// Single-user placeholder; re-keyed on future cloud sign-in.
  final String ownerId;

  /// Monotonic server cursor watermark.
  final int syncSeq;

  /// Last modification timestamp in epoch milliseconds.
  final int updatedAt;

  /// Soft-delete tombstone in epoch milliseconds (`null` = live row).
  final int? deletedAt;

  /// `'local_only'` | `'cloud_private'`.
  final String syncScope;
  final String entryUuid;
  final String name;
  final double qty;
  final int unitPriceMinor;
  final int lineTotalMinor;
  final String expenseAccountUuid;

  /// JSON array of bundle sub-item labels (e.g. `["MC PLAIN RICE", "PEPSI"]`).
  final String? componentsJson;
  const ReceiptItemRow({
    required this.uuid,
    required this.ownerId,
    required this.syncSeq,
    required this.updatedAt,
    this.deletedAt,
    required this.syncScope,
    required this.entryUuid,
    required this.name,
    required this.qty,
    required this.unitPriceMinor,
    required this.lineTotalMinor,
    required this.expenseAccountUuid,
    this.componentsJson,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uuid'] = Variable<String>(uuid);
    map['owner_id'] = Variable<String>(ownerId);
    map['sync_seq'] = Variable<int>(syncSeq);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['sync_scope'] = Variable<String>(syncScope);
    map['entry_uuid'] = Variable<String>(entryUuid);
    map['name'] = Variable<String>(name);
    map['qty'] = Variable<double>(qty);
    map['unit_price_minor'] = Variable<int>(unitPriceMinor);
    map['line_total_minor'] = Variable<int>(lineTotalMinor);
    map['expense_account_uuid'] = Variable<String>(expenseAccountUuid);
    if (!nullToAbsent || componentsJson != null) {
      map['components_json'] = Variable<String>(componentsJson);
    }
    return map;
  }

  ReceiptItemsCompanion toCompanion(bool nullToAbsent) {
    return ReceiptItemsCompanion(
      uuid: Value(uuid),
      ownerId: Value(ownerId),
      syncSeq: Value(syncSeq),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      syncScope: Value(syncScope),
      entryUuid: Value(entryUuid),
      name: Value(name),
      qty: Value(qty),
      unitPriceMinor: Value(unitPriceMinor),
      lineTotalMinor: Value(lineTotalMinor),
      expenseAccountUuid: Value(expenseAccountUuid),
      componentsJson: componentsJson == null && nullToAbsent
          ? const Value.absent()
          : Value(componentsJson),
    );
  }

  factory ReceiptItemRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ReceiptItemRow(
      uuid: serializer.fromJson<String>(json['uuid']),
      ownerId: serializer.fromJson<String>(json['ownerId']),
      syncSeq: serializer.fromJson<int>(json['syncSeq']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      deletedAt: serializer.fromJson<int?>(json['deletedAt']),
      syncScope: serializer.fromJson<String>(json['syncScope']),
      entryUuid: serializer.fromJson<String>(json['entryUuid']),
      name: serializer.fromJson<String>(json['name']),
      qty: serializer.fromJson<double>(json['qty']),
      unitPriceMinor: serializer.fromJson<int>(json['unitPriceMinor']),
      lineTotalMinor: serializer.fromJson<int>(json['lineTotalMinor']),
      expenseAccountUuid: serializer.fromJson<String>(
        json['expenseAccountUuid'],
      ),
      componentsJson: serializer.fromJson<String?>(json['componentsJson']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uuid': serializer.toJson<String>(uuid),
      'ownerId': serializer.toJson<String>(ownerId),
      'syncSeq': serializer.toJson<int>(syncSeq),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'deletedAt': serializer.toJson<int?>(deletedAt),
      'syncScope': serializer.toJson<String>(syncScope),
      'entryUuid': serializer.toJson<String>(entryUuid),
      'name': serializer.toJson<String>(name),
      'qty': serializer.toJson<double>(qty),
      'unitPriceMinor': serializer.toJson<int>(unitPriceMinor),
      'lineTotalMinor': serializer.toJson<int>(lineTotalMinor),
      'expenseAccountUuid': serializer.toJson<String>(expenseAccountUuid),
      'componentsJson': serializer.toJson<String?>(componentsJson),
    };
  }

  ReceiptItemRow copyWith({
    String? uuid,
    String? ownerId,
    int? syncSeq,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    String? syncScope,
    String? entryUuid,
    String? name,
    double? qty,
    int? unitPriceMinor,
    int? lineTotalMinor,
    String? expenseAccountUuid,
    Value<String?> componentsJson = const Value.absent(),
  }) => ReceiptItemRow(
    uuid: uuid ?? this.uuid,
    ownerId: ownerId ?? this.ownerId,
    syncSeq: syncSeq ?? this.syncSeq,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    syncScope: syncScope ?? this.syncScope,
    entryUuid: entryUuid ?? this.entryUuid,
    name: name ?? this.name,
    qty: qty ?? this.qty,
    unitPriceMinor: unitPriceMinor ?? this.unitPriceMinor,
    lineTotalMinor: lineTotalMinor ?? this.lineTotalMinor,
    expenseAccountUuid: expenseAccountUuid ?? this.expenseAccountUuid,
    componentsJson: componentsJson.present
        ? componentsJson.value
        : this.componentsJson,
  );
  ReceiptItemRow copyWithCompanion(ReceiptItemsCompanion data) {
    return ReceiptItemRow(
      uuid: data.uuid.present ? data.uuid.value : this.uuid,
      ownerId: data.ownerId.present ? data.ownerId.value : this.ownerId,
      syncSeq: data.syncSeq.present ? data.syncSeq.value : this.syncSeq,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      syncScope: data.syncScope.present ? data.syncScope.value : this.syncScope,
      entryUuid: data.entryUuid.present ? data.entryUuid.value : this.entryUuid,
      name: data.name.present ? data.name.value : this.name,
      qty: data.qty.present ? data.qty.value : this.qty,
      unitPriceMinor: data.unitPriceMinor.present
          ? data.unitPriceMinor.value
          : this.unitPriceMinor,
      lineTotalMinor: data.lineTotalMinor.present
          ? data.lineTotalMinor.value
          : this.lineTotalMinor,
      expenseAccountUuid: data.expenseAccountUuid.present
          ? data.expenseAccountUuid.value
          : this.expenseAccountUuid,
      componentsJson: data.componentsJson.present
          ? data.componentsJson.value
          : this.componentsJson,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ReceiptItemRow(')
          ..write('uuid: $uuid, ')
          ..write('ownerId: $ownerId, ')
          ..write('syncSeq: $syncSeq, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('syncScope: $syncScope, ')
          ..write('entryUuid: $entryUuid, ')
          ..write('name: $name, ')
          ..write('qty: $qty, ')
          ..write('unitPriceMinor: $unitPriceMinor, ')
          ..write('lineTotalMinor: $lineTotalMinor, ')
          ..write('expenseAccountUuid: $expenseAccountUuid, ')
          ..write('componentsJson: $componentsJson')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    uuid,
    ownerId,
    syncSeq,
    updatedAt,
    deletedAt,
    syncScope,
    entryUuid,
    name,
    qty,
    unitPriceMinor,
    lineTotalMinor,
    expenseAccountUuid,
    componentsJson,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ReceiptItemRow &&
          other.uuid == this.uuid &&
          other.ownerId == this.ownerId &&
          other.syncSeq == this.syncSeq &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.syncScope == this.syncScope &&
          other.entryUuid == this.entryUuid &&
          other.name == this.name &&
          other.qty == this.qty &&
          other.unitPriceMinor == this.unitPriceMinor &&
          other.lineTotalMinor == this.lineTotalMinor &&
          other.expenseAccountUuid == this.expenseAccountUuid &&
          other.componentsJson == this.componentsJson);
}

class ReceiptItemsCompanion extends UpdateCompanion<ReceiptItemRow> {
  final Value<String> uuid;
  final Value<String> ownerId;
  final Value<int> syncSeq;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<String> syncScope;
  final Value<String> entryUuid;
  final Value<String> name;
  final Value<double> qty;
  final Value<int> unitPriceMinor;
  final Value<int> lineTotalMinor;
  final Value<String> expenseAccountUuid;
  final Value<String?> componentsJson;
  final Value<int> rowid;
  const ReceiptItemsCompanion({
    this.uuid = const Value.absent(),
    this.ownerId = const Value.absent(),
    this.syncSeq = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.syncScope = const Value.absent(),
    this.entryUuid = const Value.absent(),
    this.name = const Value.absent(),
    this.qty = const Value.absent(),
    this.unitPriceMinor = const Value.absent(),
    this.lineTotalMinor = const Value.absent(),
    this.expenseAccountUuid = const Value.absent(),
    this.componentsJson = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ReceiptItemsCompanion.insert({
    required String uuid,
    this.ownerId = const Value.absent(),
    this.syncSeq = const Value.absent(),
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    this.syncScope = const Value.absent(),
    required String entryUuid,
    required String name,
    this.qty = const Value.absent(),
    required int unitPriceMinor,
    required int lineTotalMinor,
    required String expenseAccountUuid,
    this.componentsJson = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : uuid = Value(uuid),
       updatedAt = Value(updatedAt),
       entryUuid = Value(entryUuid),
       name = Value(name),
       unitPriceMinor = Value(unitPriceMinor),
       lineTotalMinor = Value(lineTotalMinor),
       expenseAccountUuid = Value(expenseAccountUuid);
  static Insertable<ReceiptItemRow> custom({
    Expression<String>? uuid,
    Expression<String>? ownerId,
    Expression<int>? syncSeq,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<String>? syncScope,
    Expression<String>? entryUuid,
    Expression<String>? name,
    Expression<double>? qty,
    Expression<int>? unitPriceMinor,
    Expression<int>? lineTotalMinor,
    Expression<String>? expenseAccountUuid,
    Expression<String>? componentsJson,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uuid != null) 'uuid': uuid,
      if (ownerId != null) 'owner_id': ownerId,
      if (syncSeq != null) 'sync_seq': syncSeq,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (syncScope != null) 'sync_scope': syncScope,
      if (entryUuid != null) 'entry_uuid': entryUuid,
      if (name != null) 'name': name,
      if (qty != null) 'qty': qty,
      if (unitPriceMinor != null) 'unit_price_minor': unitPriceMinor,
      if (lineTotalMinor != null) 'line_total_minor': lineTotalMinor,
      if (expenseAccountUuid != null)
        'expense_account_uuid': expenseAccountUuid,
      if (componentsJson != null) 'components_json': componentsJson,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ReceiptItemsCompanion copyWith({
    Value<String>? uuid,
    Value<String>? ownerId,
    Value<int>? syncSeq,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<String>? syncScope,
    Value<String>? entryUuid,
    Value<String>? name,
    Value<double>? qty,
    Value<int>? unitPriceMinor,
    Value<int>? lineTotalMinor,
    Value<String>? expenseAccountUuid,
    Value<String?>? componentsJson,
    Value<int>? rowid,
  }) {
    return ReceiptItemsCompanion(
      uuid: uuid ?? this.uuid,
      ownerId: ownerId ?? this.ownerId,
      syncSeq: syncSeq ?? this.syncSeq,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      syncScope: syncScope ?? this.syncScope,
      entryUuid: entryUuid ?? this.entryUuid,
      name: name ?? this.name,
      qty: qty ?? this.qty,
      unitPriceMinor: unitPriceMinor ?? this.unitPriceMinor,
      lineTotalMinor: lineTotalMinor ?? this.lineTotalMinor,
      expenseAccountUuid: expenseAccountUuid ?? this.expenseAccountUuid,
      componentsJson: componentsJson ?? this.componentsJson,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uuid.present) {
      map['uuid'] = Variable<String>(uuid.value);
    }
    if (ownerId.present) {
      map['owner_id'] = Variable<String>(ownerId.value);
    }
    if (syncSeq.present) {
      map['sync_seq'] = Variable<int>(syncSeq.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (syncScope.present) {
      map['sync_scope'] = Variable<String>(syncScope.value);
    }
    if (entryUuid.present) {
      map['entry_uuid'] = Variable<String>(entryUuid.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (qty.present) {
      map['qty'] = Variable<double>(qty.value);
    }
    if (unitPriceMinor.present) {
      map['unit_price_minor'] = Variable<int>(unitPriceMinor.value);
    }
    if (lineTotalMinor.present) {
      map['line_total_minor'] = Variable<int>(lineTotalMinor.value);
    }
    if (expenseAccountUuid.present) {
      map['expense_account_uuid'] = Variable<String>(expenseAccountUuid.value);
    }
    if (componentsJson.present) {
      map['components_json'] = Variable<String>(componentsJson.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ReceiptItemsCompanion(')
          ..write('uuid: $uuid, ')
          ..write('ownerId: $ownerId, ')
          ..write('syncSeq: $syncSeq, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('syncScope: $syncScope, ')
          ..write('entryUuid: $entryUuid, ')
          ..write('name: $name, ')
          ..write('qty: $qty, ')
          ..write('unitPriceMinor: $unitPriceMinor, ')
          ..write('lineTotalMinor: $lineTotalMinor, ')
          ..write('expenseAccountUuid: $expenseAccountUuid, ')
          ..write('componentsJson: $componentsJson, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ReceiptItemAssigneesTable extends ReceiptItemAssignees
    with TableInfo<$ReceiptItemAssigneesTable, ReceiptItemAssigneeRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ReceiptItemAssigneesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _receiptItemUuidMeta = const VerificationMeta(
    'receiptItemUuid',
  );
  @override
  late final GeneratedColumn<String> receiptItemUuid = GeneratedColumn<String>(
    'receipt_item_uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES receipt_items (uuid) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _personUuidMeta = const VerificationMeta(
    'personUuid',
  );
  @override
  late final GeneratedColumn<String> personUuid = GeneratedColumn<String>(
    'person_uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES people (uuid) ON DELETE RESTRICT',
    ),
  );
  @override
  List<GeneratedColumn> get $columns => [receiptItemUuid, personUuid];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'receipt_item_assignees';
  @override
  VerificationContext validateIntegrity(
    Insertable<ReceiptItemAssigneeRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('receipt_item_uuid')) {
      context.handle(
        _receiptItemUuidMeta,
        receiptItemUuid.isAcceptableOrUnknown(
          data['receipt_item_uuid']!,
          _receiptItemUuidMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_receiptItemUuidMeta);
    }
    if (data.containsKey('person_uuid')) {
      context.handle(
        _personUuidMeta,
        personUuid.isAcceptableOrUnknown(data['person_uuid']!, _personUuidMeta),
      );
    } else if (isInserting) {
      context.missing(_personUuidMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {receiptItemUuid, personUuid};
  @override
  ReceiptItemAssigneeRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ReceiptItemAssigneeRow(
      receiptItemUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}receipt_item_uuid'],
      )!,
      personUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}person_uuid'],
      )!,
    );
  }

  @override
  $ReceiptItemAssigneesTable createAlias(String alias) {
    return $ReceiptItemAssigneesTable(attachedDatabase, alias);
  }
}

class ReceiptItemAssigneeRow extends DataClass
    implements Insertable<ReceiptItemAssigneeRow> {
  final String receiptItemUuid;
  final String personUuid;
  const ReceiptItemAssigneeRow({
    required this.receiptItemUuid,
    required this.personUuid,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['receipt_item_uuid'] = Variable<String>(receiptItemUuid);
    map['person_uuid'] = Variable<String>(personUuid);
    return map;
  }

  ReceiptItemAssigneesCompanion toCompanion(bool nullToAbsent) {
    return ReceiptItemAssigneesCompanion(
      receiptItemUuid: Value(receiptItemUuid),
      personUuid: Value(personUuid),
    );
  }

  factory ReceiptItemAssigneeRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ReceiptItemAssigneeRow(
      receiptItemUuid: serializer.fromJson<String>(json['receiptItemUuid']),
      personUuid: serializer.fromJson<String>(json['personUuid']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'receiptItemUuid': serializer.toJson<String>(receiptItemUuid),
      'personUuid': serializer.toJson<String>(personUuid),
    };
  }

  ReceiptItemAssigneeRow copyWith({
    String? receiptItemUuid,
    String? personUuid,
  }) => ReceiptItemAssigneeRow(
    receiptItemUuid: receiptItemUuid ?? this.receiptItemUuid,
    personUuid: personUuid ?? this.personUuid,
  );
  ReceiptItemAssigneeRow copyWithCompanion(ReceiptItemAssigneesCompanion data) {
    return ReceiptItemAssigneeRow(
      receiptItemUuid: data.receiptItemUuid.present
          ? data.receiptItemUuid.value
          : this.receiptItemUuid,
      personUuid: data.personUuid.present
          ? data.personUuid.value
          : this.personUuid,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ReceiptItemAssigneeRow(')
          ..write('receiptItemUuid: $receiptItemUuid, ')
          ..write('personUuid: $personUuid')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(receiptItemUuid, personUuid);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ReceiptItemAssigneeRow &&
          other.receiptItemUuid == this.receiptItemUuid &&
          other.personUuid == this.personUuid);
}

class ReceiptItemAssigneesCompanion
    extends UpdateCompanion<ReceiptItemAssigneeRow> {
  final Value<String> receiptItemUuid;
  final Value<String> personUuid;
  final Value<int> rowid;
  const ReceiptItemAssigneesCompanion({
    this.receiptItemUuid = const Value.absent(),
    this.personUuid = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ReceiptItemAssigneesCompanion.insert({
    required String receiptItemUuid,
    required String personUuid,
    this.rowid = const Value.absent(),
  }) : receiptItemUuid = Value(receiptItemUuid),
       personUuid = Value(personUuid);
  static Insertable<ReceiptItemAssigneeRow> custom({
    Expression<String>? receiptItemUuid,
    Expression<String>? personUuid,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (receiptItemUuid != null) 'receipt_item_uuid': receiptItemUuid,
      if (personUuid != null) 'person_uuid': personUuid,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ReceiptItemAssigneesCompanion copyWith({
    Value<String>? receiptItemUuid,
    Value<String>? personUuid,
    Value<int>? rowid,
  }) {
    return ReceiptItemAssigneesCompanion(
      receiptItemUuid: receiptItemUuid ?? this.receiptItemUuid,
      personUuid: personUuid ?? this.personUuid,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (receiptItemUuid.present) {
      map['receipt_item_uuid'] = Variable<String>(receiptItemUuid.value);
    }
    if (personUuid.present) {
      map['person_uuid'] = Variable<String>(personUuid.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ReceiptItemAssigneesCompanion(')
          ..write('receiptItemUuid: $receiptItemUuid, ')
          ..write('personUuid: $personUuid, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AttachmentsTable extends Attachments
    with TableInfo<$AttachmentsTable, AttachmentRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AttachmentsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uuidMeta = const VerificationMeta('uuid');
  @override
  late final GeneratedColumn<String> uuid = GeneratedColumn<String>(
    'uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ownerIdMeta = const VerificationMeta(
    'ownerId',
  );
  @override
  late final GeneratedColumn<String> ownerId = GeneratedColumn<String>(
    'owner_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('local'),
  );
  static const VerificationMeta _syncSeqMeta = const VerificationMeta(
    'syncSeq',
  );
  @override
  late final GeneratedColumn<int> syncSeq = GeneratedColumn<int>(
    'sync_seq',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _syncScopeMeta = const VerificationMeta(
    'syncScope',
  );
  @override
  late final GeneratedColumn<String> syncScope = GeneratedColumn<String>(
    'sync_scope',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('cloud_private'),
  );
  static const VerificationMeta _entryUuidMeta = const VerificationMeta(
    'entryUuid',
  );
  @override
  late final GeneratedColumn<String> entryUuid = GeneratedColumn<String>(
    'entry_uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES entries (uuid) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _mimeTypeMeta = const VerificationMeta(
    'mimeType',
  );
  @override
  late final GeneratedColumn<String> mimeType = GeneratedColumn<String>(
    'mime_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _relativePathMeta = const VerificationMeta(
    'relativePath',
  );
  @override
  late final GeneratedColumn<String> relativePath = GeneratedColumn<String>(
    'relative_path',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sha256Meta = const VerificationMeta('sha256');
  @override
  late final GeneratedColumn<String> sha256 = GeneratedColumn<String>(
    'sha256',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    uuid,
    ownerId,
    syncSeq,
    updatedAt,
    deletedAt,
    syncScope,
    entryUuid,
    mimeType,
    relativePath,
    sha256,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'attachments';
  @override
  VerificationContext validateIntegrity(
    Insertable<AttachmentRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uuid')) {
      context.handle(
        _uuidMeta,
        uuid.isAcceptableOrUnknown(data['uuid']!, _uuidMeta),
      );
    } else if (isInserting) {
      context.missing(_uuidMeta);
    }
    if (data.containsKey('owner_id')) {
      context.handle(
        _ownerIdMeta,
        ownerId.isAcceptableOrUnknown(data['owner_id']!, _ownerIdMeta),
      );
    }
    if (data.containsKey('sync_seq')) {
      context.handle(
        _syncSeqMeta,
        syncSeq.isAcceptableOrUnknown(data['sync_seq']!, _syncSeqMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('sync_scope')) {
      context.handle(
        _syncScopeMeta,
        syncScope.isAcceptableOrUnknown(data['sync_scope']!, _syncScopeMeta),
      );
    }
    if (data.containsKey('entry_uuid')) {
      context.handle(
        _entryUuidMeta,
        entryUuid.isAcceptableOrUnknown(data['entry_uuid']!, _entryUuidMeta),
      );
    } else if (isInserting) {
      context.missing(_entryUuidMeta);
    }
    if (data.containsKey('mime_type')) {
      context.handle(
        _mimeTypeMeta,
        mimeType.isAcceptableOrUnknown(data['mime_type']!, _mimeTypeMeta),
      );
    } else if (isInserting) {
      context.missing(_mimeTypeMeta);
    }
    if (data.containsKey('relative_path')) {
      context.handle(
        _relativePathMeta,
        relativePath.isAcceptableOrUnknown(
          data['relative_path']!,
          _relativePathMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_relativePathMeta);
    }
    if (data.containsKey('sha256')) {
      context.handle(
        _sha256Meta,
        sha256.isAcceptableOrUnknown(data['sha256']!, _sha256Meta),
      );
    } else if (isInserting) {
      context.missing(_sha256Meta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uuid};
  @override
  AttachmentRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AttachmentRow(
      uuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uuid'],
      )!,
      ownerId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}owner_id'],
      )!,
      syncSeq: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sync_seq'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      syncScope: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sync_scope'],
      )!,
      entryUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}entry_uuid'],
      )!,
      mimeType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}mime_type'],
      )!,
      relativePath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}relative_path'],
      )!,
      sha256: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sha256'],
      )!,
    );
  }

  @override
  $AttachmentsTable createAlias(String alias) {
    return $AttachmentsTable(attachedDatabase, alias);
  }
}

class AttachmentRow extends DataClass implements Insertable<AttachmentRow> {
  /// Client-generated UUIDv7 primary key (never AUTOINCREMENT).
  final String uuid;

  /// Single-user placeholder; re-keyed on future cloud sign-in.
  final String ownerId;

  /// Monotonic server cursor watermark.
  final int syncSeq;

  /// Last modification timestamp in epoch milliseconds.
  final int updatedAt;

  /// Soft-delete tombstone in epoch milliseconds (`null` = live row).
  final int? deletedAt;

  /// `'local_only'` | `'cloud_private'`.
  final String syncScope;
  final String entryUuid;
  final String mimeType;
  final String relativePath;
  final String sha256;
  const AttachmentRow({
    required this.uuid,
    required this.ownerId,
    required this.syncSeq,
    required this.updatedAt,
    this.deletedAt,
    required this.syncScope,
    required this.entryUuid,
    required this.mimeType,
    required this.relativePath,
    required this.sha256,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uuid'] = Variable<String>(uuid);
    map['owner_id'] = Variable<String>(ownerId);
    map['sync_seq'] = Variable<int>(syncSeq);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['sync_scope'] = Variable<String>(syncScope);
    map['entry_uuid'] = Variable<String>(entryUuid);
    map['mime_type'] = Variable<String>(mimeType);
    map['relative_path'] = Variable<String>(relativePath);
    map['sha256'] = Variable<String>(sha256);
    return map;
  }

  AttachmentsCompanion toCompanion(bool nullToAbsent) {
    return AttachmentsCompanion(
      uuid: Value(uuid),
      ownerId: Value(ownerId),
      syncSeq: Value(syncSeq),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      syncScope: Value(syncScope),
      entryUuid: Value(entryUuid),
      mimeType: Value(mimeType),
      relativePath: Value(relativePath),
      sha256: Value(sha256),
    );
  }

  factory AttachmentRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AttachmentRow(
      uuid: serializer.fromJson<String>(json['uuid']),
      ownerId: serializer.fromJson<String>(json['ownerId']),
      syncSeq: serializer.fromJson<int>(json['syncSeq']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      deletedAt: serializer.fromJson<int?>(json['deletedAt']),
      syncScope: serializer.fromJson<String>(json['syncScope']),
      entryUuid: serializer.fromJson<String>(json['entryUuid']),
      mimeType: serializer.fromJson<String>(json['mimeType']),
      relativePath: serializer.fromJson<String>(json['relativePath']),
      sha256: serializer.fromJson<String>(json['sha256']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uuid': serializer.toJson<String>(uuid),
      'ownerId': serializer.toJson<String>(ownerId),
      'syncSeq': serializer.toJson<int>(syncSeq),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'deletedAt': serializer.toJson<int?>(deletedAt),
      'syncScope': serializer.toJson<String>(syncScope),
      'entryUuid': serializer.toJson<String>(entryUuid),
      'mimeType': serializer.toJson<String>(mimeType),
      'relativePath': serializer.toJson<String>(relativePath),
      'sha256': serializer.toJson<String>(sha256),
    };
  }

  AttachmentRow copyWith({
    String? uuid,
    String? ownerId,
    int? syncSeq,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    String? syncScope,
    String? entryUuid,
    String? mimeType,
    String? relativePath,
    String? sha256,
  }) => AttachmentRow(
    uuid: uuid ?? this.uuid,
    ownerId: ownerId ?? this.ownerId,
    syncSeq: syncSeq ?? this.syncSeq,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    syncScope: syncScope ?? this.syncScope,
    entryUuid: entryUuid ?? this.entryUuid,
    mimeType: mimeType ?? this.mimeType,
    relativePath: relativePath ?? this.relativePath,
    sha256: sha256 ?? this.sha256,
  );
  AttachmentRow copyWithCompanion(AttachmentsCompanion data) {
    return AttachmentRow(
      uuid: data.uuid.present ? data.uuid.value : this.uuid,
      ownerId: data.ownerId.present ? data.ownerId.value : this.ownerId,
      syncSeq: data.syncSeq.present ? data.syncSeq.value : this.syncSeq,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      syncScope: data.syncScope.present ? data.syncScope.value : this.syncScope,
      entryUuid: data.entryUuid.present ? data.entryUuid.value : this.entryUuid,
      mimeType: data.mimeType.present ? data.mimeType.value : this.mimeType,
      relativePath: data.relativePath.present
          ? data.relativePath.value
          : this.relativePath,
      sha256: data.sha256.present ? data.sha256.value : this.sha256,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AttachmentRow(')
          ..write('uuid: $uuid, ')
          ..write('ownerId: $ownerId, ')
          ..write('syncSeq: $syncSeq, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('syncScope: $syncScope, ')
          ..write('entryUuid: $entryUuid, ')
          ..write('mimeType: $mimeType, ')
          ..write('relativePath: $relativePath, ')
          ..write('sha256: $sha256')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    uuid,
    ownerId,
    syncSeq,
    updatedAt,
    deletedAt,
    syncScope,
    entryUuid,
    mimeType,
    relativePath,
    sha256,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AttachmentRow &&
          other.uuid == this.uuid &&
          other.ownerId == this.ownerId &&
          other.syncSeq == this.syncSeq &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.syncScope == this.syncScope &&
          other.entryUuid == this.entryUuid &&
          other.mimeType == this.mimeType &&
          other.relativePath == this.relativePath &&
          other.sha256 == this.sha256);
}

class AttachmentsCompanion extends UpdateCompanion<AttachmentRow> {
  final Value<String> uuid;
  final Value<String> ownerId;
  final Value<int> syncSeq;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<String> syncScope;
  final Value<String> entryUuid;
  final Value<String> mimeType;
  final Value<String> relativePath;
  final Value<String> sha256;
  final Value<int> rowid;
  const AttachmentsCompanion({
    this.uuid = const Value.absent(),
    this.ownerId = const Value.absent(),
    this.syncSeq = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.syncScope = const Value.absent(),
    this.entryUuid = const Value.absent(),
    this.mimeType = const Value.absent(),
    this.relativePath = const Value.absent(),
    this.sha256 = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AttachmentsCompanion.insert({
    required String uuid,
    this.ownerId = const Value.absent(),
    this.syncSeq = const Value.absent(),
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    this.syncScope = const Value.absent(),
    required String entryUuid,
    required String mimeType,
    required String relativePath,
    required String sha256,
    this.rowid = const Value.absent(),
  }) : uuid = Value(uuid),
       updatedAt = Value(updatedAt),
       entryUuid = Value(entryUuid),
       mimeType = Value(mimeType),
       relativePath = Value(relativePath),
       sha256 = Value(sha256);
  static Insertable<AttachmentRow> custom({
    Expression<String>? uuid,
    Expression<String>? ownerId,
    Expression<int>? syncSeq,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<String>? syncScope,
    Expression<String>? entryUuid,
    Expression<String>? mimeType,
    Expression<String>? relativePath,
    Expression<String>? sha256,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uuid != null) 'uuid': uuid,
      if (ownerId != null) 'owner_id': ownerId,
      if (syncSeq != null) 'sync_seq': syncSeq,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (syncScope != null) 'sync_scope': syncScope,
      if (entryUuid != null) 'entry_uuid': entryUuid,
      if (mimeType != null) 'mime_type': mimeType,
      if (relativePath != null) 'relative_path': relativePath,
      if (sha256 != null) 'sha256': sha256,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AttachmentsCompanion copyWith({
    Value<String>? uuid,
    Value<String>? ownerId,
    Value<int>? syncSeq,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<String>? syncScope,
    Value<String>? entryUuid,
    Value<String>? mimeType,
    Value<String>? relativePath,
    Value<String>? sha256,
    Value<int>? rowid,
  }) {
    return AttachmentsCompanion(
      uuid: uuid ?? this.uuid,
      ownerId: ownerId ?? this.ownerId,
      syncSeq: syncSeq ?? this.syncSeq,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      syncScope: syncScope ?? this.syncScope,
      entryUuid: entryUuid ?? this.entryUuid,
      mimeType: mimeType ?? this.mimeType,
      relativePath: relativePath ?? this.relativePath,
      sha256: sha256 ?? this.sha256,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uuid.present) {
      map['uuid'] = Variable<String>(uuid.value);
    }
    if (ownerId.present) {
      map['owner_id'] = Variable<String>(ownerId.value);
    }
    if (syncSeq.present) {
      map['sync_seq'] = Variable<int>(syncSeq.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (syncScope.present) {
      map['sync_scope'] = Variable<String>(syncScope.value);
    }
    if (entryUuid.present) {
      map['entry_uuid'] = Variable<String>(entryUuid.value);
    }
    if (mimeType.present) {
      map['mime_type'] = Variable<String>(mimeType.value);
    }
    if (relativePath.present) {
      map['relative_path'] = Variable<String>(relativePath.value);
    }
    if (sha256.present) {
      map['sha256'] = Variable<String>(sha256.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AttachmentsCompanion(')
          ..write('uuid: $uuid, ')
          ..write('ownerId: $ownerId, ')
          ..write('syncSeq: $syncSeq, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('syncScope: $syncScope, ')
          ..write('entryUuid: $entryUuid, ')
          ..write('mimeType: $mimeType, ')
          ..write('relativePath: $relativePath, ')
          ..write('sha256: $sha256, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SchedulesTable extends Schedules
    with TableInfo<$SchedulesTable, ScheduleRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SchedulesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uuidMeta = const VerificationMeta('uuid');
  @override
  late final GeneratedColumn<String> uuid = GeneratedColumn<String>(
    'uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ownerIdMeta = const VerificationMeta(
    'ownerId',
  );
  @override
  late final GeneratedColumn<String> ownerId = GeneratedColumn<String>(
    'owner_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('local'),
  );
  static const VerificationMeta _syncSeqMeta = const VerificationMeta(
    'syncSeq',
  );
  @override
  late final GeneratedColumn<int> syncSeq = GeneratedColumn<int>(
    'sync_seq',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _syncScopeMeta = const VerificationMeta(
    'syncScope',
  );
  @override
  late final GeneratedColumn<String> syncScope = GeneratedColumn<String>(
    'sync_scope',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('cloud_private'),
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _timingModeMeta = const VerificationMeta(
    'timingMode',
  );
  @override
  late final GeneratedColumn<String> timingMode = GeneratedColumn<String>(
    'timing_mode',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('static'),
  );
  static const VerificationMeta _cadenceUuidMeta = const VerificationMeta(
    'cadenceUuid',
  );
  @override
  late final GeneratedColumn<String> cadenceUuid = GeneratedColumn<String>(
    'cadence_uuid',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES schedule_cadences (uuid) ON DELETE RESTRICT',
    ),
  );
  static const VerificationMeta _providerUuidMeta = const VerificationMeta(
    'providerUuid',
  );
  @override
  late final GeneratedColumn<String> providerUuid = GeneratedColumn<String>(
    'provider_uuid',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES providers (uuid) ON DELETE RESTRICT',
    ),
  );
  static const VerificationMeta _merchantUuidMeta = const VerificationMeta(
    'merchantUuid',
  );
  @override
  late final GeneratedColumn<String> merchantUuid = GeneratedColumn<String>(
    'merchant_uuid',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES merchants (uuid) ON DELETE SET NULL',
    ),
  );
  static const VerificationMeta _accountUuidMeta = const VerificationMeta(
    'accountUuid',
  );
  @override
  late final GeneratedColumn<String> accountUuid = GeneratedColumn<String>(
    'account_uuid',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES accounts (uuid) ON DELETE SET NULL',
    ),
  );
  static const VerificationMeta _nextRunDateMeta = const VerificationMeta(
    'nextRunDate',
  );
  @override
  late final GeneratedColumn<String> nextRunDate = GeneratedColumn<String>(
    'next_run_date',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _remainingCyclesMeta = const VerificationMeta(
    'remainingCycles',
  );
  @override
  late final GeneratedColumn<int> remainingCycles = GeneratedColumn<int>(
    'remaining_cycles',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _templateJsonMeta = const VerificationMeta(
    'templateJson',
  );
  @override
  late final GeneratedColumn<String> templateJson = GeneratedColumn<String>(
    'template_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _activeMeta = const VerificationMeta('active');
  @override
  late final GeneratedColumn<bool> active = GeneratedColumn<bool>(
    'active',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("active" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  @override
  List<GeneratedColumn> get $columns => [
    uuid,
    ownerId,
    syncSeq,
    updatedAt,
    deletedAt,
    syncScope,
    name,
    kind,
    timingMode,
    cadenceUuid,
    providerUuid,
    merchantUuid,
    accountUuid,
    nextRunDate,
    remainingCycles,
    templateJson,
    active,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'schedules';
  @override
  VerificationContext validateIntegrity(
    Insertable<ScheduleRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uuid')) {
      context.handle(
        _uuidMeta,
        uuid.isAcceptableOrUnknown(data['uuid']!, _uuidMeta),
      );
    } else if (isInserting) {
      context.missing(_uuidMeta);
    }
    if (data.containsKey('owner_id')) {
      context.handle(
        _ownerIdMeta,
        ownerId.isAcceptableOrUnknown(data['owner_id']!, _ownerIdMeta),
      );
    }
    if (data.containsKey('sync_seq')) {
      context.handle(
        _syncSeqMeta,
        syncSeq.isAcceptableOrUnknown(data['sync_seq']!, _syncSeqMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('sync_scope')) {
      context.handle(
        _syncScopeMeta,
        syncScope.isAcceptableOrUnknown(data['sync_scope']!, _syncScopeMeta),
      );
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('timing_mode')) {
      context.handle(
        _timingModeMeta,
        timingMode.isAcceptableOrUnknown(data['timing_mode']!, _timingModeMeta),
      );
    }
    if (data.containsKey('cadence_uuid')) {
      context.handle(
        _cadenceUuidMeta,
        cadenceUuid.isAcceptableOrUnknown(
          data['cadence_uuid']!,
          _cadenceUuidMeta,
        ),
      );
    }
    if (data.containsKey('provider_uuid')) {
      context.handle(
        _providerUuidMeta,
        providerUuid.isAcceptableOrUnknown(
          data['provider_uuid']!,
          _providerUuidMeta,
        ),
      );
    }
    if (data.containsKey('merchant_uuid')) {
      context.handle(
        _merchantUuidMeta,
        merchantUuid.isAcceptableOrUnknown(
          data['merchant_uuid']!,
          _merchantUuidMeta,
        ),
      );
    }
    if (data.containsKey('account_uuid')) {
      context.handle(
        _accountUuidMeta,
        accountUuid.isAcceptableOrUnknown(
          data['account_uuid']!,
          _accountUuidMeta,
        ),
      );
    }
    if (data.containsKey('next_run_date')) {
      context.handle(
        _nextRunDateMeta,
        nextRunDate.isAcceptableOrUnknown(
          data['next_run_date']!,
          _nextRunDateMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_nextRunDateMeta);
    }
    if (data.containsKey('remaining_cycles')) {
      context.handle(
        _remainingCyclesMeta,
        remainingCycles.isAcceptableOrUnknown(
          data['remaining_cycles']!,
          _remainingCyclesMeta,
        ),
      );
    }
    if (data.containsKey('template_json')) {
      context.handle(
        _templateJsonMeta,
        templateJson.isAcceptableOrUnknown(
          data['template_json']!,
          _templateJsonMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_templateJsonMeta);
    }
    if (data.containsKey('active')) {
      context.handle(
        _activeMeta,
        active.isAcceptableOrUnknown(data['active']!, _activeMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uuid};
  @override
  ScheduleRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ScheduleRow(
      uuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uuid'],
      )!,
      ownerId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}owner_id'],
      )!,
      syncSeq: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sync_seq'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      syncScope: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sync_scope'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      timingMode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}timing_mode'],
      )!,
      cadenceUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cadence_uuid'],
      ),
      providerUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}provider_uuid'],
      ),
      merchantUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}merchant_uuid'],
      ),
      accountUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}account_uuid'],
      ),
      nextRunDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}next_run_date'],
      )!,
      remainingCycles: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}remaining_cycles'],
      ),
      templateJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}template_json'],
      )!,
      active: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}active'],
      )!,
    );
  }

  @override
  $SchedulesTable createAlias(String alias) {
    return $SchedulesTable(attachedDatabase, alias);
  }
}

class ScheduleRow extends DataClass implements Insertable<ScheduleRow> {
  /// Client-generated UUIDv7 primary key (never AUTOINCREMENT).
  final String uuid;

  /// Single-user placeholder; re-keyed on future cloud sign-in.
  final String ownerId;

  /// Monotonic server cursor watermark.
  final int syncSeq;

  /// Last modification timestamp in epoch milliseconds.
  final int updatedAt;

  /// Soft-delete tombstone in epoch milliseconds (`null` = live row).
  final int? deletedAt;

  /// `'local_only'` | `'cloud_private'`.
  final String syncScope;
  final String name;
  final String kind;
  final String timingMode;
  final String? cadenceUuid;
  final String? providerUuid;
  final String? merchantUuid;
  final String? accountUuid;
  final String nextRunDate;
  final int? remainingCycles;
  final String templateJson;
  final bool active;
  const ScheduleRow({
    required this.uuid,
    required this.ownerId,
    required this.syncSeq,
    required this.updatedAt,
    this.deletedAt,
    required this.syncScope,
    required this.name,
    required this.kind,
    required this.timingMode,
    this.cadenceUuid,
    this.providerUuid,
    this.merchantUuid,
    this.accountUuid,
    required this.nextRunDate,
    this.remainingCycles,
    required this.templateJson,
    required this.active,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uuid'] = Variable<String>(uuid);
    map['owner_id'] = Variable<String>(ownerId);
    map['sync_seq'] = Variable<int>(syncSeq);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['sync_scope'] = Variable<String>(syncScope);
    map['name'] = Variable<String>(name);
    map['kind'] = Variable<String>(kind);
    map['timing_mode'] = Variable<String>(timingMode);
    if (!nullToAbsent || cadenceUuid != null) {
      map['cadence_uuid'] = Variable<String>(cadenceUuid);
    }
    if (!nullToAbsent || providerUuid != null) {
      map['provider_uuid'] = Variable<String>(providerUuid);
    }
    if (!nullToAbsent || merchantUuid != null) {
      map['merchant_uuid'] = Variable<String>(merchantUuid);
    }
    if (!nullToAbsent || accountUuid != null) {
      map['account_uuid'] = Variable<String>(accountUuid);
    }
    map['next_run_date'] = Variable<String>(nextRunDate);
    if (!nullToAbsent || remainingCycles != null) {
      map['remaining_cycles'] = Variable<int>(remainingCycles);
    }
    map['template_json'] = Variable<String>(templateJson);
    map['active'] = Variable<bool>(active);
    return map;
  }

  SchedulesCompanion toCompanion(bool nullToAbsent) {
    return SchedulesCompanion(
      uuid: Value(uuid),
      ownerId: Value(ownerId),
      syncSeq: Value(syncSeq),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      syncScope: Value(syncScope),
      name: Value(name),
      kind: Value(kind),
      timingMode: Value(timingMode),
      cadenceUuid: cadenceUuid == null && nullToAbsent
          ? const Value.absent()
          : Value(cadenceUuid),
      providerUuid: providerUuid == null && nullToAbsent
          ? const Value.absent()
          : Value(providerUuid),
      merchantUuid: merchantUuid == null && nullToAbsent
          ? const Value.absent()
          : Value(merchantUuid),
      accountUuid: accountUuid == null && nullToAbsent
          ? const Value.absent()
          : Value(accountUuid),
      nextRunDate: Value(nextRunDate),
      remainingCycles: remainingCycles == null && nullToAbsent
          ? const Value.absent()
          : Value(remainingCycles),
      templateJson: Value(templateJson),
      active: Value(active),
    );
  }

  factory ScheduleRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ScheduleRow(
      uuid: serializer.fromJson<String>(json['uuid']),
      ownerId: serializer.fromJson<String>(json['ownerId']),
      syncSeq: serializer.fromJson<int>(json['syncSeq']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      deletedAt: serializer.fromJson<int?>(json['deletedAt']),
      syncScope: serializer.fromJson<String>(json['syncScope']),
      name: serializer.fromJson<String>(json['name']),
      kind: serializer.fromJson<String>(json['kind']),
      timingMode: serializer.fromJson<String>(json['timingMode']),
      cadenceUuid: serializer.fromJson<String?>(json['cadenceUuid']),
      providerUuid: serializer.fromJson<String?>(json['providerUuid']),
      merchantUuid: serializer.fromJson<String?>(json['merchantUuid']),
      accountUuid: serializer.fromJson<String?>(json['accountUuid']),
      nextRunDate: serializer.fromJson<String>(json['nextRunDate']),
      remainingCycles: serializer.fromJson<int?>(json['remainingCycles']),
      templateJson: serializer.fromJson<String>(json['templateJson']),
      active: serializer.fromJson<bool>(json['active']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uuid': serializer.toJson<String>(uuid),
      'ownerId': serializer.toJson<String>(ownerId),
      'syncSeq': serializer.toJson<int>(syncSeq),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'deletedAt': serializer.toJson<int?>(deletedAt),
      'syncScope': serializer.toJson<String>(syncScope),
      'name': serializer.toJson<String>(name),
      'kind': serializer.toJson<String>(kind),
      'timingMode': serializer.toJson<String>(timingMode),
      'cadenceUuid': serializer.toJson<String?>(cadenceUuid),
      'providerUuid': serializer.toJson<String?>(providerUuid),
      'merchantUuid': serializer.toJson<String?>(merchantUuid),
      'accountUuid': serializer.toJson<String?>(accountUuid),
      'nextRunDate': serializer.toJson<String>(nextRunDate),
      'remainingCycles': serializer.toJson<int?>(remainingCycles),
      'templateJson': serializer.toJson<String>(templateJson),
      'active': serializer.toJson<bool>(active),
    };
  }

  ScheduleRow copyWith({
    String? uuid,
    String? ownerId,
    int? syncSeq,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    String? syncScope,
    String? name,
    String? kind,
    String? timingMode,
    Value<String?> cadenceUuid = const Value.absent(),
    Value<String?> providerUuid = const Value.absent(),
    Value<String?> merchantUuid = const Value.absent(),
    Value<String?> accountUuid = const Value.absent(),
    String? nextRunDate,
    Value<int?> remainingCycles = const Value.absent(),
    String? templateJson,
    bool? active,
  }) => ScheduleRow(
    uuid: uuid ?? this.uuid,
    ownerId: ownerId ?? this.ownerId,
    syncSeq: syncSeq ?? this.syncSeq,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    syncScope: syncScope ?? this.syncScope,
    name: name ?? this.name,
    kind: kind ?? this.kind,
    timingMode: timingMode ?? this.timingMode,
    cadenceUuid: cadenceUuid.present ? cadenceUuid.value : this.cadenceUuid,
    providerUuid: providerUuid.present ? providerUuid.value : this.providerUuid,
    merchantUuid: merchantUuid.present ? merchantUuid.value : this.merchantUuid,
    accountUuid: accountUuid.present ? accountUuid.value : this.accountUuid,
    nextRunDate: nextRunDate ?? this.nextRunDate,
    remainingCycles: remainingCycles.present
        ? remainingCycles.value
        : this.remainingCycles,
    templateJson: templateJson ?? this.templateJson,
    active: active ?? this.active,
  );
  ScheduleRow copyWithCompanion(SchedulesCompanion data) {
    return ScheduleRow(
      uuid: data.uuid.present ? data.uuid.value : this.uuid,
      ownerId: data.ownerId.present ? data.ownerId.value : this.ownerId,
      syncSeq: data.syncSeq.present ? data.syncSeq.value : this.syncSeq,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      syncScope: data.syncScope.present ? data.syncScope.value : this.syncScope,
      name: data.name.present ? data.name.value : this.name,
      kind: data.kind.present ? data.kind.value : this.kind,
      timingMode: data.timingMode.present
          ? data.timingMode.value
          : this.timingMode,
      cadenceUuid: data.cadenceUuid.present
          ? data.cadenceUuid.value
          : this.cadenceUuid,
      providerUuid: data.providerUuid.present
          ? data.providerUuid.value
          : this.providerUuid,
      merchantUuid: data.merchantUuid.present
          ? data.merchantUuid.value
          : this.merchantUuid,
      accountUuid: data.accountUuid.present
          ? data.accountUuid.value
          : this.accountUuid,
      nextRunDate: data.nextRunDate.present
          ? data.nextRunDate.value
          : this.nextRunDate,
      remainingCycles: data.remainingCycles.present
          ? data.remainingCycles.value
          : this.remainingCycles,
      templateJson: data.templateJson.present
          ? data.templateJson.value
          : this.templateJson,
      active: data.active.present ? data.active.value : this.active,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ScheduleRow(')
          ..write('uuid: $uuid, ')
          ..write('ownerId: $ownerId, ')
          ..write('syncSeq: $syncSeq, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('syncScope: $syncScope, ')
          ..write('name: $name, ')
          ..write('kind: $kind, ')
          ..write('timingMode: $timingMode, ')
          ..write('cadenceUuid: $cadenceUuid, ')
          ..write('providerUuid: $providerUuid, ')
          ..write('merchantUuid: $merchantUuid, ')
          ..write('accountUuid: $accountUuid, ')
          ..write('nextRunDate: $nextRunDate, ')
          ..write('remainingCycles: $remainingCycles, ')
          ..write('templateJson: $templateJson, ')
          ..write('active: $active')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    uuid,
    ownerId,
    syncSeq,
    updatedAt,
    deletedAt,
    syncScope,
    name,
    kind,
    timingMode,
    cadenceUuid,
    providerUuid,
    merchantUuid,
    accountUuid,
    nextRunDate,
    remainingCycles,
    templateJson,
    active,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ScheduleRow &&
          other.uuid == this.uuid &&
          other.ownerId == this.ownerId &&
          other.syncSeq == this.syncSeq &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.syncScope == this.syncScope &&
          other.name == this.name &&
          other.kind == this.kind &&
          other.timingMode == this.timingMode &&
          other.cadenceUuid == this.cadenceUuid &&
          other.providerUuid == this.providerUuid &&
          other.merchantUuid == this.merchantUuid &&
          other.accountUuid == this.accountUuid &&
          other.nextRunDate == this.nextRunDate &&
          other.remainingCycles == this.remainingCycles &&
          other.templateJson == this.templateJson &&
          other.active == this.active);
}

class SchedulesCompanion extends UpdateCompanion<ScheduleRow> {
  final Value<String> uuid;
  final Value<String> ownerId;
  final Value<int> syncSeq;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<String> syncScope;
  final Value<String> name;
  final Value<String> kind;
  final Value<String> timingMode;
  final Value<String?> cadenceUuid;
  final Value<String?> providerUuid;
  final Value<String?> merchantUuid;
  final Value<String?> accountUuid;
  final Value<String> nextRunDate;
  final Value<int?> remainingCycles;
  final Value<String> templateJson;
  final Value<bool> active;
  final Value<int> rowid;
  const SchedulesCompanion({
    this.uuid = const Value.absent(),
    this.ownerId = const Value.absent(),
    this.syncSeq = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.syncScope = const Value.absent(),
    this.name = const Value.absent(),
    this.kind = const Value.absent(),
    this.timingMode = const Value.absent(),
    this.cadenceUuid = const Value.absent(),
    this.providerUuid = const Value.absent(),
    this.merchantUuid = const Value.absent(),
    this.accountUuid = const Value.absent(),
    this.nextRunDate = const Value.absent(),
    this.remainingCycles = const Value.absent(),
    this.templateJson = const Value.absent(),
    this.active = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SchedulesCompanion.insert({
    required String uuid,
    this.ownerId = const Value.absent(),
    this.syncSeq = const Value.absent(),
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    this.syncScope = const Value.absent(),
    required String name,
    required String kind,
    this.timingMode = const Value.absent(),
    this.cadenceUuid = const Value.absent(),
    this.providerUuid = const Value.absent(),
    this.merchantUuid = const Value.absent(),
    this.accountUuid = const Value.absent(),
    required String nextRunDate,
    this.remainingCycles = const Value.absent(),
    required String templateJson,
    this.active = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : uuid = Value(uuid),
       updatedAt = Value(updatedAt),
       name = Value(name),
       kind = Value(kind),
       nextRunDate = Value(nextRunDate),
       templateJson = Value(templateJson);
  static Insertable<ScheduleRow> custom({
    Expression<String>? uuid,
    Expression<String>? ownerId,
    Expression<int>? syncSeq,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<String>? syncScope,
    Expression<String>? name,
    Expression<String>? kind,
    Expression<String>? timingMode,
    Expression<String>? cadenceUuid,
    Expression<String>? providerUuid,
    Expression<String>? merchantUuid,
    Expression<String>? accountUuid,
    Expression<String>? nextRunDate,
    Expression<int>? remainingCycles,
    Expression<String>? templateJson,
    Expression<bool>? active,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uuid != null) 'uuid': uuid,
      if (ownerId != null) 'owner_id': ownerId,
      if (syncSeq != null) 'sync_seq': syncSeq,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (syncScope != null) 'sync_scope': syncScope,
      if (name != null) 'name': name,
      if (kind != null) 'kind': kind,
      if (timingMode != null) 'timing_mode': timingMode,
      if (cadenceUuid != null) 'cadence_uuid': cadenceUuid,
      if (providerUuid != null) 'provider_uuid': providerUuid,
      if (merchantUuid != null) 'merchant_uuid': merchantUuid,
      if (accountUuid != null) 'account_uuid': accountUuid,
      if (nextRunDate != null) 'next_run_date': nextRunDate,
      if (remainingCycles != null) 'remaining_cycles': remainingCycles,
      if (templateJson != null) 'template_json': templateJson,
      if (active != null) 'active': active,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SchedulesCompanion copyWith({
    Value<String>? uuid,
    Value<String>? ownerId,
    Value<int>? syncSeq,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<String>? syncScope,
    Value<String>? name,
    Value<String>? kind,
    Value<String>? timingMode,
    Value<String?>? cadenceUuid,
    Value<String?>? providerUuid,
    Value<String?>? merchantUuid,
    Value<String?>? accountUuid,
    Value<String>? nextRunDate,
    Value<int?>? remainingCycles,
    Value<String>? templateJson,
    Value<bool>? active,
    Value<int>? rowid,
  }) {
    return SchedulesCompanion(
      uuid: uuid ?? this.uuid,
      ownerId: ownerId ?? this.ownerId,
      syncSeq: syncSeq ?? this.syncSeq,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      syncScope: syncScope ?? this.syncScope,
      name: name ?? this.name,
      kind: kind ?? this.kind,
      timingMode: timingMode ?? this.timingMode,
      cadenceUuid: cadenceUuid ?? this.cadenceUuid,
      providerUuid: providerUuid ?? this.providerUuid,
      merchantUuid: merchantUuid ?? this.merchantUuid,
      accountUuid: accountUuid ?? this.accountUuid,
      nextRunDate: nextRunDate ?? this.nextRunDate,
      remainingCycles: remainingCycles ?? this.remainingCycles,
      templateJson: templateJson ?? this.templateJson,
      active: active ?? this.active,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uuid.present) {
      map['uuid'] = Variable<String>(uuid.value);
    }
    if (ownerId.present) {
      map['owner_id'] = Variable<String>(ownerId.value);
    }
    if (syncSeq.present) {
      map['sync_seq'] = Variable<int>(syncSeq.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (syncScope.present) {
      map['sync_scope'] = Variable<String>(syncScope.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (timingMode.present) {
      map['timing_mode'] = Variable<String>(timingMode.value);
    }
    if (cadenceUuid.present) {
      map['cadence_uuid'] = Variable<String>(cadenceUuid.value);
    }
    if (providerUuid.present) {
      map['provider_uuid'] = Variable<String>(providerUuid.value);
    }
    if (merchantUuid.present) {
      map['merchant_uuid'] = Variable<String>(merchantUuid.value);
    }
    if (accountUuid.present) {
      map['account_uuid'] = Variable<String>(accountUuid.value);
    }
    if (nextRunDate.present) {
      map['next_run_date'] = Variable<String>(nextRunDate.value);
    }
    if (remainingCycles.present) {
      map['remaining_cycles'] = Variable<int>(remainingCycles.value);
    }
    if (templateJson.present) {
      map['template_json'] = Variable<String>(templateJson.value);
    }
    if (active.present) {
      map['active'] = Variable<bool>(active.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SchedulesCompanion(')
          ..write('uuid: $uuid, ')
          ..write('ownerId: $ownerId, ')
          ..write('syncSeq: $syncSeq, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('syncScope: $syncScope, ')
          ..write('name: $name, ')
          ..write('kind: $kind, ')
          ..write('timingMode: $timingMode, ')
          ..write('cadenceUuid: $cadenceUuid, ')
          ..write('providerUuid: $providerUuid, ')
          ..write('merchantUuid: $merchantUuid, ')
          ..write('accountUuid: $accountUuid, ')
          ..write('nextRunDate: $nextRunDate, ')
          ..write('remainingCycles: $remainingCycles, ')
          ..write('templateJson: $templateJson, ')
          ..write('active: $active, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ScheduleOccurrencesTable extends ScheduleOccurrences
    with TableInfo<$ScheduleOccurrencesTable, ScheduleOccurrenceRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ScheduleOccurrencesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uuidMeta = const VerificationMeta('uuid');
  @override
  late final GeneratedColumn<String> uuid = GeneratedColumn<String>(
    'uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ownerIdMeta = const VerificationMeta(
    'ownerId',
  );
  @override
  late final GeneratedColumn<String> ownerId = GeneratedColumn<String>(
    'owner_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('local'),
  );
  static const VerificationMeta _syncSeqMeta = const VerificationMeta(
    'syncSeq',
  );
  @override
  late final GeneratedColumn<int> syncSeq = GeneratedColumn<int>(
    'sync_seq',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _syncScopeMeta = const VerificationMeta(
    'syncScope',
  );
  @override
  late final GeneratedColumn<String> syncScope = GeneratedColumn<String>(
    'sync_scope',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('cloud_private'),
  );
  static const VerificationMeta _scheduleUuidMeta = const VerificationMeta(
    'scheduleUuid',
  );
  @override
  late final GeneratedColumn<String> scheduleUuid = GeneratedColumn<String>(
    'schedule_uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES schedules (uuid) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _sequenceMeta = const VerificationMeta(
    'sequence',
  );
  @override
  late final GeneratedColumn<int> sequence = GeneratedColumn<int>(
    'sequence',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  static const VerificationMeta _dueDateMeta = const VerificationMeta(
    'dueDate',
  );
  @override
  late final GeneratedColumn<String> dueDate = GeneratedColumn<String>(
    'due_date',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _amountMinorMeta = const VerificationMeta(
    'amountMinor',
  );
  @override
  late final GeneratedColumn<int> amountMinor = GeneratedColumn<int>(
    'amount_minor',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _currencyCodeMeta = const VerificationMeta(
    'currencyCode',
  );
  @override
  late final GeneratedColumn<String> currencyCode = GeneratedColumn<String>(
    'currency_code',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES currencies (code) ON DELETE RESTRICT',
    ),
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('unpaid'),
  );
  static const VerificationMeta _paidDateMeta = const VerificationMeta(
    'paidDate',
  );
  @override
  late final GeneratedColumn<String> paidDate = GeneratedColumn<String>(
    'paid_date',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _linkedEntryUuidMeta = const VerificationMeta(
    'linkedEntryUuid',
  );
  @override
  late final GeneratedColumn<String> linkedEntryUuid = GeneratedColumn<String>(
    'linked_entry_uuid',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES entries (uuid) ON DELETE SET NULL',
    ),
  );
  static const VerificationMeta _memoMeta = const VerificationMeta('memo');
  @override
  late final GeneratedColumn<String> memo = GeneratedColumn<String>(
    'memo',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    uuid,
    ownerId,
    syncSeq,
    updatedAt,
    deletedAt,
    syncScope,
    scheduleUuid,
    sequence,
    dueDate,
    amountMinor,
    currencyCode,
    status,
    paidDate,
    linkedEntryUuid,
    memo,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'schedule_occurrences';
  @override
  VerificationContext validateIntegrity(
    Insertable<ScheduleOccurrenceRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uuid')) {
      context.handle(
        _uuidMeta,
        uuid.isAcceptableOrUnknown(data['uuid']!, _uuidMeta),
      );
    } else if (isInserting) {
      context.missing(_uuidMeta);
    }
    if (data.containsKey('owner_id')) {
      context.handle(
        _ownerIdMeta,
        ownerId.isAcceptableOrUnknown(data['owner_id']!, _ownerIdMeta),
      );
    }
    if (data.containsKey('sync_seq')) {
      context.handle(
        _syncSeqMeta,
        syncSeq.isAcceptableOrUnknown(data['sync_seq']!, _syncSeqMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('sync_scope')) {
      context.handle(
        _syncScopeMeta,
        syncScope.isAcceptableOrUnknown(data['sync_scope']!, _syncScopeMeta),
      );
    }
    if (data.containsKey('schedule_uuid')) {
      context.handle(
        _scheduleUuidMeta,
        scheduleUuid.isAcceptableOrUnknown(
          data['schedule_uuid']!,
          _scheduleUuidMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_scheduleUuidMeta);
    }
    if (data.containsKey('sequence')) {
      context.handle(
        _sequenceMeta,
        sequence.isAcceptableOrUnknown(data['sequence']!, _sequenceMeta),
      );
    }
    if (data.containsKey('due_date')) {
      context.handle(
        _dueDateMeta,
        dueDate.isAcceptableOrUnknown(data['due_date']!, _dueDateMeta),
      );
    } else if (isInserting) {
      context.missing(_dueDateMeta);
    }
    if (data.containsKey('amount_minor')) {
      context.handle(
        _amountMinorMeta,
        amountMinor.isAcceptableOrUnknown(
          data['amount_minor']!,
          _amountMinorMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_amountMinorMeta);
    }
    if (data.containsKey('currency_code')) {
      context.handle(
        _currencyCodeMeta,
        currencyCode.isAcceptableOrUnknown(
          data['currency_code']!,
          _currencyCodeMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_currencyCodeMeta);
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    }
    if (data.containsKey('paid_date')) {
      context.handle(
        _paidDateMeta,
        paidDate.isAcceptableOrUnknown(data['paid_date']!, _paidDateMeta),
      );
    }
    if (data.containsKey('linked_entry_uuid')) {
      context.handle(
        _linkedEntryUuidMeta,
        linkedEntryUuid.isAcceptableOrUnknown(
          data['linked_entry_uuid']!,
          _linkedEntryUuidMeta,
        ),
      );
    }
    if (data.containsKey('memo')) {
      context.handle(
        _memoMeta,
        memo.isAcceptableOrUnknown(data['memo']!, _memoMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uuid};
  @override
  ScheduleOccurrenceRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ScheduleOccurrenceRow(
      uuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uuid'],
      )!,
      ownerId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}owner_id'],
      )!,
      syncSeq: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sync_seq'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      syncScope: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sync_scope'],
      )!,
      scheduleUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}schedule_uuid'],
      )!,
      sequence: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sequence'],
      )!,
      dueDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}due_date'],
      )!,
      amountMinor: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}amount_minor'],
      )!,
      currencyCode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}currency_code'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      paidDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}paid_date'],
      ),
      linkedEntryUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}linked_entry_uuid'],
      ),
      memo: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}memo'],
      ),
    );
  }

  @override
  $ScheduleOccurrencesTable createAlias(String alias) {
    return $ScheduleOccurrencesTable(attachedDatabase, alias);
  }
}

class ScheduleOccurrenceRow extends DataClass
    implements Insertable<ScheduleOccurrenceRow> {
  /// Client-generated UUIDv7 primary key (never AUTOINCREMENT).
  final String uuid;

  /// Single-user placeholder; re-keyed on future cloud sign-in.
  final String ownerId;

  /// Monotonic server cursor watermark.
  final int syncSeq;

  /// Last modification timestamp in epoch milliseconds.
  final int updatedAt;

  /// Soft-delete tombstone in epoch milliseconds (`null` = live row).
  final int? deletedAt;

  /// `'local_only'` | `'cloud_private'`.
  final String syncScope;
  final String scheduleUuid;
  final int sequence;
  final String dueDate;
  final int amountMinor;
  final String currencyCode;
  final String status;
  final String? paidDate;
  final String? linkedEntryUuid;
  final String? memo;
  const ScheduleOccurrenceRow({
    required this.uuid,
    required this.ownerId,
    required this.syncSeq,
    required this.updatedAt,
    this.deletedAt,
    required this.syncScope,
    required this.scheduleUuid,
    required this.sequence,
    required this.dueDate,
    required this.amountMinor,
    required this.currencyCode,
    required this.status,
    this.paidDate,
    this.linkedEntryUuid,
    this.memo,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uuid'] = Variable<String>(uuid);
    map['owner_id'] = Variable<String>(ownerId);
    map['sync_seq'] = Variable<int>(syncSeq);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['sync_scope'] = Variable<String>(syncScope);
    map['schedule_uuid'] = Variable<String>(scheduleUuid);
    map['sequence'] = Variable<int>(sequence);
    map['due_date'] = Variable<String>(dueDate);
    map['amount_minor'] = Variable<int>(amountMinor);
    map['currency_code'] = Variable<String>(currencyCode);
    map['status'] = Variable<String>(status);
    if (!nullToAbsent || paidDate != null) {
      map['paid_date'] = Variable<String>(paidDate);
    }
    if (!nullToAbsent || linkedEntryUuid != null) {
      map['linked_entry_uuid'] = Variable<String>(linkedEntryUuid);
    }
    if (!nullToAbsent || memo != null) {
      map['memo'] = Variable<String>(memo);
    }
    return map;
  }

  ScheduleOccurrencesCompanion toCompanion(bool nullToAbsent) {
    return ScheduleOccurrencesCompanion(
      uuid: Value(uuid),
      ownerId: Value(ownerId),
      syncSeq: Value(syncSeq),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      syncScope: Value(syncScope),
      scheduleUuid: Value(scheduleUuid),
      sequence: Value(sequence),
      dueDate: Value(dueDate),
      amountMinor: Value(amountMinor),
      currencyCode: Value(currencyCode),
      status: Value(status),
      paidDate: paidDate == null && nullToAbsent
          ? const Value.absent()
          : Value(paidDate),
      linkedEntryUuid: linkedEntryUuid == null && nullToAbsent
          ? const Value.absent()
          : Value(linkedEntryUuid),
      memo: memo == null && nullToAbsent ? const Value.absent() : Value(memo),
    );
  }

  factory ScheduleOccurrenceRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ScheduleOccurrenceRow(
      uuid: serializer.fromJson<String>(json['uuid']),
      ownerId: serializer.fromJson<String>(json['ownerId']),
      syncSeq: serializer.fromJson<int>(json['syncSeq']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      deletedAt: serializer.fromJson<int?>(json['deletedAt']),
      syncScope: serializer.fromJson<String>(json['syncScope']),
      scheduleUuid: serializer.fromJson<String>(json['scheduleUuid']),
      sequence: serializer.fromJson<int>(json['sequence']),
      dueDate: serializer.fromJson<String>(json['dueDate']),
      amountMinor: serializer.fromJson<int>(json['amountMinor']),
      currencyCode: serializer.fromJson<String>(json['currencyCode']),
      status: serializer.fromJson<String>(json['status']),
      paidDate: serializer.fromJson<String?>(json['paidDate']),
      linkedEntryUuid: serializer.fromJson<String?>(json['linkedEntryUuid']),
      memo: serializer.fromJson<String?>(json['memo']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uuid': serializer.toJson<String>(uuid),
      'ownerId': serializer.toJson<String>(ownerId),
      'syncSeq': serializer.toJson<int>(syncSeq),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'deletedAt': serializer.toJson<int?>(deletedAt),
      'syncScope': serializer.toJson<String>(syncScope),
      'scheduleUuid': serializer.toJson<String>(scheduleUuid),
      'sequence': serializer.toJson<int>(sequence),
      'dueDate': serializer.toJson<String>(dueDate),
      'amountMinor': serializer.toJson<int>(amountMinor),
      'currencyCode': serializer.toJson<String>(currencyCode),
      'status': serializer.toJson<String>(status),
      'paidDate': serializer.toJson<String?>(paidDate),
      'linkedEntryUuid': serializer.toJson<String?>(linkedEntryUuid),
      'memo': serializer.toJson<String?>(memo),
    };
  }

  ScheduleOccurrenceRow copyWith({
    String? uuid,
    String? ownerId,
    int? syncSeq,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    String? syncScope,
    String? scheduleUuid,
    int? sequence,
    String? dueDate,
    int? amountMinor,
    String? currencyCode,
    String? status,
    Value<String?> paidDate = const Value.absent(),
    Value<String?> linkedEntryUuid = const Value.absent(),
    Value<String?> memo = const Value.absent(),
  }) => ScheduleOccurrenceRow(
    uuid: uuid ?? this.uuid,
    ownerId: ownerId ?? this.ownerId,
    syncSeq: syncSeq ?? this.syncSeq,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    syncScope: syncScope ?? this.syncScope,
    scheduleUuid: scheduleUuid ?? this.scheduleUuid,
    sequence: sequence ?? this.sequence,
    dueDate: dueDate ?? this.dueDate,
    amountMinor: amountMinor ?? this.amountMinor,
    currencyCode: currencyCode ?? this.currencyCode,
    status: status ?? this.status,
    paidDate: paidDate.present ? paidDate.value : this.paidDate,
    linkedEntryUuid: linkedEntryUuid.present
        ? linkedEntryUuid.value
        : this.linkedEntryUuid,
    memo: memo.present ? memo.value : this.memo,
  );
  ScheduleOccurrenceRow copyWithCompanion(ScheduleOccurrencesCompanion data) {
    return ScheduleOccurrenceRow(
      uuid: data.uuid.present ? data.uuid.value : this.uuid,
      ownerId: data.ownerId.present ? data.ownerId.value : this.ownerId,
      syncSeq: data.syncSeq.present ? data.syncSeq.value : this.syncSeq,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      syncScope: data.syncScope.present ? data.syncScope.value : this.syncScope,
      scheduleUuid: data.scheduleUuid.present
          ? data.scheduleUuid.value
          : this.scheduleUuid,
      sequence: data.sequence.present ? data.sequence.value : this.sequence,
      dueDate: data.dueDate.present ? data.dueDate.value : this.dueDate,
      amountMinor: data.amountMinor.present
          ? data.amountMinor.value
          : this.amountMinor,
      currencyCode: data.currencyCode.present
          ? data.currencyCode.value
          : this.currencyCode,
      status: data.status.present ? data.status.value : this.status,
      paidDate: data.paidDate.present ? data.paidDate.value : this.paidDate,
      linkedEntryUuid: data.linkedEntryUuid.present
          ? data.linkedEntryUuid.value
          : this.linkedEntryUuid,
      memo: data.memo.present ? data.memo.value : this.memo,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ScheduleOccurrenceRow(')
          ..write('uuid: $uuid, ')
          ..write('ownerId: $ownerId, ')
          ..write('syncSeq: $syncSeq, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('syncScope: $syncScope, ')
          ..write('scheduleUuid: $scheduleUuid, ')
          ..write('sequence: $sequence, ')
          ..write('dueDate: $dueDate, ')
          ..write('amountMinor: $amountMinor, ')
          ..write('currencyCode: $currencyCode, ')
          ..write('status: $status, ')
          ..write('paidDate: $paidDate, ')
          ..write('linkedEntryUuid: $linkedEntryUuid, ')
          ..write('memo: $memo')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    uuid,
    ownerId,
    syncSeq,
    updatedAt,
    deletedAt,
    syncScope,
    scheduleUuid,
    sequence,
    dueDate,
    amountMinor,
    currencyCode,
    status,
    paidDate,
    linkedEntryUuid,
    memo,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ScheduleOccurrenceRow &&
          other.uuid == this.uuid &&
          other.ownerId == this.ownerId &&
          other.syncSeq == this.syncSeq &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.syncScope == this.syncScope &&
          other.scheduleUuid == this.scheduleUuid &&
          other.sequence == this.sequence &&
          other.dueDate == this.dueDate &&
          other.amountMinor == this.amountMinor &&
          other.currencyCode == this.currencyCode &&
          other.status == this.status &&
          other.paidDate == this.paidDate &&
          other.linkedEntryUuid == this.linkedEntryUuid &&
          other.memo == this.memo);
}

class ScheduleOccurrencesCompanion
    extends UpdateCompanion<ScheduleOccurrenceRow> {
  final Value<String> uuid;
  final Value<String> ownerId;
  final Value<int> syncSeq;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<String> syncScope;
  final Value<String> scheduleUuid;
  final Value<int> sequence;
  final Value<String> dueDate;
  final Value<int> amountMinor;
  final Value<String> currencyCode;
  final Value<String> status;
  final Value<String?> paidDate;
  final Value<String?> linkedEntryUuid;
  final Value<String?> memo;
  final Value<int> rowid;
  const ScheduleOccurrencesCompanion({
    this.uuid = const Value.absent(),
    this.ownerId = const Value.absent(),
    this.syncSeq = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.syncScope = const Value.absent(),
    this.scheduleUuid = const Value.absent(),
    this.sequence = const Value.absent(),
    this.dueDate = const Value.absent(),
    this.amountMinor = const Value.absent(),
    this.currencyCode = const Value.absent(),
    this.status = const Value.absent(),
    this.paidDate = const Value.absent(),
    this.linkedEntryUuid = const Value.absent(),
    this.memo = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ScheduleOccurrencesCompanion.insert({
    required String uuid,
    this.ownerId = const Value.absent(),
    this.syncSeq = const Value.absent(),
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    this.syncScope = const Value.absent(),
    required String scheduleUuid,
    this.sequence = const Value.absent(),
    required String dueDate,
    required int amountMinor,
    required String currencyCode,
    this.status = const Value.absent(),
    this.paidDate = const Value.absent(),
    this.linkedEntryUuid = const Value.absent(),
    this.memo = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : uuid = Value(uuid),
       updatedAt = Value(updatedAt),
       scheduleUuid = Value(scheduleUuid),
       dueDate = Value(dueDate),
       amountMinor = Value(amountMinor),
       currencyCode = Value(currencyCode);
  static Insertable<ScheduleOccurrenceRow> custom({
    Expression<String>? uuid,
    Expression<String>? ownerId,
    Expression<int>? syncSeq,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<String>? syncScope,
    Expression<String>? scheduleUuid,
    Expression<int>? sequence,
    Expression<String>? dueDate,
    Expression<int>? amountMinor,
    Expression<String>? currencyCode,
    Expression<String>? status,
    Expression<String>? paidDate,
    Expression<String>? linkedEntryUuid,
    Expression<String>? memo,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uuid != null) 'uuid': uuid,
      if (ownerId != null) 'owner_id': ownerId,
      if (syncSeq != null) 'sync_seq': syncSeq,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (syncScope != null) 'sync_scope': syncScope,
      if (scheduleUuid != null) 'schedule_uuid': scheduleUuid,
      if (sequence != null) 'sequence': sequence,
      if (dueDate != null) 'due_date': dueDate,
      if (amountMinor != null) 'amount_minor': amountMinor,
      if (currencyCode != null) 'currency_code': currencyCode,
      if (status != null) 'status': status,
      if (paidDate != null) 'paid_date': paidDate,
      if (linkedEntryUuid != null) 'linked_entry_uuid': linkedEntryUuid,
      if (memo != null) 'memo': memo,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ScheduleOccurrencesCompanion copyWith({
    Value<String>? uuid,
    Value<String>? ownerId,
    Value<int>? syncSeq,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<String>? syncScope,
    Value<String>? scheduleUuid,
    Value<int>? sequence,
    Value<String>? dueDate,
    Value<int>? amountMinor,
    Value<String>? currencyCode,
    Value<String>? status,
    Value<String?>? paidDate,
    Value<String?>? linkedEntryUuid,
    Value<String?>? memo,
    Value<int>? rowid,
  }) {
    return ScheduleOccurrencesCompanion(
      uuid: uuid ?? this.uuid,
      ownerId: ownerId ?? this.ownerId,
      syncSeq: syncSeq ?? this.syncSeq,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      syncScope: syncScope ?? this.syncScope,
      scheduleUuid: scheduleUuid ?? this.scheduleUuid,
      sequence: sequence ?? this.sequence,
      dueDate: dueDate ?? this.dueDate,
      amountMinor: amountMinor ?? this.amountMinor,
      currencyCode: currencyCode ?? this.currencyCode,
      status: status ?? this.status,
      paidDate: paidDate ?? this.paidDate,
      linkedEntryUuid: linkedEntryUuid ?? this.linkedEntryUuid,
      memo: memo ?? this.memo,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uuid.present) {
      map['uuid'] = Variable<String>(uuid.value);
    }
    if (ownerId.present) {
      map['owner_id'] = Variable<String>(ownerId.value);
    }
    if (syncSeq.present) {
      map['sync_seq'] = Variable<int>(syncSeq.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (syncScope.present) {
      map['sync_scope'] = Variable<String>(syncScope.value);
    }
    if (scheduleUuid.present) {
      map['schedule_uuid'] = Variable<String>(scheduleUuid.value);
    }
    if (sequence.present) {
      map['sequence'] = Variable<int>(sequence.value);
    }
    if (dueDate.present) {
      map['due_date'] = Variable<String>(dueDate.value);
    }
    if (amountMinor.present) {
      map['amount_minor'] = Variable<int>(amountMinor.value);
    }
    if (currencyCode.present) {
      map['currency_code'] = Variable<String>(currencyCode.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (paidDate.present) {
      map['paid_date'] = Variable<String>(paidDate.value);
    }
    if (linkedEntryUuid.present) {
      map['linked_entry_uuid'] = Variable<String>(linkedEntryUuid.value);
    }
    if (memo.present) {
      map['memo'] = Variable<String>(memo.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ScheduleOccurrencesCompanion(')
          ..write('uuid: $uuid, ')
          ..write('ownerId: $ownerId, ')
          ..write('syncSeq: $syncSeq, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('syncScope: $syncScope, ')
          ..write('scheduleUuid: $scheduleUuid, ')
          ..write('sequence: $sequence, ')
          ..write('dueDate: $dueDate, ')
          ..write('amountMinor: $amountMinor, ')
          ..write('currencyCode: $currencyCode, ')
          ..write('status: $status, ')
          ..write('paidDate: $paidDate, ')
          ..write('linkedEntryUuid: $linkedEntryUuid, ')
          ..write('memo: $memo, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $StagedEventsTable extends StagedEvents
    with TableInfo<$StagedEventsTable, StagedEventRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $StagedEventsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uuidMeta = const VerificationMeta('uuid');
  @override
  late final GeneratedColumn<String> uuid = GeneratedColumn<String>(
    'uuid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _receivedAtMeta = const VerificationMeta(
    'receivedAt',
  );
  @override
  late final GeneratedColumn<int> receivedAt = GeneratedColumn<int>(
    'received_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _androidPackageMeta = const VerificationMeta(
    'androidPackage',
  );
  @override
  late final GeneratedColumn<String> androidPackage = GeneratedColumn<String>(
    'android_package',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _rawTitleMeta = const VerificationMeta(
    'rawTitle',
  );
  @override
  late final GeneratedColumn<String> rawTitle = GeneratedColumn<String>(
    'raw_title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _rawBodyMeta = const VerificationMeta(
    'rawBody',
  );
  @override
  late final GeneratedColumn<String> rawBody = GeneratedColumn<String>(
    'raw_body',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _parsedAmountMinorMeta = const VerificationMeta(
    'parsedAmountMinor',
  );
  @override
  late final GeneratedColumn<int> parsedAmountMinor = GeneratedColumn<int>(
    'parsed_amount_minor',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _parsedCurrencyMeta = const VerificationMeta(
    'parsedCurrency',
  );
  @override
  late final GeneratedColumn<String> parsedCurrency = GeneratedColumn<String>(
    'parsed_currency',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _resolvedProviderUuidMeta =
      const VerificationMeta('resolvedProviderUuid');
  @override
  late final GeneratedColumn<String> resolvedProviderUuid =
      GeneratedColumn<String>(
        'resolved_provider_uuid',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _resolvedMerchantUuidMeta =
      const VerificationMeta('resolvedMerchantUuid');
  @override
  late final GeneratedColumn<String> resolvedMerchantUuid =
      GeneratedColumn<String>(
        'resolved_merchant_uuid',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _dedupeHashMeta = const VerificationMeta(
    'dedupeHash',
  );
  @override
  late final GeneratedColumn<String> dedupeHash = GeneratedColumn<String>(
    'dedupe_hash',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _notificationKeyMeta = const VerificationMeta(
    'notificationKey',
  );
  @override
  late final GeneratedColumn<String> notificationKey = GeneratedColumn<String>(
    'notification_key',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('pending'),
  );
  static const VerificationMeta _linkedEntryUuidMeta = const VerificationMeta(
    'linkedEntryUuid',
  );
  @override
  late final GeneratedColumn<String> linkedEntryUuid = GeneratedColumn<String>(
    'linked_entry_uuid',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    uuid,
    receivedAt,
    androidPackage,
    rawTitle,
    rawBody,
    parsedAmountMinor,
    parsedCurrency,
    resolvedProviderUuid,
    resolvedMerchantUuid,
    dedupeHash,
    notificationKey,
    status,
    linkedEntryUuid,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'staged_events';
  @override
  VerificationContext validateIntegrity(
    Insertable<StagedEventRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uuid')) {
      context.handle(
        _uuidMeta,
        uuid.isAcceptableOrUnknown(data['uuid']!, _uuidMeta),
      );
    } else if (isInserting) {
      context.missing(_uuidMeta);
    }
    if (data.containsKey('received_at')) {
      context.handle(
        _receivedAtMeta,
        receivedAt.isAcceptableOrUnknown(data['received_at']!, _receivedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_receivedAtMeta);
    }
    if (data.containsKey('android_package')) {
      context.handle(
        _androidPackageMeta,
        androidPackage.isAcceptableOrUnknown(
          data['android_package']!,
          _androidPackageMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_androidPackageMeta);
    }
    if (data.containsKey('raw_title')) {
      context.handle(
        _rawTitleMeta,
        rawTitle.isAcceptableOrUnknown(data['raw_title']!, _rawTitleMeta),
      );
    } else if (isInserting) {
      context.missing(_rawTitleMeta);
    }
    if (data.containsKey('raw_body')) {
      context.handle(
        _rawBodyMeta,
        rawBody.isAcceptableOrUnknown(data['raw_body']!, _rawBodyMeta),
      );
    } else if (isInserting) {
      context.missing(_rawBodyMeta);
    }
    if (data.containsKey('parsed_amount_minor')) {
      context.handle(
        _parsedAmountMinorMeta,
        parsedAmountMinor.isAcceptableOrUnknown(
          data['parsed_amount_minor']!,
          _parsedAmountMinorMeta,
        ),
      );
    }
    if (data.containsKey('parsed_currency')) {
      context.handle(
        _parsedCurrencyMeta,
        parsedCurrency.isAcceptableOrUnknown(
          data['parsed_currency']!,
          _parsedCurrencyMeta,
        ),
      );
    }
    if (data.containsKey('resolved_provider_uuid')) {
      context.handle(
        _resolvedProviderUuidMeta,
        resolvedProviderUuid.isAcceptableOrUnknown(
          data['resolved_provider_uuid']!,
          _resolvedProviderUuidMeta,
        ),
      );
    }
    if (data.containsKey('resolved_merchant_uuid')) {
      context.handle(
        _resolvedMerchantUuidMeta,
        resolvedMerchantUuid.isAcceptableOrUnknown(
          data['resolved_merchant_uuid']!,
          _resolvedMerchantUuidMeta,
        ),
      );
    }
    if (data.containsKey('dedupe_hash')) {
      context.handle(
        _dedupeHashMeta,
        dedupeHash.isAcceptableOrUnknown(data['dedupe_hash']!, _dedupeHashMeta),
      );
    } else if (isInserting) {
      context.missing(_dedupeHashMeta);
    }
    if (data.containsKey('notification_key')) {
      context.handle(
        _notificationKeyMeta,
        notificationKey.isAcceptableOrUnknown(
          data['notification_key']!,
          _notificationKeyMeta,
        ),
      );
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    }
    if (data.containsKey('linked_entry_uuid')) {
      context.handle(
        _linkedEntryUuidMeta,
        linkedEntryUuid.isAcceptableOrUnknown(
          data['linked_entry_uuid']!,
          _linkedEntryUuidMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uuid};
  @override
  StagedEventRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return StagedEventRow(
      uuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uuid'],
      )!,
      receivedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}received_at'],
      )!,
      androidPackage: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}android_package'],
      )!,
      rawTitle: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}raw_title'],
      )!,
      rawBody: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}raw_body'],
      )!,
      parsedAmountMinor: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}parsed_amount_minor'],
      ),
      parsedCurrency: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}parsed_currency'],
      ),
      resolvedProviderUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}resolved_provider_uuid'],
      ),
      resolvedMerchantUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}resolved_merchant_uuid'],
      ),
      dedupeHash: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}dedupe_hash'],
      )!,
      notificationKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}notification_key'],
      ),
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      linkedEntryUuid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}linked_entry_uuid'],
      ),
    );
  }

  @override
  $StagedEventsTable createAlias(String alias) {
    return $StagedEventsTable(attachedDatabase, alias);
  }
}

class StagedEventRow extends DataClass implements Insertable<StagedEventRow> {
  final String uuid;
  final int receivedAt;
  final String androidPackage;
  final String rawTitle;
  final String rawBody;
  final int? parsedAmountMinor;
  final String? parsedCurrency;
  final String? resolvedProviderUuid;
  final String? resolvedMerchantUuid;
  final String dedupeHash;

  /// Android `StatusBarNotification.key` for idempotent status-bar rescan dedupe.
  final String? notificationKey;
  final String status;
  final String? linkedEntryUuid;
  const StagedEventRow({
    required this.uuid,
    required this.receivedAt,
    required this.androidPackage,
    required this.rawTitle,
    required this.rawBody,
    this.parsedAmountMinor,
    this.parsedCurrency,
    this.resolvedProviderUuid,
    this.resolvedMerchantUuid,
    required this.dedupeHash,
    this.notificationKey,
    required this.status,
    this.linkedEntryUuid,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uuid'] = Variable<String>(uuid);
    map['received_at'] = Variable<int>(receivedAt);
    map['android_package'] = Variable<String>(androidPackage);
    map['raw_title'] = Variable<String>(rawTitle);
    map['raw_body'] = Variable<String>(rawBody);
    if (!nullToAbsent || parsedAmountMinor != null) {
      map['parsed_amount_minor'] = Variable<int>(parsedAmountMinor);
    }
    if (!nullToAbsent || parsedCurrency != null) {
      map['parsed_currency'] = Variable<String>(parsedCurrency);
    }
    if (!nullToAbsent || resolvedProviderUuid != null) {
      map['resolved_provider_uuid'] = Variable<String>(resolvedProviderUuid);
    }
    if (!nullToAbsent || resolvedMerchantUuid != null) {
      map['resolved_merchant_uuid'] = Variable<String>(resolvedMerchantUuid);
    }
    map['dedupe_hash'] = Variable<String>(dedupeHash);
    if (!nullToAbsent || notificationKey != null) {
      map['notification_key'] = Variable<String>(notificationKey);
    }
    map['status'] = Variable<String>(status);
    if (!nullToAbsent || linkedEntryUuid != null) {
      map['linked_entry_uuid'] = Variable<String>(linkedEntryUuid);
    }
    return map;
  }

  StagedEventsCompanion toCompanion(bool nullToAbsent) {
    return StagedEventsCompanion(
      uuid: Value(uuid),
      receivedAt: Value(receivedAt),
      androidPackage: Value(androidPackage),
      rawTitle: Value(rawTitle),
      rawBody: Value(rawBody),
      parsedAmountMinor: parsedAmountMinor == null && nullToAbsent
          ? const Value.absent()
          : Value(parsedAmountMinor),
      parsedCurrency: parsedCurrency == null && nullToAbsent
          ? const Value.absent()
          : Value(parsedCurrency),
      resolvedProviderUuid: resolvedProviderUuid == null && nullToAbsent
          ? const Value.absent()
          : Value(resolvedProviderUuid),
      resolvedMerchantUuid: resolvedMerchantUuid == null && nullToAbsent
          ? const Value.absent()
          : Value(resolvedMerchantUuid),
      dedupeHash: Value(dedupeHash),
      notificationKey: notificationKey == null && nullToAbsent
          ? const Value.absent()
          : Value(notificationKey),
      status: Value(status),
      linkedEntryUuid: linkedEntryUuid == null && nullToAbsent
          ? const Value.absent()
          : Value(linkedEntryUuid),
    );
  }

  factory StagedEventRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return StagedEventRow(
      uuid: serializer.fromJson<String>(json['uuid']),
      receivedAt: serializer.fromJson<int>(json['receivedAt']),
      androidPackage: serializer.fromJson<String>(json['androidPackage']),
      rawTitle: serializer.fromJson<String>(json['rawTitle']),
      rawBody: serializer.fromJson<String>(json['rawBody']),
      parsedAmountMinor: serializer.fromJson<int?>(json['parsedAmountMinor']),
      parsedCurrency: serializer.fromJson<String?>(json['parsedCurrency']),
      resolvedProviderUuid: serializer.fromJson<String?>(
        json['resolvedProviderUuid'],
      ),
      resolvedMerchantUuid: serializer.fromJson<String?>(
        json['resolvedMerchantUuid'],
      ),
      dedupeHash: serializer.fromJson<String>(json['dedupeHash']),
      notificationKey: serializer.fromJson<String?>(json['notificationKey']),
      status: serializer.fromJson<String>(json['status']),
      linkedEntryUuid: serializer.fromJson<String?>(json['linkedEntryUuid']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uuid': serializer.toJson<String>(uuid),
      'receivedAt': serializer.toJson<int>(receivedAt),
      'androidPackage': serializer.toJson<String>(androidPackage),
      'rawTitle': serializer.toJson<String>(rawTitle),
      'rawBody': serializer.toJson<String>(rawBody),
      'parsedAmountMinor': serializer.toJson<int?>(parsedAmountMinor),
      'parsedCurrency': serializer.toJson<String?>(parsedCurrency),
      'resolvedProviderUuid': serializer.toJson<String?>(resolvedProviderUuid),
      'resolvedMerchantUuid': serializer.toJson<String?>(resolvedMerchantUuid),
      'dedupeHash': serializer.toJson<String>(dedupeHash),
      'notificationKey': serializer.toJson<String?>(notificationKey),
      'status': serializer.toJson<String>(status),
      'linkedEntryUuid': serializer.toJson<String?>(linkedEntryUuid),
    };
  }

  StagedEventRow copyWith({
    String? uuid,
    int? receivedAt,
    String? androidPackage,
    String? rawTitle,
    String? rawBody,
    Value<int?> parsedAmountMinor = const Value.absent(),
    Value<String?> parsedCurrency = const Value.absent(),
    Value<String?> resolvedProviderUuid = const Value.absent(),
    Value<String?> resolvedMerchantUuid = const Value.absent(),
    String? dedupeHash,
    Value<String?> notificationKey = const Value.absent(),
    String? status,
    Value<String?> linkedEntryUuid = const Value.absent(),
  }) => StagedEventRow(
    uuid: uuid ?? this.uuid,
    receivedAt: receivedAt ?? this.receivedAt,
    androidPackage: androidPackage ?? this.androidPackage,
    rawTitle: rawTitle ?? this.rawTitle,
    rawBody: rawBody ?? this.rawBody,
    parsedAmountMinor: parsedAmountMinor.present
        ? parsedAmountMinor.value
        : this.parsedAmountMinor,
    parsedCurrency: parsedCurrency.present
        ? parsedCurrency.value
        : this.parsedCurrency,
    resolvedProviderUuid: resolvedProviderUuid.present
        ? resolvedProviderUuid.value
        : this.resolvedProviderUuid,
    resolvedMerchantUuid: resolvedMerchantUuid.present
        ? resolvedMerchantUuid.value
        : this.resolvedMerchantUuid,
    dedupeHash: dedupeHash ?? this.dedupeHash,
    notificationKey: notificationKey.present
        ? notificationKey.value
        : this.notificationKey,
    status: status ?? this.status,
    linkedEntryUuid: linkedEntryUuid.present
        ? linkedEntryUuid.value
        : this.linkedEntryUuid,
  );
  StagedEventRow copyWithCompanion(StagedEventsCompanion data) {
    return StagedEventRow(
      uuid: data.uuid.present ? data.uuid.value : this.uuid,
      receivedAt: data.receivedAt.present
          ? data.receivedAt.value
          : this.receivedAt,
      androidPackage: data.androidPackage.present
          ? data.androidPackage.value
          : this.androidPackage,
      rawTitle: data.rawTitle.present ? data.rawTitle.value : this.rawTitle,
      rawBody: data.rawBody.present ? data.rawBody.value : this.rawBody,
      parsedAmountMinor: data.parsedAmountMinor.present
          ? data.parsedAmountMinor.value
          : this.parsedAmountMinor,
      parsedCurrency: data.parsedCurrency.present
          ? data.parsedCurrency.value
          : this.parsedCurrency,
      resolvedProviderUuid: data.resolvedProviderUuid.present
          ? data.resolvedProviderUuid.value
          : this.resolvedProviderUuid,
      resolvedMerchantUuid: data.resolvedMerchantUuid.present
          ? data.resolvedMerchantUuid.value
          : this.resolvedMerchantUuid,
      dedupeHash: data.dedupeHash.present
          ? data.dedupeHash.value
          : this.dedupeHash,
      notificationKey: data.notificationKey.present
          ? data.notificationKey.value
          : this.notificationKey,
      status: data.status.present ? data.status.value : this.status,
      linkedEntryUuid: data.linkedEntryUuid.present
          ? data.linkedEntryUuid.value
          : this.linkedEntryUuid,
    );
  }

  @override
  String toString() {
    return (StringBuffer('StagedEventRow(')
          ..write('uuid: $uuid, ')
          ..write('receivedAt: $receivedAt, ')
          ..write('androidPackage: $androidPackage, ')
          ..write('rawTitle: $rawTitle, ')
          ..write('rawBody: $rawBody, ')
          ..write('parsedAmountMinor: $parsedAmountMinor, ')
          ..write('parsedCurrency: $parsedCurrency, ')
          ..write('resolvedProviderUuid: $resolvedProviderUuid, ')
          ..write('resolvedMerchantUuid: $resolvedMerchantUuid, ')
          ..write('dedupeHash: $dedupeHash, ')
          ..write('notificationKey: $notificationKey, ')
          ..write('status: $status, ')
          ..write('linkedEntryUuid: $linkedEntryUuid')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    uuid,
    receivedAt,
    androidPackage,
    rawTitle,
    rawBody,
    parsedAmountMinor,
    parsedCurrency,
    resolvedProviderUuid,
    resolvedMerchantUuid,
    dedupeHash,
    notificationKey,
    status,
    linkedEntryUuid,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is StagedEventRow &&
          other.uuid == this.uuid &&
          other.receivedAt == this.receivedAt &&
          other.androidPackage == this.androidPackage &&
          other.rawTitle == this.rawTitle &&
          other.rawBody == this.rawBody &&
          other.parsedAmountMinor == this.parsedAmountMinor &&
          other.parsedCurrency == this.parsedCurrency &&
          other.resolvedProviderUuid == this.resolvedProviderUuid &&
          other.resolvedMerchantUuid == this.resolvedMerchantUuid &&
          other.dedupeHash == this.dedupeHash &&
          other.notificationKey == this.notificationKey &&
          other.status == this.status &&
          other.linkedEntryUuid == this.linkedEntryUuid);
}

class StagedEventsCompanion extends UpdateCompanion<StagedEventRow> {
  final Value<String> uuid;
  final Value<int> receivedAt;
  final Value<String> androidPackage;
  final Value<String> rawTitle;
  final Value<String> rawBody;
  final Value<int?> parsedAmountMinor;
  final Value<String?> parsedCurrency;
  final Value<String?> resolvedProviderUuid;
  final Value<String?> resolvedMerchantUuid;
  final Value<String> dedupeHash;
  final Value<String?> notificationKey;
  final Value<String> status;
  final Value<String?> linkedEntryUuid;
  final Value<int> rowid;
  const StagedEventsCompanion({
    this.uuid = const Value.absent(),
    this.receivedAt = const Value.absent(),
    this.androidPackage = const Value.absent(),
    this.rawTitle = const Value.absent(),
    this.rawBody = const Value.absent(),
    this.parsedAmountMinor = const Value.absent(),
    this.parsedCurrency = const Value.absent(),
    this.resolvedProviderUuid = const Value.absent(),
    this.resolvedMerchantUuid = const Value.absent(),
    this.dedupeHash = const Value.absent(),
    this.notificationKey = const Value.absent(),
    this.status = const Value.absent(),
    this.linkedEntryUuid = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  StagedEventsCompanion.insert({
    required String uuid,
    required int receivedAt,
    required String androidPackage,
    required String rawTitle,
    required String rawBody,
    this.parsedAmountMinor = const Value.absent(),
    this.parsedCurrency = const Value.absent(),
    this.resolvedProviderUuid = const Value.absent(),
    this.resolvedMerchantUuid = const Value.absent(),
    required String dedupeHash,
    this.notificationKey = const Value.absent(),
    this.status = const Value.absent(),
    this.linkedEntryUuid = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : uuid = Value(uuid),
       receivedAt = Value(receivedAt),
       androidPackage = Value(androidPackage),
       rawTitle = Value(rawTitle),
       rawBody = Value(rawBody),
       dedupeHash = Value(dedupeHash);
  static Insertable<StagedEventRow> custom({
    Expression<String>? uuid,
    Expression<int>? receivedAt,
    Expression<String>? androidPackage,
    Expression<String>? rawTitle,
    Expression<String>? rawBody,
    Expression<int>? parsedAmountMinor,
    Expression<String>? parsedCurrency,
    Expression<String>? resolvedProviderUuid,
    Expression<String>? resolvedMerchantUuid,
    Expression<String>? dedupeHash,
    Expression<String>? notificationKey,
    Expression<String>? status,
    Expression<String>? linkedEntryUuid,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uuid != null) 'uuid': uuid,
      if (receivedAt != null) 'received_at': receivedAt,
      if (androidPackage != null) 'android_package': androidPackage,
      if (rawTitle != null) 'raw_title': rawTitle,
      if (rawBody != null) 'raw_body': rawBody,
      if (parsedAmountMinor != null) 'parsed_amount_minor': parsedAmountMinor,
      if (parsedCurrency != null) 'parsed_currency': parsedCurrency,
      if (resolvedProviderUuid != null)
        'resolved_provider_uuid': resolvedProviderUuid,
      if (resolvedMerchantUuid != null)
        'resolved_merchant_uuid': resolvedMerchantUuid,
      if (dedupeHash != null) 'dedupe_hash': dedupeHash,
      if (notificationKey != null) 'notification_key': notificationKey,
      if (status != null) 'status': status,
      if (linkedEntryUuid != null) 'linked_entry_uuid': linkedEntryUuid,
      if (rowid != null) 'rowid': rowid,
    });
  }

  StagedEventsCompanion copyWith({
    Value<String>? uuid,
    Value<int>? receivedAt,
    Value<String>? androidPackage,
    Value<String>? rawTitle,
    Value<String>? rawBody,
    Value<int?>? parsedAmountMinor,
    Value<String?>? parsedCurrency,
    Value<String?>? resolvedProviderUuid,
    Value<String?>? resolvedMerchantUuid,
    Value<String>? dedupeHash,
    Value<String?>? notificationKey,
    Value<String>? status,
    Value<String?>? linkedEntryUuid,
    Value<int>? rowid,
  }) {
    return StagedEventsCompanion(
      uuid: uuid ?? this.uuid,
      receivedAt: receivedAt ?? this.receivedAt,
      androidPackage: androidPackage ?? this.androidPackage,
      rawTitle: rawTitle ?? this.rawTitle,
      rawBody: rawBody ?? this.rawBody,
      parsedAmountMinor: parsedAmountMinor ?? this.parsedAmountMinor,
      parsedCurrency: parsedCurrency ?? this.parsedCurrency,
      resolvedProviderUuid: resolvedProviderUuid ?? this.resolvedProviderUuid,
      resolvedMerchantUuid: resolvedMerchantUuid ?? this.resolvedMerchantUuid,
      dedupeHash: dedupeHash ?? this.dedupeHash,
      notificationKey: notificationKey ?? this.notificationKey,
      status: status ?? this.status,
      linkedEntryUuid: linkedEntryUuid ?? this.linkedEntryUuid,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uuid.present) {
      map['uuid'] = Variable<String>(uuid.value);
    }
    if (receivedAt.present) {
      map['received_at'] = Variable<int>(receivedAt.value);
    }
    if (androidPackage.present) {
      map['android_package'] = Variable<String>(androidPackage.value);
    }
    if (rawTitle.present) {
      map['raw_title'] = Variable<String>(rawTitle.value);
    }
    if (rawBody.present) {
      map['raw_body'] = Variable<String>(rawBody.value);
    }
    if (parsedAmountMinor.present) {
      map['parsed_amount_minor'] = Variable<int>(parsedAmountMinor.value);
    }
    if (parsedCurrency.present) {
      map['parsed_currency'] = Variable<String>(parsedCurrency.value);
    }
    if (resolvedProviderUuid.present) {
      map['resolved_provider_uuid'] = Variable<String>(
        resolvedProviderUuid.value,
      );
    }
    if (resolvedMerchantUuid.present) {
      map['resolved_merchant_uuid'] = Variable<String>(
        resolvedMerchantUuid.value,
      );
    }
    if (dedupeHash.present) {
      map['dedupe_hash'] = Variable<String>(dedupeHash.value);
    }
    if (notificationKey.present) {
      map['notification_key'] = Variable<String>(notificationKey.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (linkedEntryUuid.present) {
      map['linked_entry_uuid'] = Variable<String>(linkedEntryUuid.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('StagedEventsCompanion(')
          ..write('uuid: $uuid, ')
          ..write('receivedAt: $receivedAt, ')
          ..write('androidPackage: $androidPackage, ')
          ..write('rawTitle: $rawTitle, ')
          ..write('rawBody: $rawBody, ')
          ..write('parsedAmountMinor: $parsedAmountMinor, ')
          ..write('parsedCurrency: $parsedCurrency, ')
          ..write('resolvedProviderUuid: $resolvedProviderUuid, ')
          ..write('resolvedMerchantUuid: $resolvedMerchantUuid, ')
          ..write('dedupeHash: $dedupeHash, ')
          ..write('notificationKey: $notificationKey, ')
          ..write('status: $status, ')
          ..write('linkedEntryUuid: $linkedEntryUuid, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $CurrenciesTable currencies = $CurrenciesTable(this);
  late final $AccountGroupsTable accountGroups = $AccountGroupsTable(this);
  late final $ProvidersTable providers = $ProvidersTable(this);
  late final $AccountsTable accounts = $AccountsTable(this);
  late final $LedgerTagsTable ledgerTags = $LedgerTagsTable(this);
  late final $MerchantsTable merchants = $MerchantsTable(this);
  late final $EntriesTable entries = $EntriesTable(this);
  late final $PeopleTable people = $PeopleTable(this);
  late final $PostingsTable postings = $PostingsTable(this);
  late final $PostingTagsTable postingTags = $PostingTagsTable(this);
  late final $ScheduleCadencesTable scheduleCadences = $ScheduleCadencesTable(
    this,
  );
  late final $PersonContactsTable personContacts = $PersonContactsTable(this);
  late final $PersonChannelsTable personChannels = $PersonChannelsTable(this);
  late final $ProviderPackagesTable providerPackages = $ProviderPackagesTable(
    this,
  );
  late final $MerchantAliasesTable merchantAliases = $MerchantAliasesTable(
    this,
  );
  late final $ReconciliationsTable reconciliations = $ReconciliationsTable(
    this,
  );
  late final $ReceiptItemsTable receiptItems = $ReceiptItemsTable(this);
  late final $ReceiptItemAssigneesTable receiptItemAssignees =
      $ReceiptItemAssigneesTable(this);
  late final $AttachmentsTable attachments = $AttachmentsTable(this);
  late final $SchedulesTable schedules = $SchedulesTable(this);
  late final $ScheduleOccurrencesTable scheduleOccurrences =
      $ScheduleOccurrencesTable(this);
  late final $StagedEventsTable stagedEvents = $StagedEventsTable(this);
  late final Index idxCurrenciesActiveDefault = Index(
    'idx_currencies_active_default',
    'CREATE INDEX idx_currencies_active_default ON currencies (active, is_default)',
  );
  late final Index idxAccountGroupsNatureSort = Index(
    'idx_account_groups_nature_sort',
    'CREATE INDEX idx_account_groups_nature_sort ON account_groups (nature, sort_order)',
  );
  late final Index idxAccountsNatureArchivedSort = Index(
    'idx_accounts_nature_archived_sort',
    'CREATE INDEX idx_accounts_nature_archived_sort ON accounts (nature, archived, sort_order)',
  );
  late final Index idxAccountsProvider = Index(
    'idx_accounts_provider',
    'CREATE INDEX idx_accounts_provider ON accounts (provider_uuid)',
  );
  late final Index idxAccountsCode = Index(
    'idx_accounts_code',
    'CREATE INDEX idx_accounts_code ON accounts (code)',
  );
  late final Index idxLedgerTagsScopeActive = Index(
    'idx_ledger_tags_scope_active',
    'CREATE INDEX idx_ledger_tags_scope_active ON ledger_tags (scope, active)',
  );
  late final Index idxScheduleCadencesActive = Index(
    'idx_schedule_cadences_active',
    'CREATE INDEX idx_schedule_cadences_active ON schedule_cadences (active)',
  );
  late final Index idxPeopleSelfArchived = Index(
    'idx_people_self_archived',
    'CREATE INDEX idx_people_self_archived ON people (is_self, archived)',
  );
  late final Index idxPersonContactsPerson = Index(
    'idx_person_contacts_person',
    'CREATE INDEX idx_person_contacts_person ON person_contacts (person_uuid)',
  );
  late final Index idxPersonChannelsPerson = Index(
    'idx_person_channels_person',
    'CREATE INDEX idx_person_channels_person ON person_channels (person_uuid)',
  );
  late final Index idxPersonChannelsSenderAlias = Index(
    'idx_person_channels_sender_alias',
    'CREATE INDEX idx_person_channels_sender_alias ON person_channels (sender_alias)',
  );
  late final Index idxProvidersArchivedName = Index(
    'idx_providers_archived_name',
    'CREATE INDEX idx_providers_archived_name ON providers (archived, name)',
  );
  late final Index idxProviderPackagesActivePriority = Index(
    'idx_provider_packages_active_priority',
    'CREATE INDEX idx_provider_packages_active_priority ON provider_packages (active, priority)',
  );
  late final Index idxMerchantsArchivedName = Index(
    'idx_merchants_archived_name',
    'CREATE INDEX idx_merchants_archived_name ON merchants (archived, name)',
  );
  late final Index idxMerchantAliasesPattern = Index(
    'idx_merchant_aliases_pattern',
    'CREATE INDEX idx_merchant_aliases_pattern ON merchant_aliases (raw_pattern)',
  );
  late final Index idxMerchantAliasesMerchant = Index(
    'idx_merchant_aliases_merchant',
    'CREATE INDEX idx_merchant_aliases_merchant ON merchant_aliases (merchant_uuid)',
  );
  late final Index idxEntriesDateStatus = Index(
    'idx_entries_date_status',
    'CREATE INDEX idx_entries_date_status ON entries (date, status)',
  );
  late final Index idxEntriesKindDate = Index(
    'idx_entries_kind_date',
    'CREATE INDEX idx_entries_kind_date ON entries (kind, date)',
  );
  late final Index idxEntriesExternalRef = Index(
    'idx_entries_external_ref',
    'CREATE INDEX idx_entries_external_ref ON entries (external_ref)',
  );
  late final Index idxPostingsEntry = Index(
    'idx_postings_entry',
    'CREATE INDEX idx_postings_entry ON postings (entry_uuid)',
  );
  late final Index idxPostingsAccountCurrency = Index(
    'idx_postings_account_currency',
    'CREATE INDEX idx_postings_account_currency ON postings (account_uuid, currency_code)',
  );
  late final Index idxPostingsPersonAccount = Index(
    'idx_postings_person_account',
    'CREATE INDEX idx_postings_person_account ON postings (person_uuid, account_uuid)',
  );
  late final Index idxPostingsDueDate = Index(
    'idx_postings_due_date',
    'CREATE INDEX idx_postings_due_date ON postings (due_date)',
  );
  late final Index idxReconciliationsDebit = Index(
    'idx_reconciliations_debit',
    'CREATE INDEX idx_reconciliations_debit ON reconciliations (debit_posting_uuid)',
  );
  late final Index idxReconciliationsCredit = Index(
    'idx_reconciliations_credit',
    'CREATE INDEX idx_reconciliations_credit ON reconciliations (credit_posting_uuid)',
  );
  late final Index idxReceiptItemsEntry = Index(
    'idx_receipt_items_entry',
    'CREATE INDEX idx_receipt_items_entry ON receipt_items (entry_uuid)',
  );
  late final Index idxAttachmentsEntry = Index(
    'idx_attachments_entry',
    'CREATE INDEX idx_attachments_entry ON attachments (entry_uuid)',
  );
  late final Index idxAttachmentsSha256 = Index(
    'idx_attachments_sha256',
    'CREATE INDEX idx_attachments_sha256 ON attachments (sha256)',
  );
  late final Index idxSchedulesActiveNextRun = Index(
    'idx_schedules_active_next_run',
    'CREATE INDEX idx_schedules_active_next_run ON schedules (active, next_run_date)',
  );
  late final Index idxSchedOccScheduleSeq = Index(
    'idx_sched_occ_schedule_seq',
    'CREATE INDEX idx_sched_occ_schedule_seq ON schedule_occurrences (schedule_uuid, sequence)',
  );
  late final Index idxSchedOccDueStatus = Index(
    'idx_sched_occ_due_status',
    'CREATE INDEX idx_sched_occ_due_status ON schedule_occurrences (due_date, status)',
  );
  late final Index idxStagedEventsStatusReceived = Index(
    'idx_staged_events_status_received',
    'CREATE INDEX idx_staged_events_status_received ON staged_events (status, received_at)',
  );
  late final Index idxStagedEventsDedupeHash = Index(
    'idx_staged_events_dedupe_hash',
    'CREATE INDEX idx_staged_events_dedupe_hash ON staged_events (dedupe_hash)',
  );
  late final Index idxStagedEventsNotifKey = Index(
    'idx_staged_events_notif_key',
    'CREATE INDEX idx_staged_events_notif_key ON staged_events (notification_key)',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    currencies,
    accountGroups,
    providers,
    accounts,
    ledgerTags,
    merchants,
    entries,
    people,
    postings,
    postingTags,
    scheduleCadences,
    personContacts,
    personChannels,
    providerPackages,
    merchantAliases,
    reconciliations,
    receiptItems,
    receiptItemAssignees,
    attachments,
    schedules,
    scheduleOccurrences,
    stagedEvents,
    idxCurrenciesActiveDefault,
    idxAccountGroupsNatureSort,
    idxAccountsNatureArchivedSort,
    idxAccountsProvider,
    idxAccountsCode,
    idxLedgerTagsScopeActive,
    idxScheduleCadencesActive,
    idxPeopleSelfArchived,
    idxPersonContactsPerson,
    idxPersonChannelsPerson,
    idxPersonChannelsSenderAlias,
    idxProvidersArchivedName,
    idxProviderPackagesActivePriority,
    idxMerchantsArchivedName,
    idxMerchantAliasesPattern,
    idxMerchantAliasesMerchant,
    idxEntriesDateStatus,
    idxEntriesKindDate,
    idxEntriesExternalRef,
    idxPostingsEntry,
    idxPostingsAccountCurrency,
    idxPostingsPersonAccount,
    idxPostingsDueDate,
    idxReconciliationsDebit,
    idxReconciliationsCredit,
    idxReceiptItemsEntry,
    idxAttachmentsEntry,
    idxAttachmentsSha256,
    idxSchedulesActiveNextRun,
    idxSchedOccScheduleSeq,
    idxSchedOccDueStatus,
    idxStagedEventsStatusReceived,
    idxStagedEventsDedupeHash,
    idxStagedEventsNotifKey,
  ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules([
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'accounts',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('accounts', kind: UpdateKind.update)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'merchants',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('merchants', kind: UpdateKind.update)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'accounts',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('merchants', kind: UpdateKind.update)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'ledger_tags',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('merchants', kind: UpdateKind.update)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'merchants',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('entries', kind: UpdateKind.update)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'entries',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('entries', kind: UpdateKind.update)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'entries',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('postings', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'postings',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('posting_tags', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'ledger_tags',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('posting_tags', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'people',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('person_contacts', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'people',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('person_channels', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'providers',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('provider_packages', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'merchants',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('merchant_aliases', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'accounts',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('merchant_aliases', kind: UpdateKind.update)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'entries',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('receipt_items', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'receipt_items',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('receipt_item_assignees', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'entries',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('attachments', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'merchants',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('schedules', kind: UpdateKind.update)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'accounts',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('schedules', kind: UpdateKind.update)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'schedules',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('schedule_occurrences', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'entries',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('schedule_occurrences', kind: UpdateKind.update)],
    ),
  ]);
}

typedef $$CurrenciesTableCreateCompanionBuilder = CurrenciesCompanion Function({
  required String uuid,
  Value<String> ownerId,
  Value<int> syncSeq,
  required int updatedAt,
  Value<int?> deletedAt,
  Value<String> syncScope,
  required String code,
  required String symbol,
  Value<int> minorUnitFactor,
  Value<bool> isDefault,
  Value<bool> active,
  Value<int> rowid,
});
typedef $$CurrenciesTableUpdateCompanionBuilder = CurrenciesCompanion Function({
  Value<String> uuid,
  Value<String> ownerId,
  Value<int> syncSeq,
  Value<int> updatedAt,
  Value<int?> deletedAt,
  Value<String> syncScope,
  Value<String> code,
  Value<String> symbol,
  Value<int> minorUnitFactor,
  Value<bool> isDefault,
  Value<bool> active,
  Value<int> rowid,
});

final class $$CurrenciesTableReferences
    extends BaseReferences<_$AppDatabase, $CurrenciesTable, CurrencyRow> {
  $$CurrenciesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$AccountsTable, List<AccountRow>>
  _accountsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.accounts,
    aliasName: 'currencies__code__accounts__currency_code',
  );

  $$AccountsTableProcessedTableManager get accountsRefs {
    final manager = $$AccountsTableTableManager($_db, $_db.accounts).filter(
      (f) => f.currencyCode.code.sqlEquals($_itemColumn<String>('code')!),
    );

    final cache = $_typedResult.readTableOrNull(_accountsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$PostingsTable, List<PostingRow>>
  _postingsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.postings,
    aliasName: 'currencies__code__postings__currency_code',
  );

  $$PostingsTableProcessedTableManager get postingsRefs {
    final manager = $$PostingsTableTableManager($_db, $_db.postings).filter(
      (f) => f.currencyCode.code.sqlEquals($_itemColumn<String>('code')!),
    );

    final cache = $_typedResult.readTableOrNull(_postingsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<
    $ScheduleOccurrencesTable,
    List<ScheduleOccurrenceRow>
  >
  _scheduleOccurrencesRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.scheduleOccurrences,
        aliasName: 'currencies__code__schedule_occurrences__currency_code',
      );

  $$ScheduleOccurrencesTableProcessedTableManager get scheduleOccurrencesRefs {
    final manager =
        $$ScheduleOccurrencesTableTableManager(
          $_db,
          $_db.scheduleOccurrences,
        ).filter(
          (f) => f.currencyCode.code.sqlEquals($_itemColumn<String>('code')!),
        );

    final cache = $_typedResult.readTableOrNull(
      _scheduleOccurrencesRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$CurrenciesTableFilterComposer
    extends Composer<_$AppDatabase, $CurrenciesTable> {
  $$CurrenciesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ownerId => $composableBuilder(
    column: $table.ownerId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get syncSeq => $composableBuilder(
    column: $table.syncSeq,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get syncScope => $composableBuilder(
    column: $table.syncScope,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get code => $composableBuilder(
    column: $table.code,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get symbol => $composableBuilder(
    column: $table.symbol,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get minorUnitFactor => $composableBuilder(
    column: $table.minorUnitFactor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isDefault => $composableBuilder(
    column: $table.isDefault,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get active => $composableBuilder(
    column: $table.active,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> accountsRefs(
    Expression<bool> Function($$AccountsTableFilterComposer f) f,
  ) {
    final $$AccountsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.code,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.currencyCode,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableFilterComposer(
            $db: $db,
            $table: $db.accounts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> postingsRefs(
    Expression<bool> Function($$PostingsTableFilterComposer f) f,
  ) {
    final $$PostingsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.code,
      referencedTable: $db.postings,
      getReferencedColumn: (t) => t.currencyCode,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PostingsTableFilterComposer(
            $db: $db,
            $table: $db.postings,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> scheduleOccurrencesRefs(
    Expression<bool> Function($$ScheduleOccurrencesTableFilterComposer f) f,
  ) {
    final $$ScheduleOccurrencesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.code,
      referencedTable: $db.scheduleOccurrences,
      getReferencedColumn: (t) => t.currencyCode,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ScheduleOccurrencesTableFilterComposer(
            $db: $db,
            $table: $db.scheduleOccurrences,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$CurrenciesTableOrderingComposer
    extends Composer<_$AppDatabase, $CurrenciesTable> {
  $$CurrenciesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ownerId => $composableBuilder(
    column: $table.ownerId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get syncSeq => $composableBuilder(
    column: $table.syncSeq,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get syncScope => $composableBuilder(
    column: $table.syncScope,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get code => $composableBuilder(
    column: $table.code,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get symbol => $composableBuilder(
    column: $table.symbol,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get minorUnitFactor => $composableBuilder(
    column: $table.minorUnitFactor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isDefault => $composableBuilder(
    column: $table.isDefault,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get active => $composableBuilder(
    column: $table.active,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$CurrenciesTableAnnotationComposer
    extends Composer<_$AppDatabase, $CurrenciesTable> {
  $$CurrenciesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uuid =>
      $composableBuilder(column: $table.uuid, builder: (column) => column);

  GeneratedColumn<String> get ownerId =>
      $composableBuilder(column: $table.ownerId, builder: (column) => column);

  GeneratedColumn<int> get syncSeq =>
      $composableBuilder(column: $table.syncSeq, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<String> get syncScope =>
      $composableBuilder(column: $table.syncScope, builder: (column) => column);

  GeneratedColumn<String> get code =>
      $composableBuilder(column: $table.code, builder: (column) => column);

  GeneratedColumn<String> get symbol =>
      $composableBuilder(column: $table.symbol, builder: (column) => column);

  GeneratedColumn<int> get minorUnitFactor => $composableBuilder(
    column: $table.minorUnitFactor,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isDefault =>
      $composableBuilder(column: $table.isDefault, builder: (column) => column);

  GeneratedColumn<bool> get active =>
      $composableBuilder(column: $table.active, builder: (column) => column);

  Expression<T> accountsRefs<T extends Object>(
    Expression<T> Function($$AccountsTableAnnotationComposer a) f,
  ) {
    final $$AccountsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.code,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.currencyCode,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableAnnotationComposer(
            $db: $db,
            $table: $db.accounts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> postingsRefs<T extends Object>(
    Expression<T> Function($$PostingsTableAnnotationComposer a) f,
  ) {
    final $$PostingsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.code,
      referencedTable: $db.postings,
      getReferencedColumn: (t) => t.currencyCode,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PostingsTableAnnotationComposer(
            $db: $db,
            $table: $db.postings,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> scheduleOccurrencesRefs<T extends Object>(
    Expression<T> Function($$ScheduleOccurrencesTableAnnotationComposer a) f,
  ) {
    final $$ScheduleOccurrencesTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.code,
          referencedTable: $db.scheduleOccurrences,
          getReferencedColumn: (t) => t.currencyCode,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$ScheduleOccurrencesTableAnnotationComposer(
                $db: $db,
                $table: $db.scheduleOccurrences,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }
}

class $$CurrenciesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $CurrenciesTable,
          CurrencyRow,
          $$CurrenciesTableFilterComposer,
          $$CurrenciesTableOrderingComposer,
          $$CurrenciesTableAnnotationComposer,
          $$CurrenciesTableCreateCompanionBuilder,
          $$CurrenciesTableUpdateCompanionBuilder,
          (CurrencyRow, $$CurrenciesTableReferences),
          CurrencyRow,
          PrefetchHooks Function({
            bool accountsRefs,
            bool postingsRefs,
            bool scheduleOccurrencesRefs,
          })
        > {
  $$CurrenciesTableTableManager(_$AppDatabase db, $CurrenciesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CurrenciesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CurrenciesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CurrenciesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> uuid = const Value.absent(),
                Value<String> ownerId = const Value.absent(),
                Value<int> syncSeq = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<String> syncScope = const Value.absent(),
                Value<String> code = const Value.absent(),
                Value<String> symbol = const Value.absent(),
                Value<int> minorUnitFactor = const Value.absent(),
                Value<bool> isDefault = const Value.absent(),
                Value<bool> active = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => CurrenciesCompanion(
                uuid: uuid,
                ownerId: ownerId,
                syncSeq: syncSeq,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                syncScope: syncScope,
                code: code,
                symbol: symbol,
                minorUnitFactor: minorUnitFactor,
                isDefault: isDefault,
                active: active,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String uuid,
                Value<String> ownerId = const Value.absent(),
                Value<int> syncSeq = const Value.absent(),
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                Value<String> syncScope = const Value.absent(),
                required String code,
                required String symbol,
                Value<int> minorUnitFactor = const Value.absent(),
                Value<bool> isDefault = const Value.absent(),
                Value<bool> active = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => CurrenciesCompanion.insert(
                uuid: uuid,
                ownerId: ownerId,
                syncSeq: syncSeq,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                syncScope: syncScope,
                code: code,
                symbol: symbol,
                minorUnitFactor: minorUnitFactor,
                isDefault: isDefault,
                active: active,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CurrenciesTable, CurrencyRow>(table),
                  $$CurrenciesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                accountsRefs = false,
                postingsRefs = false,
                scheduleOccurrencesRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (accountsRefs) db.accounts,
                    if (postingsRefs) db.postings,
                    if (scheduleOccurrencesRefs) db.scheduleOccurrences,
                  ],
                  addJoins: null,
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (accountsRefs)
                        await $_getPrefetchedDataByColumns<
                          CurrencyRow,
                          $CurrenciesTable,
                          AccountRow,
                          $AccountsTable
                        >(
                          currentTable: table,
                          referencedTable: $$CurrenciesTableReferences
                              ._accountsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$CurrenciesTableReferences(
                                db,
                                table,
                                p0,
                              ).accountsRefs,
                          currentColumn: 'code',
                          referencedColumn: 'currency_code',
                          typedResults: items,
                        ),
                      if (postingsRefs)
                        await $_getPrefetchedDataByColumns<
                          CurrencyRow,
                          $CurrenciesTable,
                          PostingRow,
                          $PostingsTable
                        >(
                          currentTable: table,
                          referencedTable: $$CurrenciesTableReferences
                              ._postingsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$CurrenciesTableReferences(
                                db,
                                table,
                                p0,
                              ).postingsRefs,
                          currentColumn: 'code',
                          referencedColumn: 'currency_code',
                          typedResults: items,
                        ),
                      if (scheduleOccurrencesRefs)
                        await $_getPrefetchedDataByColumns<
                          CurrencyRow,
                          $CurrenciesTable,
                          ScheduleOccurrenceRow,
                          $ScheduleOccurrencesTable
                        >(
                          currentTable: table,
                          referencedTable: $$CurrenciesTableReferences
                              ._scheduleOccurrencesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$CurrenciesTableReferences(
                                db,
                                table,
                                p0,
                              ).scheduleOccurrencesRefs,
                          currentColumn: 'code',
                          referencedColumn: 'currency_code',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$CurrenciesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $CurrenciesTable,
      CurrencyRow,
      $$CurrenciesTableFilterComposer,
      $$CurrenciesTableOrderingComposer,
      $$CurrenciesTableAnnotationComposer,
      $$CurrenciesTableCreateCompanionBuilder,
      $$CurrenciesTableUpdateCompanionBuilder,
      (CurrencyRow, $$CurrenciesTableReferences),
      CurrencyRow,
      PrefetchHooks Function({
        bool accountsRefs,
        bool postingsRefs,
        bool scheduleOccurrencesRefs,
      })
    >;
typedef $$AccountGroupsTableCreateCompanionBuilder =
    AccountGroupsCompanion Function({
      required String uuid,
      Value<String> ownerId,
      Value<int> syncSeq,
      required int updatedAt,
      Value<int?> deletedAt,
      Value<String> syncScope,
      required String name,
      required String nature,
      Value<int> sortOrder,
      Value<int> rowid,
    });
typedef $$AccountGroupsTableUpdateCompanionBuilder =
    AccountGroupsCompanion Function({
      Value<String> uuid,
      Value<String> ownerId,
      Value<int> syncSeq,
      Value<int> updatedAt,
      Value<int?> deletedAt,
      Value<String> syncScope,
      Value<String> name,
      Value<String> nature,
      Value<int> sortOrder,
      Value<int> rowid,
    });

final class $$AccountGroupsTableReferences
    extends
        BaseReferences<_$AppDatabase, $AccountGroupsTable, AccountGroupRow> {
  $$AccountGroupsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static MultiTypedResultKey<$AccountsTable, List<AccountRow>>
  _accountsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.accounts,
    aliasName: 'account_groups__uuid__accounts__account_group_uuid',
  );

  $$AccountsTableProcessedTableManager get accountsRefs {
    final manager = $$AccountsTableTableManager($_db, $_db.accounts).filter(
      (f) => f.accountGroupUuid.uuid.sqlEquals($_itemColumn<String>('uuid')!),
    );

    final cache = $_typedResult.readTableOrNull(_accountsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$AccountGroupsTableFilterComposer
    extends Composer<_$AppDatabase, $AccountGroupsTable> {
  $$AccountGroupsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ownerId => $composableBuilder(
    column: $table.ownerId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get syncSeq => $composableBuilder(
    column: $table.syncSeq,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get syncScope => $composableBuilder(
    column: $table.syncScope,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get nature => $composableBuilder(
    column: $table.nature,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> accountsRefs(
    Expression<bool> Function($$AccountsTableFilterComposer f) f,
  ) {
    final $$AccountsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.accountGroupUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableFilterComposer(
            $db: $db,
            $table: $db.accounts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$AccountGroupsTableOrderingComposer
    extends Composer<_$AppDatabase, $AccountGroupsTable> {
  $$AccountGroupsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ownerId => $composableBuilder(
    column: $table.ownerId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get syncSeq => $composableBuilder(
    column: $table.syncSeq,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get syncScope => $composableBuilder(
    column: $table.syncScope,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get nature => $composableBuilder(
    column: $table.nature,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AccountGroupsTableAnnotationComposer
    extends Composer<_$AppDatabase, $AccountGroupsTable> {
  $$AccountGroupsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uuid =>
      $composableBuilder(column: $table.uuid, builder: (column) => column);

  GeneratedColumn<String> get ownerId =>
      $composableBuilder(column: $table.ownerId, builder: (column) => column);

  GeneratedColumn<int> get syncSeq =>
      $composableBuilder(column: $table.syncSeq, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<String> get syncScope =>
      $composableBuilder(column: $table.syncScope, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get nature =>
      $composableBuilder(column: $table.nature, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  Expression<T> accountsRefs<T extends Object>(
    Expression<T> Function($$AccountsTableAnnotationComposer a) f,
  ) {
    final $$AccountsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.accountGroupUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableAnnotationComposer(
            $db: $db,
            $table: $db.accounts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$AccountGroupsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AccountGroupsTable,
          AccountGroupRow,
          $$AccountGroupsTableFilterComposer,
          $$AccountGroupsTableOrderingComposer,
          $$AccountGroupsTableAnnotationComposer,
          $$AccountGroupsTableCreateCompanionBuilder,
          $$AccountGroupsTableUpdateCompanionBuilder,
          (AccountGroupRow, $$AccountGroupsTableReferences),
          AccountGroupRow,
          PrefetchHooks Function({bool accountsRefs})
        > {
  $$AccountGroupsTableTableManager(_$AppDatabase db, $AccountGroupsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AccountGroupsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AccountGroupsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AccountGroupsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> uuid = const Value.absent(),
                Value<String> ownerId = const Value.absent(),
                Value<int> syncSeq = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<String> syncScope = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> nature = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AccountGroupsCompanion(
                uuid: uuid,
                ownerId: ownerId,
                syncSeq: syncSeq,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                syncScope: syncScope,
                name: name,
                nature: nature,
                sortOrder: sortOrder,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String uuid,
                Value<String> ownerId = const Value.absent(),
                Value<int> syncSeq = const Value.absent(),
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                Value<String> syncScope = const Value.absent(),
                required String name,
                required String nature,
                Value<int> sortOrder = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AccountGroupsCompanion.insert(
                uuid: uuid,
                ownerId: ownerId,
                syncSeq: syncSeq,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                syncScope: syncScope,
                name: name,
                nature: nature,
                sortOrder: sortOrder,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AccountGroupsTable, AccountGroupRow>(table),
                  $$AccountGroupsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({accountsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [if (accountsRefs) db.accounts],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (accountsRefs)
                    await $_getPrefetchedDataByColumns<
                      AccountGroupRow,
                      $AccountGroupsTable,
                      AccountRow,
                      $AccountsTable
                    >(
                      currentTable: table,
                      referencedTable: $$AccountGroupsTableReferences
                          ._accountsRefsTable(db),
                      managerFromTypedResult: (p0) =>
                          $$AccountGroupsTableReferences(
                            db,
                            table,
                            p0,
                          ).accountsRefs,
                      currentColumn: 'uuid',
                      referencedColumn: 'account_group_uuid',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$AccountGroupsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AccountGroupsTable,
      AccountGroupRow,
      $$AccountGroupsTableFilterComposer,
      $$AccountGroupsTableOrderingComposer,
      $$AccountGroupsTableAnnotationComposer,
      $$AccountGroupsTableCreateCompanionBuilder,
      $$AccountGroupsTableUpdateCompanionBuilder,
      (AccountGroupRow, $$AccountGroupsTableReferences),
      AccountGroupRow,
      PrefetchHooks Function({bool accountsRefs})
    >;
typedef $$ProvidersTableCreateCompanionBuilder = ProvidersCompanion Function({
  required String uuid,
  Value<String> ownerId,
  Value<int> syncSeq,
  required int updatedAt,
  Value<int?> deletedAt,
  Value<String> syncScope,
  required String name,
  Value<String?> iconKey,
  Value<String?> colorHex,
  Value<bool> archived,
  Value<int> rowid,
});
typedef $$ProvidersTableUpdateCompanionBuilder = ProvidersCompanion Function({
  Value<String> uuid,
  Value<String> ownerId,
  Value<int> syncSeq,
  Value<int> updatedAt,
  Value<int?> deletedAt,
  Value<String> syncScope,
  Value<String> name,
  Value<String?> iconKey,
  Value<String?> colorHex,
  Value<bool> archived,
  Value<int> rowid,
});

final class $$ProvidersTableReferences
    extends BaseReferences<_$AppDatabase, $ProvidersTable, ProviderRow> {
  $$ProvidersTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$AccountsTable, List<AccountRow>>
  _accountsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.accounts,
    aliasName: 'providers__uuid__accounts__provider_uuid',
  );

  $$AccountsTableProcessedTableManager get accountsRefs {
    final manager = $$AccountsTableTableManager($_db, $_db.accounts).filter(
      (f) => f.providerUuid.uuid.sqlEquals($_itemColumn<String>('uuid')!),
    );

    final cache = $_typedResult.readTableOrNull(_accountsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$PersonChannelsTable, List<PersonChannelRow>>
  _personChannelsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.personChannels,
    aliasName: 'providers__uuid__person_channels__provider_uuid',
  );

  $$PersonChannelsTableProcessedTableManager get personChannelsRefs {
    final manager = $$PersonChannelsTableTableManager($_db, $_db.personChannels)
        .filter(
          (f) => f.providerUuid.uuid.sqlEquals($_itemColumn<String>('uuid')!),
        );

    final cache = $_typedResult.readTableOrNull(_personChannelsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$ProviderPackagesTable, List<ProviderPackageRow>>
  _providerPackagesRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.providerPackages,
    aliasName: 'providers__uuid__provider_packages__provider_uuid',
  );

  $$ProviderPackagesTableProcessedTableManager get providerPackagesRefs {
    final manager =
        $$ProviderPackagesTableTableManager($_db, $_db.providerPackages).filter(
          (f) => f.providerUuid.uuid.sqlEquals($_itemColumn<String>('uuid')!),
        );

    final cache = $_typedResult.readTableOrNull(
      _providerPackagesRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$SchedulesTable, List<ScheduleRow>>
  _schedulesRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.schedules,
    aliasName: 'providers__uuid__schedules__provider_uuid',
  );

  $$SchedulesTableProcessedTableManager get schedulesRefs {
    final manager = $$SchedulesTableTableManager($_db, $_db.schedules).filter(
      (f) => f.providerUuid.uuid.sqlEquals($_itemColumn<String>('uuid')!),
    );

    final cache = $_typedResult.readTableOrNull(_schedulesRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$ProvidersTableFilterComposer
    extends Composer<_$AppDatabase, $ProvidersTable> {
  $$ProvidersTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ownerId => $composableBuilder(
    column: $table.ownerId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get syncSeq => $composableBuilder(
    column: $table.syncSeq,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get syncScope => $composableBuilder(
    column: $table.syncScope,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get iconKey => $composableBuilder(
    column: $table.iconKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get colorHex => $composableBuilder(
    column: $table.colorHex,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get archived => $composableBuilder(
    column: $table.archived,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> accountsRefs(
    Expression<bool> Function($$AccountsTableFilterComposer f) f,
  ) {
    final $$AccountsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.providerUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableFilterComposer(
            $db: $db,
            $table: $db.accounts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> personChannelsRefs(
    Expression<bool> Function($$PersonChannelsTableFilterComposer f) f,
  ) {
    final $$PersonChannelsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.personChannels,
      getReferencedColumn: (t) => t.providerUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PersonChannelsTableFilterComposer(
            $db: $db,
            $table: $db.personChannels,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> providerPackagesRefs(
    Expression<bool> Function($$ProviderPackagesTableFilterComposer f) f,
  ) {
    final $$ProviderPackagesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.providerPackages,
      getReferencedColumn: (t) => t.providerUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ProviderPackagesTableFilterComposer(
            $db: $db,
            $table: $db.providerPackages,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> schedulesRefs(
    Expression<bool> Function($$SchedulesTableFilterComposer f) f,
  ) {
    final $$SchedulesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.schedules,
      getReferencedColumn: (t) => t.providerUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SchedulesTableFilterComposer(
            $db: $db,
            $table: $db.schedules,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ProvidersTableOrderingComposer
    extends Composer<_$AppDatabase, $ProvidersTable> {
  $$ProvidersTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ownerId => $composableBuilder(
    column: $table.ownerId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get syncSeq => $composableBuilder(
    column: $table.syncSeq,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get syncScope => $composableBuilder(
    column: $table.syncScope,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get iconKey => $composableBuilder(
    column: $table.iconKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get colorHex => $composableBuilder(
    column: $table.colorHex,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get archived => $composableBuilder(
    column: $table.archived,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ProvidersTableAnnotationComposer
    extends Composer<_$AppDatabase, $ProvidersTable> {
  $$ProvidersTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uuid =>
      $composableBuilder(column: $table.uuid, builder: (column) => column);

  GeneratedColumn<String> get ownerId =>
      $composableBuilder(column: $table.ownerId, builder: (column) => column);

  GeneratedColumn<int> get syncSeq =>
      $composableBuilder(column: $table.syncSeq, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<String> get syncScope =>
      $composableBuilder(column: $table.syncScope, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get iconKey =>
      $composableBuilder(column: $table.iconKey, builder: (column) => column);

  GeneratedColumn<String> get colorHex =>
      $composableBuilder(column: $table.colorHex, builder: (column) => column);

  GeneratedColumn<bool> get archived =>
      $composableBuilder(column: $table.archived, builder: (column) => column);

  Expression<T> accountsRefs<T extends Object>(
    Expression<T> Function($$AccountsTableAnnotationComposer a) f,
  ) {
    final $$AccountsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.providerUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableAnnotationComposer(
            $db: $db,
            $table: $db.accounts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> personChannelsRefs<T extends Object>(
    Expression<T> Function($$PersonChannelsTableAnnotationComposer a) f,
  ) {
    final $$PersonChannelsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.personChannels,
      getReferencedColumn: (t) => t.providerUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PersonChannelsTableAnnotationComposer(
            $db: $db,
            $table: $db.personChannels,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> providerPackagesRefs<T extends Object>(
    Expression<T> Function($$ProviderPackagesTableAnnotationComposer a) f,
  ) {
    final $$ProviderPackagesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.providerPackages,
      getReferencedColumn: (t) => t.providerUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ProviderPackagesTableAnnotationComposer(
            $db: $db,
            $table: $db.providerPackages,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> schedulesRefs<T extends Object>(
    Expression<T> Function($$SchedulesTableAnnotationComposer a) f,
  ) {
    final $$SchedulesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.schedules,
      getReferencedColumn: (t) => t.providerUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SchedulesTableAnnotationComposer(
            $db: $db,
            $table: $db.schedules,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ProvidersTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ProvidersTable,
          ProviderRow,
          $$ProvidersTableFilterComposer,
          $$ProvidersTableOrderingComposer,
          $$ProvidersTableAnnotationComposer,
          $$ProvidersTableCreateCompanionBuilder,
          $$ProvidersTableUpdateCompanionBuilder,
          (ProviderRow, $$ProvidersTableReferences),
          ProviderRow,
          PrefetchHooks Function({
            bool accountsRefs,
            bool personChannelsRefs,
            bool providerPackagesRefs,
            bool schedulesRefs,
          })
        > {
  $$ProvidersTableTableManager(_$AppDatabase db, $ProvidersTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ProvidersTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ProvidersTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ProvidersTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> uuid = const Value.absent(),
                Value<String> ownerId = const Value.absent(),
                Value<int> syncSeq = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<String> syncScope = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String?> iconKey = const Value.absent(),
                Value<String?> colorHex = const Value.absent(),
                Value<bool> archived = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ProvidersCompanion(
                uuid: uuid,
                ownerId: ownerId,
                syncSeq: syncSeq,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                syncScope: syncScope,
                name: name,
                iconKey: iconKey,
                colorHex: colorHex,
                archived: archived,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String uuid,
                Value<String> ownerId = const Value.absent(),
                Value<int> syncSeq = const Value.absent(),
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                Value<String> syncScope = const Value.absent(),
                required String name,
                Value<String?> iconKey = const Value.absent(),
                Value<String?> colorHex = const Value.absent(),
                Value<bool> archived = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ProvidersCompanion.insert(
                uuid: uuid,
                ownerId: ownerId,
                syncSeq: syncSeq,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                syncScope: syncScope,
                name: name,
                iconKey: iconKey,
                colorHex: colorHex,
                archived: archived,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ProvidersTable, ProviderRow>(table),
                  $$ProvidersTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                accountsRefs = false,
                personChannelsRefs = false,
                providerPackagesRefs = false,
                schedulesRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (accountsRefs) db.accounts,
                    if (personChannelsRefs) db.personChannels,
                    if (providerPackagesRefs) db.providerPackages,
                    if (schedulesRefs) db.schedules,
                  ],
                  addJoins: null,
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (accountsRefs)
                        await $_getPrefetchedDataByColumns<
                          ProviderRow,
                          $ProvidersTable,
                          AccountRow,
                          $AccountsTable
                        >(
                          currentTable: table,
                          referencedTable: $$ProvidersTableReferences
                              ._accountsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ProvidersTableReferences(
                                db,
                                table,
                                p0,
                              ).accountsRefs,
                          currentColumn: 'uuid',
                          referencedColumn: 'provider_uuid',
                          typedResults: items,
                        ),
                      if (personChannelsRefs)
                        await $_getPrefetchedDataByColumns<
                          ProviderRow,
                          $ProvidersTable,
                          PersonChannelRow,
                          $PersonChannelsTable
                        >(
                          currentTable: table,
                          referencedTable: $$ProvidersTableReferences
                              ._personChannelsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ProvidersTableReferences(
                                db,
                                table,
                                p0,
                              ).personChannelsRefs,
                          currentColumn: 'uuid',
                          referencedColumn: 'provider_uuid',
                          typedResults: items,
                        ),
                      if (providerPackagesRefs)
                        await $_getPrefetchedDataByColumns<
                          ProviderRow,
                          $ProvidersTable,
                          ProviderPackageRow,
                          $ProviderPackagesTable
                        >(
                          currentTable: table,
                          referencedTable: $$ProvidersTableReferences
                              ._providerPackagesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ProvidersTableReferences(
                                db,
                                table,
                                p0,
                              ).providerPackagesRefs,
                          currentColumn: 'uuid',
                          referencedColumn: 'provider_uuid',
                          typedResults: items,
                        ),
                      if (schedulesRefs)
                        await $_getPrefetchedDataByColumns<
                          ProviderRow,
                          $ProvidersTable,
                          ScheduleRow,
                          $SchedulesTable
                        >(
                          currentTable: table,
                          referencedTable: $$ProvidersTableReferences
                              ._schedulesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ProvidersTableReferences(
                                db,
                                table,
                                p0,
                              ).schedulesRefs,
                          currentColumn: 'uuid',
                          referencedColumn: 'provider_uuid',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$ProvidersTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ProvidersTable,
      ProviderRow,
      $$ProvidersTableFilterComposer,
      $$ProvidersTableOrderingComposer,
      $$ProvidersTableAnnotationComposer,
      $$ProvidersTableCreateCompanionBuilder,
      $$ProvidersTableUpdateCompanionBuilder,
      (ProviderRow, $$ProvidersTableReferences),
      ProviderRow,
      PrefetchHooks Function({
        bool accountsRefs,
        bool personChannelsRefs,
        bool providerPackagesRefs,
        bool schedulesRefs,
      })
    >;
typedef $$AccountsTableCreateCompanionBuilder = AccountsCompanion Function({
  required String uuid,
  Value<String> ownerId,
  Value<int> syncSeq,
  required int updatedAt,
  Value<int?> deletedAt,
  Value<String> syncScope,
  Value<String?> parentUuid,
  Value<String?> providerUuid,
  required String accountGroupUuid,
  required String currencyCode,
  Value<String?> code,
  required String name,
  required String nature,
  Value<String> taxTag,
  Value<int?> creditLimitMinor,
  Value<int?> statementDay,
  Value<int?> dueDay,
  Value<String?> iconKey,
  Value<String?> colorHex,
  Value<String?> lastFourDigits,
  Value<String?> matchKeywordsJson,
  Value<bool> showOnHome,
  Value<int> sortOrder,
  Value<bool> isSystem,
  Value<bool> archived,
  Value<int> rowid,
});
typedef $$AccountsTableUpdateCompanionBuilder = AccountsCompanion Function({
  Value<String> uuid,
  Value<String> ownerId,
  Value<int> syncSeq,
  Value<int> updatedAt,
  Value<int?> deletedAt,
  Value<String> syncScope,
  Value<String?> parentUuid,
  Value<String?> providerUuid,
  Value<String> accountGroupUuid,
  Value<String> currencyCode,
  Value<String?> code,
  Value<String> name,
  Value<String> nature,
  Value<String> taxTag,
  Value<int?> creditLimitMinor,
  Value<int?> statementDay,
  Value<int?> dueDay,
  Value<String?> iconKey,
  Value<String?> colorHex,
  Value<String?> lastFourDigits,
  Value<String?> matchKeywordsJson,
  Value<bool> showOnHome,
  Value<int> sortOrder,
  Value<bool> isSystem,
  Value<bool> archived,
  Value<int> rowid,
});

final class $$AccountsTableReferences
    extends BaseReferences<_$AppDatabase, $AccountsTable, AccountRow> {
  $$AccountsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $AccountsTable _parentUuidTable(_$AppDatabase db) =>
      db.accounts.createAlias('accounts__parent_uuid__accounts__uuid');

  $$AccountsTableProcessedTableManager? get parentUuid {
    final $_column = $_itemColumn<String>('parent_uuid');
    if ($_column == null) return null;
    final manager = $$AccountsTableTableManager(
      $_db,
      $_db.accounts,
    ).filter((f) => f.uuid.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_parentUuidTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $ProvidersTable _providerUuidTable(_$AppDatabase db) =>
      db.providers.createAlias('accounts__provider_uuid__providers__uuid');

  $$ProvidersTableProcessedTableManager? get providerUuid {
    final $_column = $_itemColumn<String>('provider_uuid');
    if ($_column == null) return null;
    final manager = $$ProvidersTableTableManager(
      $_db,
      $_db.providers,
    ).filter((f) => f.uuid.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_providerUuidTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $AccountGroupsTable _accountGroupUuidTable(_$AppDatabase db) => db
      .accountGroups
      .createAlias('accounts__account_group_uuid__account_groups__uuid');

  $$AccountGroupsTableProcessedTableManager get accountGroupUuid {
    final $_column = $_itemColumn<String>('account_group_uuid')!;

    final manager = $$AccountGroupsTableTableManager(
      $_db,
      $_db.accountGroups,
    ).filter((f) => f.uuid.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_accountGroupUuidTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $CurrenciesTable _currencyCodeTable(_$AppDatabase db) =>
      db.currencies.createAlias('accounts__currency_code__currencies__code');

  $$CurrenciesTableProcessedTableManager get currencyCode {
    final $_column = $_itemColumn<String>('currency_code')!;

    final manager = $$CurrenciesTableTableManager(
      $_db,
      $_db.currencies,
    ).filter((f) => f.code.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_currencyCodeTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<$MerchantsTable, List<MerchantRow>>
  _merchantsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.merchants,
    aliasName: 'accounts__uuid__merchants__default_expense_account_uuid',
  );

  $$MerchantsTableProcessedTableManager get merchantsRefs {
    final manager = $$MerchantsTableTableManager($_db, $_db.merchants).filter(
      (f) => f.defaultExpenseAccountUuid.uuid.sqlEquals(
        $_itemColumn<String>('uuid')!,
      ),
    );

    final cache = $_typedResult.readTableOrNull(_merchantsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$PostingsTable, List<PostingRow>>
  _postingsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.postings,
    aliasName: 'accounts__uuid__postings__account_uuid',
  );

  $$PostingsTableProcessedTableManager get postingsRefs {
    final manager = $$PostingsTableTableManager($_db, $_db.postings).filter(
      (f) => f.accountUuid.uuid.sqlEquals($_itemColumn<String>('uuid')!),
    );

    final cache = $_typedResult.readTableOrNull(_postingsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$MerchantAliasesTable, List<MerchantAliasRow>>
  _merchantAliasesRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.merchantAliases,
    aliasName: 'accounts__uuid__merchant_aliases__default_account_uuid',
  );

  $$MerchantAliasesTableProcessedTableManager get merchantAliasesRefs {
    final manager =
        $$MerchantAliasesTableTableManager($_db, $_db.merchantAliases).filter(
          (f) => f.defaultAccountUuid.uuid.sqlEquals(
            $_itemColumn<String>('uuid')!,
          ),
        );

    final cache = $_typedResult.readTableOrNull(
      _merchantAliasesRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$ReceiptItemsTable, List<ReceiptItemRow>>
  _receiptItemsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.receiptItems,
    aliasName: 'accounts__uuid__receipt_items__expense_account_uuid',
  );

  $$ReceiptItemsTableProcessedTableManager get receiptItemsRefs {
    final manager = $$ReceiptItemsTableTableManager($_db, $_db.receiptItems)
        .filter(
          (f) => f.expenseAccountUuid.uuid.sqlEquals(
            $_itemColumn<String>('uuid')!,
          ),
        );

    final cache = $_typedResult.readTableOrNull(_receiptItemsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$SchedulesTable, List<ScheduleRow>>
  _schedulesRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.schedules,
    aliasName: 'accounts__uuid__schedules__account_uuid',
  );

  $$SchedulesTableProcessedTableManager get schedulesRefs {
    final manager = $$SchedulesTableTableManager($_db, $_db.schedules).filter(
      (f) => f.accountUuid.uuid.sqlEquals($_itemColumn<String>('uuid')!),
    );

    final cache = $_typedResult.readTableOrNull(_schedulesRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$AccountsTableFilterComposer
    extends Composer<_$AppDatabase, $AccountsTable> {
  $$AccountsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ownerId => $composableBuilder(
    column: $table.ownerId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get syncSeq => $composableBuilder(
    column: $table.syncSeq,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get syncScope => $composableBuilder(
    column: $table.syncScope,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get code => $composableBuilder(
    column: $table.code,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get nature => $composableBuilder(
    column: $table.nature,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get taxTag => $composableBuilder(
    column: $table.taxTag,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get creditLimitMinor => $composableBuilder(
    column: $table.creditLimitMinor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get statementDay => $composableBuilder(
    column: $table.statementDay,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get dueDay => $composableBuilder(
    column: $table.dueDay,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get iconKey => $composableBuilder(
    column: $table.iconKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get colorHex => $composableBuilder(
    column: $table.colorHex,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastFourDigits => $composableBuilder(
    column: $table.lastFourDigits,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get matchKeywordsJson => $composableBuilder(
    column: $table.matchKeywordsJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get showOnHome => $composableBuilder(
    column: $table.showOnHome,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isSystem => $composableBuilder(
    column: $table.isSystem,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get archived => $composableBuilder(
    column: $table.archived,
    builder: (column) => ColumnFilters(column),
  );

  $$AccountsTableFilterComposer get parentUuid {
    final $$AccountsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.parentUuid,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableFilterComposer(
            $db: $db,
            $table: $db.accounts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$ProvidersTableFilterComposer get providerUuid {
    final $$ProvidersTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.providerUuid,
      referencedTable: $db.providers,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ProvidersTableFilterComposer(
            $db: $db,
            $table: $db.providers,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$AccountGroupsTableFilterComposer get accountGroupUuid {
    final $$AccountGroupsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.accountGroupUuid,
      referencedTable: $db.accountGroups,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountGroupsTableFilterComposer(
            $db: $db,
            $table: $db.accountGroups,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$CurrenciesTableFilterComposer get currencyCode {
    final $$CurrenciesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.currencyCode,
      referencedTable: $db.currencies,
      getReferencedColumn: (t) => t.code,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CurrenciesTableFilterComposer(
            $db: $db,
            $table: $db.currencies,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> merchantsRefs(
    Expression<bool> Function($$MerchantsTableFilterComposer f) f,
  ) {
    final $$MerchantsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.merchants,
      getReferencedColumn: (t) => t.defaultExpenseAccountUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MerchantsTableFilterComposer(
            $db: $db,
            $table: $db.merchants,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> postingsRefs(
    Expression<bool> Function($$PostingsTableFilterComposer f) f,
  ) {
    final $$PostingsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.postings,
      getReferencedColumn: (t) => t.accountUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PostingsTableFilterComposer(
            $db: $db,
            $table: $db.postings,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> merchantAliasesRefs(
    Expression<bool> Function($$MerchantAliasesTableFilterComposer f) f,
  ) {
    final $$MerchantAliasesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.merchantAliases,
      getReferencedColumn: (t) => t.defaultAccountUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MerchantAliasesTableFilterComposer(
            $db: $db,
            $table: $db.merchantAliases,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> receiptItemsRefs(
    Expression<bool> Function($$ReceiptItemsTableFilterComposer f) f,
  ) {
    final $$ReceiptItemsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.receiptItems,
      getReferencedColumn: (t) => t.expenseAccountUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ReceiptItemsTableFilterComposer(
            $db: $db,
            $table: $db.receiptItems,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> schedulesRefs(
    Expression<bool> Function($$SchedulesTableFilterComposer f) f,
  ) {
    final $$SchedulesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.schedules,
      getReferencedColumn: (t) => t.accountUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SchedulesTableFilterComposer(
            $db: $db,
            $table: $db.schedules,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$AccountsTableOrderingComposer
    extends Composer<_$AppDatabase, $AccountsTable> {
  $$AccountsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ownerId => $composableBuilder(
    column: $table.ownerId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get syncSeq => $composableBuilder(
    column: $table.syncSeq,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get syncScope => $composableBuilder(
    column: $table.syncScope,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get code => $composableBuilder(
    column: $table.code,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get nature => $composableBuilder(
    column: $table.nature,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get taxTag => $composableBuilder(
    column: $table.taxTag,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get creditLimitMinor => $composableBuilder(
    column: $table.creditLimitMinor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get statementDay => $composableBuilder(
    column: $table.statementDay,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get dueDay => $composableBuilder(
    column: $table.dueDay,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get iconKey => $composableBuilder(
    column: $table.iconKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get colorHex => $composableBuilder(
    column: $table.colorHex,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastFourDigits => $composableBuilder(
    column: $table.lastFourDigits,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get matchKeywordsJson => $composableBuilder(
    column: $table.matchKeywordsJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get showOnHome => $composableBuilder(
    column: $table.showOnHome,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isSystem => $composableBuilder(
    column: $table.isSystem,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get archived => $composableBuilder(
    column: $table.archived,
    builder: (column) => ColumnOrderings(column),
  );

  $$AccountsTableOrderingComposer get parentUuid {
    final $$AccountsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.parentUuid,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableOrderingComposer(
            $db: $db,
            $table: $db.accounts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$ProvidersTableOrderingComposer get providerUuid {
    final $$ProvidersTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.providerUuid,
      referencedTable: $db.providers,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ProvidersTableOrderingComposer(
            $db: $db,
            $table: $db.providers,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$AccountGroupsTableOrderingComposer get accountGroupUuid {
    final $$AccountGroupsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.accountGroupUuid,
      referencedTable: $db.accountGroups,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountGroupsTableOrderingComposer(
            $db: $db,
            $table: $db.accountGroups,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$CurrenciesTableOrderingComposer get currencyCode {
    final $$CurrenciesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.currencyCode,
      referencedTable: $db.currencies,
      getReferencedColumn: (t) => t.code,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CurrenciesTableOrderingComposer(
            $db: $db,
            $table: $db.currencies,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AccountsTableAnnotationComposer
    extends Composer<_$AppDatabase, $AccountsTable> {
  $$AccountsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uuid =>
      $composableBuilder(column: $table.uuid, builder: (column) => column);

  GeneratedColumn<String> get ownerId =>
      $composableBuilder(column: $table.ownerId, builder: (column) => column);

  GeneratedColumn<int> get syncSeq =>
      $composableBuilder(column: $table.syncSeq, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<String> get syncScope =>
      $composableBuilder(column: $table.syncScope, builder: (column) => column);

  GeneratedColumn<String> get code =>
      $composableBuilder(column: $table.code, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get nature =>
      $composableBuilder(column: $table.nature, builder: (column) => column);

  GeneratedColumn<String> get taxTag =>
      $composableBuilder(column: $table.taxTag, builder: (column) => column);

  GeneratedColumn<int> get creditLimitMinor => $composableBuilder(
    column: $table.creditLimitMinor,
    builder: (column) => column,
  );

  GeneratedColumn<int> get statementDay => $composableBuilder(
    column: $table.statementDay,
    builder: (column) => column,
  );

  GeneratedColumn<int> get dueDay =>
      $composableBuilder(column: $table.dueDay, builder: (column) => column);

  GeneratedColumn<String> get iconKey =>
      $composableBuilder(column: $table.iconKey, builder: (column) => column);

  GeneratedColumn<String> get colorHex =>
      $composableBuilder(column: $table.colorHex, builder: (column) => column);

  GeneratedColumn<String> get lastFourDigits => $composableBuilder(
    column: $table.lastFourDigits,
    builder: (column) => column,
  );

  GeneratedColumn<String> get matchKeywordsJson => $composableBuilder(
    column: $table.matchKeywordsJson,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get showOnHome => $composableBuilder(
    column: $table.showOnHome,
    builder: (column) => column,
  );

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<bool> get isSystem =>
      $composableBuilder(column: $table.isSystem, builder: (column) => column);

  GeneratedColumn<bool> get archived =>
      $composableBuilder(column: $table.archived, builder: (column) => column);

  $$AccountsTableAnnotationComposer get parentUuid {
    final $$AccountsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.parentUuid,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableAnnotationComposer(
            $db: $db,
            $table: $db.accounts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$ProvidersTableAnnotationComposer get providerUuid {
    final $$ProvidersTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.providerUuid,
      referencedTable: $db.providers,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ProvidersTableAnnotationComposer(
            $db: $db,
            $table: $db.providers,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$AccountGroupsTableAnnotationComposer get accountGroupUuid {
    final $$AccountGroupsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.accountGroupUuid,
      referencedTable: $db.accountGroups,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountGroupsTableAnnotationComposer(
            $db: $db,
            $table: $db.accountGroups,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$CurrenciesTableAnnotationComposer get currencyCode {
    final $$CurrenciesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.currencyCode,
      referencedTable: $db.currencies,
      getReferencedColumn: (t) => t.code,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CurrenciesTableAnnotationComposer(
            $db: $db,
            $table: $db.currencies,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> merchantsRefs<T extends Object>(
    Expression<T> Function($$MerchantsTableAnnotationComposer a) f,
  ) {
    final $$MerchantsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.merchants,
      getReferencedColumn: (t) => t.defaultExpenseAccountUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MerchantsTableAnnotationComposer(
            $db: $db,
            $table: $db.merchants,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> postingsRefs<T extends Object>(
    Expression<T> Function($$PostingsTableAnnotationComposer a) f,
  ) {
    final $$PostingsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.postings,
      getReferencedColumn: (t) => t.accountUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PostingsTableAnnotationComposer(
            $db: $db,
            $table: $db.postings,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> merchantAliasesRefs<T extends Object>(
    Expression<T> Function($$MerchantAliasesTableAnnotationComposer a) f,
  ) {
    final $$MerchantAliasesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.merchantAliases,
      getReferencedColumn: (t) => t.defaultAccountUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MerchantAliasesTableAnnotationComposer(
            $db: $db,
            $table: $db.merchantAliases,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> receiptItemsRefs<T extends Object>(
    Expression<T> Function($$ReceiptItemsTableAnnotationComposer a) f,
  ) {
    final $$ReceiptItemsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.receiptItems,
      getReferencedColumn: (t) => t.expenseAccountUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ReceiptItemsTableAnnotationComposer(
            $db: $db,
            $table: $db.receiptItems,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> schedulesRefs<T extends Object>(
    Expression<T> Function($$SchedulesTableAnnotationComposer a) f,
  ) {
    final $$SchedulesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.schedules,
      getReferencedColumn: (t) => t.accountUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SchedulesTableAnnotationComposer(
            $db: $db,
            $table: $db.schedules,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$AccountsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AccountsTable,
          AccountRow,
          $$AccountsTableFilterComposer,
          $$AccountsTableOrderingComposer,
          $$AccountsTableAnnotationComposer,
          $$AccountsTableCreateCompanionBuilder,
          $$AccountsTableUpdateCompanionBuilder,
          (AccountRow, $$AccountsTableReferences),
          AccountRow,
          PrefetchHooks Function({
            bool parentUuid,
            bool providerUuid,
            bool accountGroupUuid,
            bool currencyCode,
            bool merchantsRefs,
            bool postingsRefs,
            bool merchantAliasesRefs,
            bool receiptItemsRefs,
            bool schedulesRefs,
          })
        > {
  $$AccountsTableTableManager(_$AppDatabase db, $AccountsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AccountsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AccountsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AccountsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> uuid = const Value.absent(),
                Value<String> ownerId = const Value.absent(),
                Value<int> syncSeq = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<String> syncScope = const Value.absent(),
                Value<String?> parentUuid = const Value.absent(),
                Value<String?> providerUuid = const Value.absent(),
                Value<String> accountGroupUuid = const Value.absent(),
                Value<String> currencyCode = const Value.absent(),
                Value<String?> code = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> nature = const Value.absent(),
                Value<String> taxTag = const Value.absent(),
                Value<int?> creditLimitMinor = const Value.absent(),
                Value<int?> statementDay = const Value.absent(),
                Value<int?> dueDay = const Value.absent(),
                Value<String?> iconKey = const Value.absent(),
                Value<String?> colorHex = const Value.absent(),
                Value<String?> lastFourDigits = const Value.absent(),
                Value<String?> matchKeywordsJson = const Value.absent(),
                Value<bool> showOnHome = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<bool> isSystem = const Value.absent(),
                Value<bool> archived = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AccountsCompanion(
                uuid: uuid,
                ownerId: ownerId,
                syncSeq: syncSeq,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                syncScope: syncScope,
                parentUuid: parentUuid,
                providerUuid: providerUuid,
                accountGroupUuid: accountGroupUuid,
                currencyCode: currencyCode,
                code: code,
                name: name,
                nature: nature,
                taxTag: taxTag,
                creditLimitMinor: creditLimitMinor,
                statementDay: statementDay,
                dueDay: dueDay,
                iconKey: iconKey,
                colorHex: colorHex,
                lastFourDigits: lastFourDigits,
                matchKeywordsJson: matchKeywordsJson,
                showOnHome: showOnHome,
                sortOrder: sortOrder,
                isSystem: isSystem,
                archived: archived,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String uuid,
                Value<String> ownerId = const Value.absent(),
                Value<int> syncSeq = const Value.absent(),
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                Value<String> syncScope = const Value.absent(),
                Value<String?> parentUuid = const Value.absent(),
                Value<String?> providerUuid = const Value.absent(),
                required String accountGroupUuid,
                required String currencyCode,
                Value<String?> code = const Value.absent(),
                required String name,
                required String nature,
                Value<String> taxTag = const Value.absent(),
                Value<int?> creditLimitMinor = const Value.absent(),
                Value<int?> statementDay = const Value.absent(),
                Value<int?> dueDay = const Value.absent(),
                Value<String?> iconKey = const Value.absent(),
                Value<String?> colorHex = const Value.absent(),
                Value<String?> lastFourDigits = const Value.absent(),
                Value<String?> matchKeywordsJson = const Value.absent(),
                Value<bool> showOnHome = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<bool> isSystem = const Value.absent(),
                Value<bool> archived = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AccountsCompanion.insert(
                uuid: uuid,
                ownerId: ownerId,
                syncSeq: syncSeq,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                syncScope: syncScope,
                parentUuid: parentUuid,
                providerUuid: providerUuid,
                accountGroupUuid: accountGroupUuid,
                currencyCode: currencyCode,
                code: code,
                name: name,
                nature: nature,
                taxTag: taxTag,
                creditLimitMinor: creditLimitMinor,
                statementDay: statementDay,
                dueDay: dueDay,
                iconKey: iconKey,
                colorHex: colorHex,
                lastFourDigits: lastFourDigits,
                matchKeywordsJson: matchKeywordsJson,
                showOnHome: showOnHome,
                sortOrder: sortOrder,
                isSystem: isSystem,
                archived: archived,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AccountsTable, AccountRow>(table),
                  $$AccountsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                parentUuid = false,
                providerUuid = false,
                accountGroupUuid = false,
                currencyCode = false,
                merchantsRefs = false,
                postingsRefs = false,
                merchantAliasesRefs = false,
                receiptItemsRefs = false,
                schedulesRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (merchantsRefs) db.merchants,
                    if (postingsRefs) db.postings,
                    if (merchantAliasesRefs) db.merchantAliases,
                    if (receiptItemsRefs) db.receiptItems,
                    if (schedulesRefs) db.schedules,
                  ],
                  addJoins:
                      <
                        T extends TableManagerState<
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic
                        >
                      >(state) {
                        if (parentUuid) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.parentUuid,
                            referencedTable: $$AccountsTableReferences
                                ._parentUuidTable(db),
                            referencedColumn: $$AccountsTableReferences
                                ._parentUuidTable(db)
                                .uuid,
                          ) as T;
                        }
                        if (providerUuid) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.providerUuid,
                            referencedTable: $$AccountsTableReferences
                                ._providerUuidTable(db),
                            referencedColumn: $$AccountsTableReferences
                                ._providerUuidTable(db)
                                .uuid,
                          ) as T;
                        }
                        if (accountGroupUuid) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.accountGroupUuid,
                            referencedTable: $$AccountsTableReferences
                                ._accountGroupUuidTable(db),
                            referencedColumn: $$AccountsTableReferences
                                ._accountGroupUuidTable(db)
                                .uuid,
                          ) as T;
                        }
                        if (currencyCode) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.currencyCode,
                            referencedTable: $$AccountsTableReferences
                                ._currencyCodeTable(db),
                            referencedColumn: $$AccountsTableReferences
                                ._currencyCodeTable(db)
                                .code,
                          ) as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (merchantsRefs)
                        await $_getPrefetchedDataByColumns<
                          AccountRow,
                          $AccountsTable,
                          MerchantRow,
                          $MerchantsTable
                        >(
                          currentTable: table,
                          referencedTable: $$AccountsTableReferences
                              ._merchantsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$AccountsTableReferences(
                                db,
                                table,
                                p0,
                              ).merchantsRefs,
                          currentColumn: 'uuid',
                          referencedColumn: 'default_expense_account_uuid',
                          typedResults: items,
                        ),
                      if (postingsRefs)
                        await $_getPrefetchedDataByColumns<
                          AccountRow,
                          $AccountsTable,
                          PostingRow,
                          $PostingsTable
                        >(
                          currentTable: table,
                          referencedTable: $$AccountsTableReferences
                              ._postingsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$AccountsTableReferences(
                                db,
                                table,
                                p0,
                              ).postingsRefs,
                          currentColumn: 'uuid',
                          referencedColumn: 'account_uuid',
                          typedResults: items,
                        ),
                      if (merchantAliasesRefs)
                        await $_getPrefetchedDataByColumns<
                          AccountRow,
                          $AccountsTable,
                          MerchantAliasRow,
                          $MerchantAliasesTable
                        >(
                          currentTable: table,
                          referencedTable: $$AccountsTableReferences
                              ._merchantAliasesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$AccountsTableReferences(
                                db,
                                table,
                                p0,
                              ).merchantAliasesRefs,
                          currentColumn: 'uuid',
                          referencedColumn: 'default_account_uuid',
                          typedResults: items,
                        ),
                      if (receiptItemsRefs)
                        await $_getPrefetchedDataByColumns<
                          AccountRow,
                          $AccountsTable,
                          ReceiptItemRow,
                          $ReceiptItemsTable
                        >(
                          currentTable: table,
                          referencedTable: $$AccountsTableReferences
                              ._receiptItemsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$AccountsTableReferences(
                                db,
                                table,
                                p0,
                              ).receiptItemsRefs,
                          currentColumn: 'uuid',
                          referencedColumn: 'expense_account_uuid',
                          typedResults: items,
                        ),
                      if (schedulesRefs)
                        await $_getPrefetchedDataByColumns<
                          AccountRow,
                          $AccountsTable,
                          ScheduleRow,
                          $SchedulesTable
                        >(
                          currentTable: table,
                          referencedTable: $$AccountsTableReferences
                              ._schedulesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$AccountsTableReferences(
                                db,
                                table,
                                p0,
                              ).schedulesRefs,
                          currentColumn: 'uuid',
                          referencedColumn: 'account_uuid',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$AccountsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AccountsTable,
      AccountRow,
      $$AccountsTableFilterComposer,
      $$AccountsTableOrderingComposer,
      $$AccountsTableAnnotationComposer,
      $$AccountsTableCreateCompanionBuilder,
      $$AccountsTableUpdateCompanionBuilder,
      (AccountRow, $$AccountsTableReferences),
      AccountRow,
      PrefetchHooks Function({
        bool parentUuid,
        bool providerUuid,
        bool accountGroupUuid,
        bool currencyCode,
        bool merchantsRefs,
        bool postingsRefs,
        bool merchantAliasesRefs,
        bool receiptItemsRefs,
        bool schedulesRefs,
      })
    >;
typedef $$LedgerTagsTableCreateCompanionBuilder = LedgerTagsCompanion Function({
  required String uuid,
  Value<String> ownerId,
  Value<int> syncSeq,
  required int updatedAt,
  Value<int?> deletedAt,
  Value<String> syncScope,
  required String name,
  Value<String> scope,
  Value<String?> colorHex,
  Value<bool> excludeFromDailyGauge,
  Value<bool> isTaxDeductible,
  Value<bool> active,
  Value<int> rowid,
});
typedef $$LedgerTagsTableUpdateCompanionBuilder = LedgerTagsCompanion Function({
  Value<String> uuid,
  Value<String> ownerId,
  Value<int> syncSeq,
  Value<int> updatedAt,
  Value<int?> deletedAt,
  Value<String> syncScope,
  Value<String> name,
  Value<String> scope,
  Value<String?> colorHex,
  Value<bool> excludeFromDailyGauge,
  Value<bool> isTaxDeductible,
  Value<bool> active,
  Value<int> rowid,
});

final class $$LedgerTagsTableReferences
    extends BaseReferences<_$AppDatabase, $LedgerTagsTable, LedgerTagRow> {
  $$LedgerTagsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$MerchantsTable, List<MerchantRow>>
  _merchantsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.merchants,
    aliasName: 'ledger_tags__uuid__merchants__default_tag_uuid',
  );

  $$MerchantsTableProcessedTableManager get merchantsRefs {
    final manager = $$MerchantsTableTableManager($_db, $_db.merchants).filter(
      (f) => f.defaultTagUuid.uuid.sqlEquals($_itemColumn<String>('uuid')!),
    );

    final cache = $_typedResult.readTableOrNull(_merchantsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$PostingTagsTable, List<PostingTagRow>>
  _postingTagsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.postingTags,
    aliasName: 'ledger_tags__uuid__posting_tags__tag_uuid',
  );

  $$PostingTagsTableProcessedTableManager get postingTagsRefs {
    final manager = $$PostingTagsTableTableManager(
      $_db,
      $_db.postingTags,
    ).filter((f) => f.tagUuid.uuid.sqlEquals($_itemColumn<String>('uuid')!));

    final cache = $_typedResult.readTableOrNull(_postingTagsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$LedgerTagsTableFilterComposer
    extends Composer<_$AppDatabase, $LedgerTagsTable> {
  $$LedgerTagsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ownerId => $composableBuilder(
    column: $table.ownerId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get syncSeq => $composableBuilder(
    column: $table.syncSeq,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get syncScope => $composableBuilder(
    column: $table.syncScope,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get scope => $composableBuilder(
    column: $table.scope,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get colorHex => $composableBuilder(
    column: $table.colorHex,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get excludeFromDailyGauge => $composableBuilder(
    column: $table.excludeFromDailyGauge,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isTaxDeductible => $composableBuilder(
    column: $table.isTaxDeductible,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get active => $composableBuilder(
    column: $table.active,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> merchantsRefs(
    Expression<bool> Function($$MerchantsTableFilterComposer f) f,
  ) {
    final $$MerchantsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.merchants,
      getReferencedColumn: (t) => t.defaultTagUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MerchantsTableFilterComposer(
            $db: $db,
            $table: $db.merchants,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> postingTagsRefs(
    Expression<bool> Function($$PostingTagsTableFilterComposer f) f,
  ) {
    final $$PostingTagsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.postingTags,
      getReferencedColumn: (t) => t.tagUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PostingTagsTableFilterComposer(
            $db: $db,
            $table: $db.postingTags,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$LedgerTagsTableOrderingComposer
    extends Composer<_$AppDatabase, $LedgerTagsTable> {
  $$LedgerTagsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ownerId => $composableBuilder(
    column: $table.ownerId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get syncSeq => $composableBuilder(
    column: $table.syncSeq,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get syncScope => $composableBuilder(
    column: $table.syncScope,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get scope => $composableBuilder(
    column: $table.scope,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get colorHex => $composableBuilder(
    column: $table.colorHex,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get excludeFromDailyGauge => $composableBuilder(
    column: $table.excludeFromDailyGauge,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isTaxDeductible => $composableBuilder(
    column: $table.isTaxDeductible,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get active => $composableBuilder(
    column: $table.active,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LedgerTagsTableAnnotationComposer
    extends Composer<_$AppDatabase, $LedgerTagsTable> {
  $$LedgerTagsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uuid =>
      $composableBuilder(column: $table.uuid, builder: (column) => column);

  GeneratedColumn<String> get ownerId =>
      $composableBuilder(column: $table.ownerId, builder: (column) => column);

  GeneratedColumn<int> get syncSeq =>
      $composableBuilder(column: $table.syncSeq, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<String> get syncScope =>
      $composableBuilder(column: $table.syncScope, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get scope =>
      $composableBuilder(column: $table.scope, builder: (column) => column);

  GeneratedColumn<String> get colorHex =>
      $composableBuilder(column: $table.colorHex, builder: (column) => column);

  GeneratedColumn<bool> get excludeFromDailyGauge => $composableBuilder(
    column: $table.excludeFromDailyGauge,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isTaxDeductible => $composableBuilder(
    column: $table.isTaxDeductible,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get active =>
      $composableBuilder(column: $table.active, builder: (column) => column);

  Expression<T> merchantsRefs<T extends Object>(
    Expression<T> Function($$MerchantsTableAnnotationComposer a) f,
  ) {
    final $$MerchantsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.merchants,
      getReferencedColumn: (t) => t.defaultTagUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MerchantsTableAnnotationComposer(
            $db: $db,
            $table: $db.merchants,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> postingTagsRefs<T extends Object>(
    Expression<T> Function($$PostingTagsTableAnnotationComposer a) f,
  ) {
    final $$PostingTagsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.postingTags,
      getReferencedColumn: (t) => t.tagUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PostingTagsTableAnnotationComposer(
            $db: $db,
            $table: $db.postingTags,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$LedgerTagsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LedgerTagsTable,
          LedgerTagRow,
          $$LedgerTagsTableFilterComposer,
          $$LedgerTagsTableOrderingComposer,
          $$LedgerTagsTableAnnotationComposer,
          $$LedgerTagsTableCreateCompanionBuilder,
          $$LedgerTagsTableUpdateCompanionBuilder,
          (LedgerTagRow, $$LedgerTagsTableReferences),
          LedgerTagRow,
          PrefetchHooks Function({bool merchantsRefs, bool postingTagsRefs})
        > {
  $$LedgerTagsTableTableManager(_$AppDatabase db, $LedgerTagsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LedgerTagsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LedgerTagsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LedgerTagsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> uuid = const Value.absent(),
                Value<String> ownerId = const Value.absent(),
                Value<int> syncSeq = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<String> syncScope = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> scope = const Value.absent(),
                Value<String?> colorHex = const Value.absent(),
                Value<bool> excludeFromDailyGauge = const Value.absent(),
                Value<bool> isTaxDeductible = const Value.absent(),
                Value<bool> active = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LedgerTagsCompanion(
                uuid: uuid,
                ownerId: ownerId,
                syncSeq: syncSeq,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                syncScope: syncScope,
                name: name,
                scope: scope,
                colorHex: colorHex,
                excludeFromDailyGauge: excludeFromDailyGauge,
                isTaxDeductible: isTaxDeductible,
                active: active,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String uuid,
                Value<String> ownerId = const Value.absent(),
                Value<int> syncSeq = const Value.absent(),
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                Value<String> syncScope = const Value.absent(),
                required String name,
                Value<String> scope = const Value.absent(),
                Value<String?> colorHex = const Value.absent(),
                Value<bool> excludeFromDailyGauge = const Value.absent(),
                Value<bool> isTaxDeductible = const Value.absent(),
                Value<bool> active = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LedgerTagsCompanion.insert(
                uuid: uuid,
                ownerId: ownerId,
                syncSeq: syncSeq,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                syncScope: syncScope,
                name: name,
                scope: scope,
                colorHex: colorHex,
                excludeFromDailyGauge: excludeFromDailyGauge,
                isTaxDeductible: isTaxDeductible,
                active: active,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LedgerTagsTable, LedgerTagRow>(table),
                  $$LedgerTagsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({merchantsRefs = false, postingTagsRefs = false}) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (merchantsRefs) db.merchants,
                    if (postingTagsRefs) db.postingTags,
                  ],
                  addJoins: null,
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (merchantsRefs)
                        await $_getPrefetchedDataByColumns<
                          LedgerTagRow,
                          $LedgerTagsTable,
                          MerchantRow,
                          $MerchantsTable
                        >(
                          currentTable: table,
                          referencedTable: $$LedgerTagsTableReferences
                              ._merchantsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$LedgerTagsTableReferences(
                                db,
                                table,
                                p0,
                              ).merchantsRefs,
                          currentColumn: 'uuid',
                          referencedColumn: 'default_tag_uuid',
                          typedResults: items,
                        ),
                      if (postingTagsRefs)
                        await $_getPrefetchedDataByColumns<
                          LedgerTagRow,
                          $LedgerTagsTable,
                          PostingTagRow,
                          $PostingTagsTable
                        >(
                          currentTable: table,
                          referencedTable: $$LedgerTagsTableReferences
                              ._postingTagsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$LedgerTagsTableReferences(
                                db,
                                table,
                                p0,
                              ).postingTagsRefs,
                          currentColumn: 'uuid',
                          referencedColumn: 'tag_uuid',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$LedgerTagsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LedgerTagsTable,
      LedgerTagRow,
      $$LedgerTagsTableFilterComposer,
      $$LedgerTagsTableOrderingComposer,
      $$LedgerTagsTableAnnotationComposer,
      $$LedgerTagsTableCreateCompanionBuilder,
      $$LedgerTagsTableUpdateCompanionBuilder,
      (LedgerTagRow, $$LedgerTagsTableReferences),
      LedgerTagRow,
      PrefetchHooks Function({bool merchantsRefs, bool postingTagsRefs})
    >;
typedef $$MerchantsTableCreateCompanionBuilder = MerchantsCompanion Function({
  required String uuid,
  Value<String> ownerId,
  Value<int> syncSeq,
  required int updatedAt,
  Value<int?> deletedAt,
  Value<String> syncScope,
  Value<String?> parentUuid,
  required String name,
  Value<String?> defaultExpenseAccountUuid,
  Value<String?> defaultTagUuid,
  Value<bool> archived,
  Value<int> rowid,
});
typedef $$MerchantsTableUpdateCompanionBuilder = MerchantsCompanion Function({
  Value<String> uuid,
  Value<String> ownerId,
  Value<int> syncSeq,
  Value<int> updatedAt,
  Value<int?> deletedAt,
  Value<String> syncScope,
  Value<String?> parentUuid,
  Value<String> name,
  Value<String?> defaultExpenseAccountUuid,
  Value<String?> defaultTagUuid,
  Value<bool> archived,
  Value<int> rowid,
});

final class $$MerchantsTableReferences
    extends BaseReferences<_$AppDatabase, $MerchantsTable, MerchantRow> {
  $$MerchantsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $MerchantsTable _parentUuidTable(_$AppDatabase db) =>
      db.merchants.createAlias('merchants__parent_uuid__merchants__uuid');

  $$MerchantsTableProcessedTableManager? get parentUuid {
    final $_column = $_itemColumn<String>('parent_uuid');
    if ($_column == null) return null;
    final manager = $$MerchantsTableTableManager(
      $_db,
      $_db.merchants,
    ).filter((f) => f.uuid.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_parentUuidTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $AccountsTable _defaultExpenseAccountUuidTable(_$AppDatabase db) => db
      .accounts
      .createAlias('merchants__default_expense_account_uuid__accounts__uuid');

  $$AccountsTableProcessedTableManager? get defaultExpenseAccountUuid {
    final $_column = $_itemColumn<String>('default_expense_account_uuid');
    if ($_column == null) return null;
    final manager = $$AccountsTableTableManager(
      $_db,
      $_db.accounts,
    ).filter((f) => f.uuid.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(
      _defaultExpenseAccountUuidTable($_db),
    );
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $LedgerTagsTable _defaultTagUuidTable(_$AppDatabase db) => db
      .ledgerTags
      .createAlias('merchants__default_tag_uuid__ledger_tags__uuid');

  $$LedgerTagsTableProcessedTableManager? get defaultTagUuid {
    final $_column = $_itemColumn<String>('default_tag_uuid');
    if ($_column == null) return null;
    final manager = $$LedgerTagsTableTableManager(
      $_db,
      $_db.ledgerTags,
    ).filter((f) => f.uuid.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_defaultTagUuidTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<$EntriesTable, List<EntryRow>> _entriesRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(
    db.entries,
    aliasName: 'merchants__uuid__entries__merchant_uuid',
  );

  $$EntriesTableProcessedTableManager get entriesRefs {
    final manager = $$EntriesTableTableManager($_db, $_db.entries).filter(
      (f) => f.merchantUuid.uuid.sqlEquals($_itemColumn<String>('uuid')!),
    );

    final cache = $_typedResult.readTableOrNull(_entriesRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$MerchantAliasesTable, List<MerchantAliasRow>>
  _merchantAliasesRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.merchantAliases,
    aliasName: 'merchants__uuid__merchant_aliases__merchant_uuid',
  );

  $$MerchantAliasesTableProcessedTableManager get merchantAliasesRefs {
    final manager =
        $$MerchantAliasesTableTableManager($_db, $_db.merchantAliases).filter(
          (f) => f.merchantUuid.uuid.sqlEquals($_itemColumn<String>('uuid')!),
        );

    final cache = $_typedResult.readTableOrNull(
      _merchantAliasesRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$SchedulesTable, List<ScheduleRow>>
  _schedulesRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.schedules,
    aliasName: 'merchants__uuid__schedules__merchant_uuid',
  );

  $$SchedulesTableProcessedTableManager get schedulesRefs {
    final manager = $$SchedulesTableTableManager($_db, $_db.schedules).filter(
      (f) => f.merchantUuid.uuid.sqlEquals($_itemColumn<String>('uuid')!),
    );

    final cache = $_typedResult.readTableOrNull(_schedulesRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$MerchantsTableFilterComposer
    extends Composer<_$AppDatabase, $MerchantsTable> {
  $$MerchantsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ownerId => $composableBuilder(
    column: $table.ownerId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get syncSeq => $composableBuilder(
    column: $table.syncSeq,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get syncScope => $composableBuilder(
    column: $table.syncScope,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get archived => $composableBuilder(
    column: $table.archived,
    builder: (column) => ColumnFilters(column),
  );

  $$MerchantsTableFilterComposer get parentUuid {
    final $$MerchantsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.parentUuid,
      referencedTable: $db.merchants,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MerchantsTableFilterComposer(
            $db: $db,
            $table: $db.merchants,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$AccountsTableFilterComposer get defaultExpenseAccountUuid {
    final $$AccountsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.defaultExpenseAccountUuid,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableFilterComposer(
            $db: $db,
            $table: $db.accounts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$LedgerTagsTableFilterComposer get defaultTagUuid {
    final $$LedgerTagsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.defaultTagUuid,
      referencedTable: $db.ledgerTags,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$LedgerTagsTableFilterComposer(
            $db: $db,
            $table: $db.ledgerTags,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> entriesRefs(
    Expression<bool> Function($$EntriesTableFilterComposer f) f,
  ) {
    final $$EntriesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.entries,
      getReferencedColumn: (t) => t.merchantUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$EntriesTableFilterComposer(
            $db: $db,
            $table: $db.entries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> merchantAliasesRefs(
    Expression<bool> Function($$MerchantAliasesTableFilterComposer f) f,
  ) {
    final $$MerchantAliasesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.merchantAliases,
      getReferencedColumn: (t) => t.merchantUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MerchantAliasesTableFilterComposer(
            $db: $db,
            $table: $db.merchantAliases,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> schedulesRefs(
    Expression<bool> Function($$SchedulesTableFilterComposer f) f,
  ) {
    final $$SchedulesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.schedules,
      getReferencedColumn: (t) => t.merchantUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SchedulesTableFilterComposer(
            $db: $db,
            $table: $db.schedules,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$MerchantsTableOrderingComposer
    extends Composer<_$AppDatabase, $MerchantsTable> {
  $$MerchantsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ownerId => $composableBuilder(
    column: $table.ownerId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get syncSeq => $composableBuilder(
    column: $table.syncSeq,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get syncScope => $composableBuilder(
    column: $table.syncScope,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get archived => $composableBuilder(
    column: $table.archived,
    builder: (column) => ColumnOrderings(column),
  );

  $$MerchantsTableOrderingComposer get parentUuid {
    final $$MerchantsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.parentUuid,
      referencedTable: $db.merchants,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MerchantsTableOrderingComposer(
            $db: $db,
            $table: $db.merchants,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$AccountsTableOrderingComposer get defaultExpenseAccountUuid {
    final $$AccountsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.defaultExpenseAccountUuid,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableOrderingComposer(
            $db: $db,
            $table: $db.accounts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$LedgerTagsTableOrderingComposer get defaultTagUuid {
    final $$LedgerTagsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.defaultTagUuid,
      referencedTable: $db.ledgerTags,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$LedgerTagsTableOrderingComposer(
            $db: $db,
            $table: $db.ledgerTags,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$MerchantsTableAnnotationComposer
    extends Composer<_$AppDatabase, $MerchantsTable> {
  $$MerchantsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uuid =>
      $composableBuilder(column: $table.uuid, builder: (column) => column);

  GeneratedColumn<String> get ownerId =>
      $composableBuilder(column: $table.ownerId, builder: (column) => column);

  GeneratedColumn<int> get syncSeq =>
      $composableBuilder(column: $table.syncSeq, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<String> get syncScope =>
      $composableBuilder(column: $table.syncScope, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<bool> get archived =>
      $composableBuilder(column: $table.archived, builder: (column) => column);

  $$MerchantsTableAnnotationComposer get parentUuid {
    final $$MerchantsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.parentUuid,
      referencedTable: $db.merchants,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MerchantsTableAnnotationComposer(
            $db: $db,
            $table: $db.merchants,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$AccountsTableAnnotationComposer get defaultExpenseAccountUuid {
    final $$AccountsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.defaultExpenseAccountUuid,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableAnnotationComposer(
            $db: $db,
            $table: $db.accounts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$LedgerTagsTableAnnotationComposer get defaultTagUuid {
    final $$LedgerTagsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.defaultTagUuid,
      referencedTable: $db.ledgerTags,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$LedgerTagsTableAnnotationComposer(
            $db: $db,
            $table: $db.ledgerTags,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> entriesRefs<T extends Object>(
    Expression<T> Function($$EntriesTableAnnotationComposer a) f,
  ) {
    final $$EntriesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.entries,
      getReferencedColumn: (t) => t.merchantUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$EntriesTableAnnotationComposer(
            $db: $db,
            $table: $db.entries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> merchantAliasesRefs<T extends Object>(
    Expression<T> Function($$MerchantAliasesTableAnnotationComposer a) f,
  ) {
    final $$MerchantAliasesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.merchantAliases,
      getReferencedColumn: (t) => t.merchantUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MerchantAliasesTableAnnotationComposer(
            $db: $db,
            $table: $db.merchantAliases,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> schedulesRefs<T extends Object>(
    Expression<T> Function($$SchedulesTableAnnotationComposer a) f,
  ) {
    final $$SchedulesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.schedules,
      getReferencedColumn: (t) => t.merchantUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SchedulesTableAnnotationComposer(
            $db: $db,
            $table: $db.schedules,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$MerchantsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $MerchantsTable,
          MerchantRow,
          $$MerchantsTableFilterComposer,
          $$MerchantsTableOrderingComposer,
          $$MerchantsTableAnnotationComposer,
          $$MerchantsTableCreateCompanionBuilder,
          $$MerchantsTableUpdateCompanionBuilder,
          (MerchantRow, $$MerchantsTableReferences),
          MerchantRow,
          PrefetchHooks Function({
            bool parentUuid,
            bool defaultExpenseAccountUuid,
            bool defaultTagUuid,
            bool entriesRefs,
            bool merchantAliasesRefs,
            bool schedulesRefs,
          })
        > {
  $$MerchantsTableTableManager(_$AppDatabase db, $MerchantsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MerchantsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MerchantsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MerchantsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> uuid = const Value.absent(),
                Value<String> ownerId = const Value.absent(),
                Value<int> syncSeq = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<String> syncScope = const Value.absent(),
                Value<String?> parentUuid = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String?> defaultExpenseAccountUuid = const Value.absent(),
                Value<String?> defaultTagUuid = const Value.absent(),
                Value<bool> archived = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MerchantsCompanion(
                uuid: uuid,
                ownerId: ownerId,
                syncSeq: syncSeq,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                syncScope: syncScope,
                parentUuid: parentUuid,
                name: name,
                defaultExpenseAccountUuid: defaultExpenseAccountUuid,
                defaultTagUuid: defaultTagUuid,
                archived: archived,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String uuid,
                Value<String> ownerId = const Value.absent(),
                Value<int> syncSeq = const Value.absent(),
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                Value<String> syncScope = const Value.absent(),
                Value<String?> parentUuid = const Value.absent(),
                required String name,
                Value<String?> defaultExpenseAccountUuid = const Value.absent(),
                Value<String?> defaultTagUuid = const Value.absent(),
                Value<bool> archived = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MerchantsCompanion.insert(
                uuid: uuid,
                ownerId: ownerId,
                syncSeq: syncSeq,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                syncScope: syncScope,
                parentUuid: parentUuid,
                name: name,
                defaultExpenseAccountUuid: defaultExpenseAccountUuid,
                defaultTagUuid: defaultTagUuid,
                archived: archived,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$MerchantsTable, MerchantRow>(table),
                  $$MerchantsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                parentUuid = false,
                defaultExpenseAccountUuid = false,
                defaultTagUuid = false,
                entriesRefs = false,
                merchantAliasesRefs = false,
                schedulesRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (entriesRefs) db.entries,
                    if (merchantAliasesRefs) db.merchantAliases,
                    if (schedulesRefs) db.schedules,
                  ],
                  addJoins:
                      <
                        T extends TableManagerState<
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic
                        >
                      >(state) {
                        if (parentUuid) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.parentUuid,
                            referencedTable: $$MerchantsTableReferences
                                ._parentUuidTable(db),
                            referencedColumn: $$MerchantsTableReferences
                                ._parentUuidTable(db)
                                .uuid,
                          ) as T;
                        }
                        if (defaultExpenseAccountUuid) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.defaultExpenseAccountUuid,
                            referencedTable: $$MerchantsTableReferences
                                ._defaultExpenseAccountUuidTable(db),
                            referencedColumn: $$MerchantsTableReferences
                                ._defaultExpenseAccountUuidTable(db)
                                .uuid,
                          ) as T;
                        }
                        if (defaultTagUuid) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.defaultTagUuid,
                            referencedTable: $$MerchantsTableReferences
                                ._defaultTagUuidTable(db),
                            referencedColumn: $$MerchantsTableReferences
                                ._defaultTagUuidTable(db)
                                .uuid,
                          ) as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (entriesRefs)
                        await $_getPrefetchedDataByColumns<
                          MerchantRow,
                          $MerchantsTable,
                          EntryRow,
                          $EntriesTable
                        >(
                          currentTable: table,
                          referencedTable: $$MerchantsTableReferences
                              ._entriesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$MerchantsTableReferences(
                                db,
                                table,
                                p0,
                              ).entriesRefs,
                          currentColumn: 'uuid',
                          referencedColumn: 'merchant_uuid',
                          typedResults: items,
                        ),
                      if (merchantAliasesRefs)
                        await $_getPrefetchedDataByColumns<
                          MerchantRow,
                          $MerchantsTable,
                          MerchantAliasRow,
                          $MerchantAliasesTable
                        >(
                          currentTable: table,
                          referencedTable: $$MerchantsTableReferences
                              ._merchantAliasesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$MerchantsTableReferences(
                                db,
                                table,
                                p0,
                              ).merchantAliasesRefs,
                          currentColumn: 'uuid',
                          referencedColumn: 'merchant_uuid',
                          typedResults: items,
                        ),
                      if (schedulesRefs)
                        await $_getPrefetchedDataByColumns<
                          MerchantRow,
                          $MerchantsTable,
                          ScheduleRow,
                          $SchedulesTable
                        >(
                          currentTable: table,
                          referencedTable: $$MerchantsTableReferences
                              ._schedulesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$MerchantsTableReferences(
                                db,
                                table,
                                p0,
                              ).schedulesRefs,
                          currentColumn: 'uuid',
                          referencedColumn: 'merchant_uuid',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$MerchantsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $MerchantsTable,
      MerchantRow,
      $$MerchantsTableFilterComposer,
      $$MerchantsTableOrderingComposer,
      $$MerchantsTableAnnotationComposer,
      $$MerchantsTableCreateCompanionBuilder,
      $$MerchantsTableUpdateCompanionBuilder,
      (MerchantRow, $$MerchantsTableReferences),
      MerchantRow,
      PrefetchHooks Function({
        bool parentUuid,
        bool defaultExpenseAccountUuid,
        bool defaultTagUuid,
        bool entriesRefs,
        bool merchantAliasesRefs,
        bool schedulesRefs,
      })
    >;
typedef $$EntriesTableCreateCompanionBuilder = EntriesCompanion Function({
  required String uuid,
  Value<String> ownerId,
  Value<int> syncSeq,
  required int updatedAt,
  Value<int?> deletedAt,
  Value<String> syncScope,
  required String date,
  required String kind,
  Value<String> status,
  Value<String?> merchantUuid,
  Value<String?> memo,
  Value<String?> externalRef,
  Value<String?> reversedEntryUuid,
  Value<int> rowid,
});
typedef $$EntriesTableUpdateCompanionBuilder = EntriesCompanion Function({
  Value<String> uuid,
  Value<String> ownerId,
  Value<int> syncSeq,
  Value<int> updatedAt,
  Value<int?> deletedAt,
  Value<String> syncScope,
  Value<String> date,
  Value<String> kind,
  Value<String> status,
  Value<String?> merchantUuid,
  Value<String?> memo,
  Value<String?> externalRef,
  Value<String?> reversedEntryUuid,
  Value<int> rowid,
});

final class $$EntriesTableReferences
    extends BaseReferences<_$AppDatabase, $EntriesTable, EntryRow> {
  $$EntriesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $MerchantsTable _merchantUuidTable(_$AppDatabase db) =>
      db.merchants.createAlias('entries__merchant_uuid__merchants__uuid');

  $$MerchantsTableProcessedTableManager? get merchantUuid {
    final $_column = $_itemColumn<String>('merchant_uuid');
    if ($_column == null) return null;
    final manager = $$MerchantsTableTableManager(
      $_db,
      $_db.merchants,
    ).filter((f) => f.uuid.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_merchantUuidTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $EntriesTable _reversedEntryUuidTable(_$AppDatabase db) =>
      db.entries.createAlias('entries__reversed_entry_uuid__entries__uuid');

  $$EntriesTableProcessedTableManager? get reversedEntryUuid {
    final $_column = $_itemColumn<String>('reversed_entry_uuid');
    if ($_column == null) return null;
    final manager = $$EntriesTableTableManager(
      $_db,
      $_db.entries,
    ).filter((f) => f.uuid.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_reversedEntryUuidTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<$PostingsTable, List<PostingRow>>
  _postingsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.postings,
    aliasName: 'entries__uuid__postings__entry_uuid',
  );

  $$PostingsTableProcessedTableManager get postingsRefs {
    final manager = $$PostingsTableTableManager(
      $_db,
      $_db.postings,
    ).filter((f) => f.entryUuid.uuid.sqlEquals($_itemColumn<String>('uuid')!));

    final cache = $_typedResult.readTableOrNull(_postingsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$ReceiptItemsTable, List<ReceiptItemRow>>
  _receiptItemsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.receiptItems,
    aliasName: 'entries__uuid__receipt_items__entry_uuid',
  );

  $$ReceiptItemsTableProcessedTableManager get receiptItemsRefs {
    final manager = $$ReceiptItemsTableTableManager(
      $_db,
      $_db.receiptItems,
    ).filter((f) => f.entryUuid.uuid.sqlEquals($_itemColumn<String>('uuid')!));

    final cache = $_typedResult.readTableOrNull(_receiptItemsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$AttachmentsTable, List<AttachmentRow>>
  _attachmentsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.attachments,
    aliasName: 'entries__uuid__attachments__entry_uuid',
  );

  $$AttachmentsTableProcessedTableManager get attachmentsRefs {
    final manager = $$AttachmentsTableTableManager(
      $_db,
      $_db.attachments,
    ).filter((f) => f.entryUuid.uuid.sqlEquals($_itemColumn<String>('uuid')!));

    final cache = $_typedResult.readTableOrNull(_attachmentsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<
    $ScheduleOccurrencesTable,
    List<ScheduleOccurrenceRow>
  >
  _scheduleOccurrencesRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.scheduleOccurrences,
        aliasName: 'entries__uuid__schedule_occurrences__linked_entry_uuid',
      );

  $$ScheduleOccurrencesTableProcessedTableManager get scheduleOccurrencesRefs {
    final manager =
        $$ScheduleOccurrencesTableTableManager(
          $_db,
          $_db.scheduleOccurrences,
        ).filter(
          (f) =>
              f.linkedEntryUuid.uuid.sqlEquals($_itemColumn<String>('uuid')!),
        );

    final cache = $_typedResult.readTableOrNull(
      _scheduleOccurrencesRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$EntriesTableFilterComposer
    extends Composer<_$AppDatabase, $EntriesTable> {
  $$EntriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ownerId => $composableBuilder(
    column: $table.ownerId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get syncSeq => $composableBuilder(
    column: $table.syncSeq,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get syncScope => $composableBuilder(
    column: $table.syncScope,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get date => $composableBuilder(
    column: $table.date,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get memo => $composableBuilder(
    column: $table.memo,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get externalRef => $composableBuilder(
    column: $table.externalRef,
    builder: (column) => ColumnFilters(column),
  );

  $$MerchantsTableFilterComposer get merchantUuid {
    final $$MerchantsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.merchantUuid,
      referencedTable: $db.merchants,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MerchantsTableFilterComposer(
            $db: $db,
            $table: $db.merchants,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$EntriesTableFilterComposer get reversedEntryUuid {
    final $$EntriesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.reversedEntryUuid,
      referencedTable: $db.entries,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$EntriesTableFilterComposer(
            $db: $db,
            $table: $db.entries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> postingsRefs(
    Expression<bool> Function($$PostingsTableFilterComposer f) f,
  ) {
    final $$PostingsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.postings,
      getReferencedColumn: (t) => t.entryUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PostingsTableFilterComposer(
            $db: $db,
            $table: $db.postings,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> receiptItemsRefs(
    Expression<bool> Function($$ReceiptItemsTableFilterComposer f) f,
  ) {
    final $$ReceiptItemsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.receiptItems,
      getReferencedColumn: (t) => t.entryUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ReceiptItemsTableFilterComposer(
            $db: $db,
            $table: $db.receiptItems,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> attachmentsRefs(
    Expression<bool> Function($$AttachmentsTableFilterComposer f) f,
  ) {
    final $$AttachmentsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.attachments,
      getReferencedColumn: (t) => t.entryUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AttachmentsTableFilterComposer(
            $db: $db,
            $table: $db.attachments,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> scheduleOccurrencesRefs(
    Expression<bool> Function($$ScheduleOccurrencesTableFilterComposer f) f,
  ) {
    final $$ScheduleOccurrencesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.scheduleOccurrences,
      getReferencedColumn: (t) => t.linkedEntryUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ScheduleOccurrencesTableFilterComposer(
            $db: $db,
            $table: $db.scheduleOccurrences,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$EntriesTableOrderingComposer
    extends Composer<_$AppDatabase, $EntriesTable> {
  $$EntriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ownerId => $composableBuilder(
    column: $table.ownerId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get syncSeq => $composableBuilder(
    column: $table.syncSeq,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get syncScope => $composableBuilder(
    column: $table.syncScope,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get date => $composableBuilder(
    column: $table.date,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get memo => $composableBuilder(
    column: $table.memo,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get externalRef => $composableBuilder(
    column: $table.externalRef,
    builder: (column) => ColumnOrderings(column),
  );

  $$MerchantsTableOrderingComposer get merchantUuid {
    final $$MerchantsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.merchantUuid,
      referencedTable: $db.merchants,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MerchantsTableOrderingComposer(
            $db: $db,
            $table: $db.merchants,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$EntriesTableOrderingComposer get reversedEntryUuid {
    final $$EntriesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.reversedEntryUuid,
      referencedTable: $db.entries,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$EntriesTableOrderingComposer(
            $db: $db,
            $table: $db.entries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$EntriesTableAnnotationComposer
    extends Composer<_$AppDatabase, $EntriesTable> {
  $$EntriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uuid =>
      $composableBuilder(column: $table.uuid, builder: (column) => column);

  GeneratedColumn<String> get ownerId =>
      $composableBuilder(column: $table.ownerId, builder: (column) => column);

  GeneratedColumn<int> get syncSeq =>
      $composableBuilder(column: $table.syncSeq, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<String> get syncScope =>
      $composableBuilder(column: $table.syncScope, builder: (column) => column);

  GeneratedColumn<String> get date =>
      $composableBuilder(column: $table.date, builder: (column) => column);

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<String> get memo =>
      $composableBuilder(column: $table.memo, builder: (column) => column);

  GeneratedColumn<String> get externalRef => $composableBuilder(
    column: $table.externalRef,
    builder: (column) => column,
  );

  $$MerchantsTableAnnotationComposer get merchantUuid {
    final $$MerchantsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.merchantUuid,
      referencedTable: $db.merchants,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MerchantsTableAnnotationComposer(
            $db: $db,
            $table: $db.merchants,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$EntriesTableAnnotationComposer get reversedEntryUuid {
    final $$EntriesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.reversedEntryUuid,
      referencedTable: $db.entries,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$EntriesTableAnnotationComposer(
            $db: $db,
            $table: $db.entries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> postingsRefs<T extends Object>(
    Expression<T> Function($$PostingsTableAnnotationComposer a) f,
  ) {
    final $$PostingsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.postings,
      getReferencedColumn: (t) => t.entryUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PostingsTableAnnotationComposer(
            $db: $db,
            $table: $db.postings,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> receiptItemsRefs<T extends Object>(
    Expression<T> Function($$ReceiptItemsTableAnnotationComposer a) f,
  ) {
    final $$ReceiptItemsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.receiptItems,
      getReferencedColumn: (t) => t.entryUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ReceiptItemsTableAnnotationComposer(
            $db: $db,
            $table: $db.receiptItems,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> attachmentsRefs<T extends Object>(
    Expression<T> Function($$AttachmentsTableAnnotationComposer a) f,
  ) {
    final $$AttachmentsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.attachments,
      getReferencedColumn: (t) => t.entryUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AttachmentsTableAnnotationComposer(
            $db: $db,
            $table: $db.attachments,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> scheduleOccurrencesRefs<T extends Object>(
    Expression<T> Function($$ScheduleOccurrencesTableAnnotationComposer a) f,
  ) {
    final $$ScheduleOccurrencesTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.uuid,
          referencedTable: $db.scheduleOccurrences,
          getReferencedColumn: (t) => t.linkedEntryUuid,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$ScheduleOccurrencesTableAnnotationComposer(
                $db: $db,
                $table: $db.scheduleOccurrences,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }
}

class $$EntriesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $EntriesTable,
          EntryRow,
          $$EntriesTableFilterComposer,
          $$EntriesTableOrderingComposer,
          $$EntriesTableAnnotationComposer,
          $$EntriesTableCreateCompanionBuilder,
          $$EntriesTableUpdateCompanionBuilder,
          (EntryRow, $$EntriesTableReferences),
          EntryRow,
          PrefetchHooks Function({
            bool merchantUuid,
            bool reversedEntryUuid,
            bool postingsRefs,
            bool receiptItemsRefs,
            bool attachmentsRefs,
            bool scheduleOccurrencesRefs,
          })
        > {
  $$EntriesTableTableManager(_$AppDatabase db, $EntriesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$EntriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$EntriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$EntriesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> uuid = const Value.absent(),
                Value<String> ownerId = const Value.absent(),
                Value<int> syncSeq = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<String> syncScope = const Value.absent(),
                Value<String> date = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<String?> merchantUuid = const Value.absent(),
                Value<String?> memo = const Value.absent(),
                Value<String?> externalRef = const Value.absent(),
                Value<String?> reversedEntryUuid = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => EntriesCompanion(
                uuid: uuid,
                ownerId: ownerId,
                syncSeq: syncSeq,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                syncScope: syncScope,
                date: date,
                kind: kind,
                status: status,
                merchantUuid: merchantUuid,
                memo: memo,
                externalRef: externalRef,
                reversedEntryUuid: reversedEntryUuid,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String uuid,
                Value<String> ownerId = const Value.absent(),
                Value<int> syncSeq = const Value.absent(),
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                Value<String> syncScope = const Value.absent(),
                required String date,
                required String kind,
                Value<String> status = const Value.absent(),
                Value<String?> merchantUuid = const Value.absent(),
                Value<String?> memo = const Value.absent(),
                Value<String?> externalRef = const Value.absent(),
                Value<String?> reversedEntryUuid = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => EntriesCompanion.insert(
                uuid: uuid,
                ownerId: ownerId,
                syncSeq: syncSeq,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                syncScope: syncScope,
                date: date,
                kind: kind,
                status: status,
                merchantUuid: merchantUuid,
                memo: memo,
                externalRef: externalRef,
                reversedEntryUuid: reversedEntryUuid,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$EntriesTable, EntryRow>(table),
                  $$EntriesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                merchantUuid = false,
                reversedEntryUuid = false,
                postingsRefs = false,
                receiptItemsRefs = false,
                attachmentsRefs = false,
                scheduleOccurrencesRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (postingsRefs) db.postings,
                    if (receiptItemsRefs) db.receiptItems,
                    if (attachmentsRefs) db.attachments,
                    if (scheduleOccurrencesRefs) db.scheduleOccurrences,
                  ],
                  addJoins:
                      <
                        T extends TableManagerState<
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic
                        >
                      >(state) {
                        if (merchantUuid) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.merchantUuid,
                            referencedTable: $$EntriesTableReferences
                                ._merchantUuidTable(db),
                            referencedColumn: $$EntriesTableReferences
                                ._merchantUuidTable(db)
                                .uuid,
                          ) as T;
                        }
                        if (reversedEntryUuid) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.reversedEntryUuid,
                            referencedTable: $$EntriesTableReferences
                                ._reversedEntryUuidTable(db),
                            referencedColumn: $$EntriesTableReferences
                                ._reversedEntryUuidTable(db)
                                .uuid,
                          ) as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (postingsRefs)
                        await $_getPrefetchedDataByColumns<
                          EntryRow,
                          $EntriesTable,
                          PostingRow,
                          $PostingsTable
                        >(
                          currentTable: table,
                          referencedTable: $$EntriesTableReferences
                              ._postingsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$EntriesTableReferences(
                                db,
                                table,
                                p0,
                              ).postingsRefs,
                          currentColumn: 'uuid',
                          referencedColumn: 'entry_uuid',
                          typedResults: items,
                        ),
                      if (receiptItemsRefs)
                        await $_getPrefetchedDataByColumns<
                          EntryRow,
                          $EntriesTable,
                          ReceiptItemRow,
                          $ReceiptItemsTable
                        >(
                          currentTable: table,
                          referencedTable: $$EntriesTableReferences
                              ._receiptItemsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$EntriesTableReferences(
                                db,
                                table,
                                p0,
                              ).receiptItemsRefs,
                          currentColumn: 'uuid',
                          referencedColumn: 'entry_uuid',
                          typedResults: items,
                        ),
                      if (attachmentsRefs)
                        await $_getPrefetchedDataByColumns<
                          EntryRow,
                          $EntriesTable,
                          AttachmentRow,
                          $AttachmentsTable
                        >(
                          currentTable: table,
                          referencedTable: $$EntriesTableReferences
                              ._attachmentsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$EntriesTableReferences(
                                db,
                                table,
                                p0,
                              ).attachmentsRefs,
                          currentColumn: 'uuid',
                          referencedColumn: 'entry_uuid',
                          typedResults: items,
                        ),
                      if (scheduleOccurrencesRefs)
                        await $_getPrefetchedDataByColumns<
                          EntryRow,
                          $EntriesTable,
                          ScheduleOccurrenceRow,
                          $ScheduleOccurrencesTable
                        >(
                          currentTable: table,
                          referencedTable: $$EntriesTableReferences
                              ._scheduleOccurrencesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$EntriesTableReferences(
                                db,
                                table,
                                p0,
                              ).scheduleOccurrencesRefs,
                          currentColumn: 'uuid',
                          referencedColumn: 'linked_entry_uuid',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$EntriesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $EntriesTable,
      EntryRow,
      $$EntriesTableFilterComposer,
      $$EntriesTableOrderingComposer,
      $$EntriesTableAnnotationComposer,
      $$EntriesTableCreateCompanionBuilder,
      $$EntriesTableUpdateCompanionBuilder,
      (EntryRow, $$EntriesTableReferences),
      EntryRow,
      PrefetchHooks Function({
        bool merchantUuid,
        bool reversedEntryUuid,
        bool postingsRefs,
        bool receiptItemsRefs,
        bool attachmentsRefs,
        bool scheduleOccurrencesRefs,
      })
    >;
typedef $$PeopleTableCreateCompanionBuilder = PeopleCompanion Function({
  required String uuid,
  Value<String> ownerId,
  Value<int> syncSeq,
  required int updatedAt,
  Value<int?> deletedAt,
  Value<String> syncScope,
  required String name,
  Value<bool> isSelf,
  Value<String?> avatarColor,
  Value<bool> archived,
  Value<int> rowid,
});
typedef $$PeopleTableUpdateCompanionBuilder = PeopleCompanion Function({
  Value<String> uuid,
  Value<String> ownerId,
  Value<int> syncSeq,
  Value<int> updatedAt,
  Value<int?> deletedAt,
  Value<String> syncScope,
  Value<String> name,
  Value<bool> isSelf,
  Value<String?> avatarColor,
  Value<bool> archived,
  Value<int> rowid,
});

final class $$PeopleTableReferences
    extends BaseReferences<_$AppDatabase, $PeopleTable, PersonRow> {
  $$PeopleTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$PostingsTable, List<PostingRow>>
  _postingsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.postings,
    aliasName: 'people__uuid__postings__person_uuid',
  );

  $$PostingsTableProcessedTableManager get postingsRefs {
    final manager = $$PostingsTableTableManager(
      $_db,
      $_db.postings,
    ).filter((f) => f.personUuid.uuid.sqlEquals($_itemColumn<String>('uuid')!));

    final cache = $_typedResult.readTableOrNull(_postingsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$PersonContactsTable, List<PersonContactRow>>
  _personContactsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.personContacts,
    aliasName: 'people__uuid__person_contacts__person_uuid',
  );

  $$PersonContactsTableProcessedTableManager get personContactsRefs {
    final manager = $$PersonContactsTableTableManager(
      $_db,
      $_db.personContacts,
    ).filter((f) => f.personUuid.uuid.sqlEquals($_itemColumn<String>('uuid')!));

    final cache = $_typedResult.readTableOrNull(_personContactsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$PersonChannelsTable, List<PersonChannelRow>>
  _personChannelsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.personChannels,
    aliasName: 'people__uuid__person_channels__person_uuid',
  );

  $$PersonChannelsTableProcessedTableManager get personChannelsRefs {
    final manager = $$PersonChannelsTableTableManager(
      $_db,
      $_db.personChannels,
    ).filter((f) => f.personUuid.uuid.sqlEquals($_itemColumn<String>('uuid')!));

    final cache = $_typedResult.readTableOrNull(_personChannelsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<
    $ReceiptItemAssigneesTable,
    List<ReceiptItemAssigneeRow>
  >
  _receiptItemAssigneesRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.receiptItemAssignees,
        aliasName: 'people__uuid__receipt_item_assignees__person_uuid',
      );

  $$ReceiptItemAssigneesTableProcessedTableManager
  get receiptItemAssigneesRefs {
    final manager = $$ReceiptItemAssigneesTableTableManager(
      $_db,
      $_db.receiptItemAssignees,
    ).filter((f) => f.personUuid.uuid.sqlEquals($_itemColumn<String>('uuid')!));

    final cache = $_typedResult.readTableOrNull(
      _receiptItemAssigneesRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$PeopleTableFilterComposer
    extends Composer<_$AppDatabase, $PeopleTable> {
  $$PeopleTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ownerId => $composableBuilder(
    column: $table.ownerId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get syncSeq => $composableBuilder(
    column: $table.syncSeq,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get syncScope => $composableBuilder(
    column: $table.syncScope,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isSelf => $composableBuilder(
    column: $table.isSelf,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get avatarColor => $composableBuilder(
    column: $table.avatarColor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get archived => $composableBuilder(
    column: $table.archived,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> postingsRefs(
    Expression<bool> Function($$PostingsTableFilterComposer f) f,
  ) {
    final $$PostingsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.postings,
      getReferencedColumn: (t) => t.personUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PostingsTableFilterComposer(
            $db: $db,
            $table: $db.postings,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> personContactsRefs(
    Expression<bool> Function($$PersonContactsTableFilterComposer f) f,
  ) {
    final $$PersonContactsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.personContacts,
      getReferencedColumn: (t) => t.personUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PersonContactsTableFilterComposer(
            $db: $db,
            $table: $db.personContacts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> personChannelsRefs(
    Expression<bool> Function($$PersonChannelsTableFilterComposer f) f,
  ) {
    final $$PersonChannelsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.personChannels,
      getReferencedColumn: (t) => t.personUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PersonChannelsTableFilterComposer(
            $db: $db,
            $table: $db.personChannels,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> receiptItemAssigneesRefs(
    Expression<bool> Function($$ReceiptItemAssigneesTableFilterComposer f) f,
  ) {
    final $$ReceiptItemAssigneesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.receiptItemAssignees,
      getReferencedColumn: (t) => t.personUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ReceiptItemAssigneesTableFilterComposer(
            $db: $db,
            $table: $db.receiptItemAssignees,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$PeopleTableOrderingComposer
    extends Composer<_$AppDatabase, $PeopleTable> {
  $$PeopleTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ownerId => $composableBuilder(
    column: $table.ownerId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get syncSeq => $composableBuilder(
    column: $table.syncSeq,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get syncScope => $composableBuilder(
    column: $table.syncScope,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isSelf => $composableBuilder(
    column: $table.isSelf,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get avatarColor => $composableBuilder(
    column: $table.avatarColor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get archived => $composableBuilder(
    column: $table.archived,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$PeopleTableAnnotationComposer
    extends Composer<_$AppDatabase, $PeopleTable> {
  $$PeopleTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uuid =>
      $composableBuilder(column: $table.uuid, builder: (column) => column);

  GeneratedColumn<String> get ownerId =>
      $composableBuilder(column: $table.ownerId, builder: (column) => column);

  GeneratedColumn<int> get syncSeq =>
      $composableBuilder(column: $table.syncSeq, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<String> get syncScope =>
      $composableBuilder(column: $table.syncScope, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<bool> get isSelf =>
      $composableBuilder(column: $table.isSelf, builder: (column) => column);

  GeneratedColumn<String> get avatarColor => $composableBuilder(
    column: $table.avatarColor,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get archived =>
      $composableBuilder(column: $table.archived, builder: (column) => column);

  Expression<T> postingsRefs<T extends Object>(
    Expression<T> Function($$PostingsTableAnnotationComposer a) f,
  ) {
    final $$PostingsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.postings,
      getReferencedColumn: (t) => t.personUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PostingsTableAnnotationComposer(
            $db: $db,
            $table: $db.postings,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> personContactsRefs<T extends Object>(
    Expression<T> Function($$PersonContactsTableAnnotationComposer a) f,
  ) {
    final $$PersonContactsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.personContacts,
      getReferencedColumn: (t) => t.personUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PersonContactsTableAnnotationComposer(
            $db: $db,
            $table: $db.personContacts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> personChannelsRefs<T extends Object>(
    Expression<T> Function($$PersonChannelsTableAnnotationComposer a) f,
  ) {
    final $$PersonChannelsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.personChannels,
      getReferencedColumn: (t) => t.personUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PersonChannelsTableAnnotationComposer(
            $db: $db,
            $table: $db.personChannels,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> receiptItemAssigneesRefs<T extends Object>(
    Expression<T> Function($$ReceiptItemAssigneesTableAnnotationComposer a) f,
  ) {
    final $$ReceiptItemAssigneesTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.uuid,
          referencedTable: $db.receiptItemAssignees,
          getReferencedColumn: (t) => t.personUuid,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$ReceiptItemAssigneesTableAnnotationComposer(
                $db: $db,
                $table: $db.receiptItemAssignees,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }
}

class $$PeopleTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $PeopleTable,
          PersonRow,
          $$PeopleTableFilterComposer,
          $$PeopleTableOrderingComposer,
          $$PeopleTableAnnotationComposer,
          $$PeopleTableCreateCompanionBuilder,
          $$PeopleTableUpdateCompanionBuilder,
          (PersonRow, $$PeopleTableReferences),
          PersonRow,
          PrefetchHooks Function({
            bool postingsRefs,
            bool personContactsRefs,
            bool personChannelsRefs,
            bool receiptItemAssigneesRefs,
          })
        > {
  $$PeopleTableTableManager(_$AppDatabase db, $PeopleTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PeopleTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PeopleTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PeopleTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> uuid = const Value.absent(),
                Value<String> ownerId = const Value.absent(),
                Value<int> syncSeq = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<String> syncScope = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<bool> isSelf = const Value.absent(),
                Value<String?> avatarColor = const Value.absent(),
                Value<bool> archived = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PeopleCompanion(
                uuid: uuid,
                ownerId: ownerId,
                syncSeq: syncSeq,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                syncScope: syncScope,
                name: name,
                isSelf: isSelf,
                avatarColor: avatarColor,
                archived: archived,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String uuid,
                Value<String> ownerId = const Value.absent(),
                Value<int> syncSeq = const Value.absent(),
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                Value<String> syncScope = const Value.absent(),
                required String name,
                Value<bool> isSelf = const Value.absent(),
                Value<String?> avatarColor = const Value.absent(),
                Value<bool> archived = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PeopleCompanion.insert(
                uuid: uuid,
                ownerId: ownerId,
                syncSeq: syncSeq,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                syncScope: syncScope,
                name: name,
                isSelf: isSelf,
                avatarColor: avatarColor,
                archived: archived,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$PeopleTable, PersonRow>(table),
                  $$PeopleTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                postingsRefs = false,
                personContactsRefs = false,
                personChannelsRefs = false,
                receiptItemAssigneesRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (postingsRefs) db.postings,
                    if (personContactsRefs) db.personContacts,
                    if (personChannelsRefs) db.personChannels,
                    if (receiptItemAssigneesRefs) db.receiptItemAssignees,
                  ],
                  addJoins: null,
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (postingsRefs)
                        await $_getPrefetchedDataByColumns<
                          PersonRow,
                          $PeopleTable,
                          PostingRow,
                          $PostingsTable
                        >(
                          currentTable: table,
                          referencedTable: $$PeopleTableReferences
                              ._postingsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$PeopleTableReferences(
                                db,
                                table,
                                p0,
                              ).postingsRefs,
                          currentColumn: 'uuid',
                          referencedColumn: 'person_uuid',
                          typedResults: items,
                        ),
                      if (personContactsRefs)
                        await $_getPrefetchedDataByColumns<
                          PersonRow,
                          $PeopleTable,
                          PersonContactRow,
                          $PersonContactsTable
                        >(
                          currentTable: table,
                          referencedTable: $$PeopleTableReferences
                              ._personContactsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$PeopleTableReferences(
                                db,
                                table,
                                p0,
                              ).personContactsRefs,
                          currentColumn: 'uuid',
                          referencedColumn: 'person_uuid',
                          typedResults: items,
                        ),
                      if (personChannelsRefs)
                        await $_getPrefetchedDataByColumns<
                          PersonRow,
                          $PeopleTable,
                          PersonChannelRow,
                          $PersonChannelsTable
                        >(
                          currentTable: table,
                          referencedTable: $$PeopleTableReferences
                              ._personChannelsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$PeopleTableReferences(
                                db,
                                table,
                                p0,
                              ).personChannelsRefs,
                          currentColumn: 'uuid',
                          referencedColumn: 'person_uuid',
                          typedResults: items,
                        ),
                      if (receiptItemAssigneesRefs)
                        await $_getPrefetchedDataByColumns<
                          PersonRow,
                          $PeopleTable,
                          ReceiptItemAssigneeRow,
                          $ReceiptItemAssigneesTable
                        >(
                          currentTable: table,
                          referencedTable: $$PeopleTableReferences
                              ._receiptItemAssigneesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$PeopleTableReferences(
                                db,
                                table,
                                p0,
                              ).receiptItemAssigneesRefs,
                          currentColumn: 'uuid',
                          referencedColumn: 'person_uuid',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$PeopleTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $PeopleTable,
      PersonRow,
      $$PeopleTableFilterComposer,
      $$PeopleTableOrderingComposer,
      $$PeopleTableAnnotationComposer,
      $$PeopleTableCreateCompanionBuilder,
      $$PeopleTableUpdateCompanionBuilder,
      (PersonRow, $$PeopleTableReferences),
      PersonRow,
      PrefetchHooks Function({
        bool postingsRefs,
        bool personContactsRefs,
        bool personChannelsRefs,
        bool receiptItemAssigneesRefs,
      })
    >;
typedef $$PostingsTableCreateCompanionBuilder = PostingsCompanion Function({
  required String uuid,
  Value<String> ownerId,
  Value<int> syncSeq,
  required int updatedAt,
  Value<int?> deletedAt,
  Value<String> syncScope,
  required String entryUuid,
  required String accountUuid,
  Value<String?> personUuid,
  Value<int> debitMinor,
  Value<int> creditMinor,
  required String currencyCode,
  Value<String?> dueDate,
  Value<int> rowid,
});
typedef $$PostingsTableUpdateCompanionBuilder = PostingsCompanion Function({
  Value<String> uuid,
  Value<String> ownerId,
  Value<int> syncSeq,
  Value<int> updatedAt,
  Value<int?> deletedAt,
  Value<String> syncScope,
  Value<String> entryUuid,
  Value<String> accountUuid,
  Value<String?> personUuid,
  Value<int> debitMinor,
  Value<int> creditMinor,
  Value<String> currencyCode,
  Value<String?> dueDate,
  Value<int> rowid,
});

final class $$PostingsTableReferences
    extends BaseReferences<_$AppDatabase, $PostingsTable, PostingRow> {
  $$PostingsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $EntriesTable _entryUuidTable(_$AppDatabase db) =>
      db.entries.createAlias('postings__entry_uuid__entries__uuid');

  $$EntriesTableProcessedTableManager get entryUuid {
    final $_column = $_itemColumn<String>('entry_uuid')!;

    final manager = $$EntriesTableTableManager(
      $_db,
      $_db.entries,
    ).filter((f) => f.uuid.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_entryUuidTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $AccountsTable _accountUuidTable(_$AppDatabase db) =>
      db.accounts.createAlias('postings__account_uuid__accounts__uuid');

  $$AccountsTableProcessedTableManager get accountUuid {
    final $_column = $_itemColumn<String>('account_uuid')!;

    final manager = $$AccountsTableTableManager(
      $_db,
      $_db.accounts,
    ).filter((f) => f.uuid.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_accountUuidTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $PeopleTable _personUuidTable(_$AppDatabase db) =>
      db.people.createAlias('postings__person_uuid__people__uuid');

  $$PeopleTableProcessedTableManager? get personUuid {
    final $_column = $_itemColumn<String>('person_uuid');
    if ($_column == null) return null;
    final manager = $$PeopleTableTableManager(
      $_db,
      $_db.people,
    ).filter((f) => f.uuid.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_personUuidTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $CurrenciesTable _currencyCodeTable(_$AppDatabase db) =>
      db.currencies.createAlias('postings__currency_code__currencies__code');

  $$CurrenciesTableProcessedTableManager get currencyCode {
    final $_column = $_itemColumn<String>('currency_code')!;

    final manager = $$CurrenciesTableTableManager(
      $_db,
      $_db.currencies,
    ).filter((f) => f.code.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_currencyCodeTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<$PostingTagsTable, List<PostingTagRow>>
  _postingTagsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.postingTags,
    aliasName: 'postings__uuid__posting_tags__posting_uuid',
  );

  $$PostingTagsTableProcessedTableManager get postingTagsRefs {
    final manager = $$PostingTagsTableTableManager($_db, $_db.postingTags)
        .filter(
          (f) => f.postingUuid.uuid.sqlEquals($_itemColumn<String>('uuid')!),
        );

    final cache = $_typedResult.readTableOrNull(_postingTagsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$ReconciliationsTable, List<ReconciliationRow>>
  _debitReconciliationsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.reconciliations,
    aliasName: 'postings__uuid__reconciliations__debit_posting_uuid',
  );

  $$ReconciliationsTableProcessedTableManager get debitReconciliations {
    final manager =
        $$ReconciliationsTableTableManager($_db, $_db.reconciliations).filter(
          (f) =>
              f.debitPostingUuid.uuid.sqlEquals($_itemColumn<String>('uuid')!),
        );

    final cache = $_typedResult.readTableOrNull(
      _debitReconciliationsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$ReconciliationsTable, List<ReconciliationRow>>
  _creditReconciliationsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.reconciliations,
        aliasName: 'postings__uuid__reconciliations__credit_posting_uuid',
      );

  $$ReconciliationsTableProcessedTableManager get creditReconciliations {
    final manager =
        $$ReconciliationsTableTableManager($_db, $_db.reconciliations).filter(
          (f) =>
              f.creditPostingUuid.uuid.sqlEquals($_itemColumn<String>('uuid')!),
        );

    final cache = $_typedResult.readTableOrNull(
      _creditReconciliationsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$PostingsTableFilterComposer
    extends Composer<_$AppDatabase, $PostingsTable> {
  $$PostingsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ownerId => $composableBuilder(
    column: $table.ownerId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get syncSeq => $composableBuilder(
    column: $table.syncSeq,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get syncScope => $composableBuilder(
    column: $table.syncScope,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get debitMinor => $composableBuilder(
    column: $table.debitMinor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get creditMinor => $composableBuilder(
    column: $table.creditMinor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get dueDate => $composableBuilder(
    column: $table.dueDate,
    builder: (column) => ColumnFilters(column),
  );

  $$EntriesTableFilterComposer get entryUuid {
    final $$EntriesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.entryUuid,
      referencedTable: $db.entries,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$EntriesTableFilterComposer(
            $db: $db,
            $table: $db.entries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$AccountsTableFilterComposer get accountUuid {
    final $$AccountsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.accountUuid,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableFilterComposer(
            $db: $db,
            $table: $db.accounts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$PeopleTableFilterComposer get personUuid {
    final $$PeopleTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.personUuid,
      referencedTable: $db.people,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PeopleTableFilterComposer(
            $db: $db,
            $table: $db.people,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$CurrenciesTableFilterComposer get currencyCode {
    final $$CurrenciesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.currencyCode,
      referencedTable: $db.currencies,
      getReferencedColumn: (t) => t.code,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CurrenciesTableFilterComposer(
            $db: $db,
            $table: $db.currencies,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> postingTagsRefs(
    Expression<bool> Function($$PostingTagsTableFilterComposer f) f,
  ) {
    final $$PostingTagsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.postingTags,
      getReferencedColumn: (t) => t.postingUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PostingTagsTableFilterComposer(
            $db: $db,
            $table: $db.postingTags,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> debitReconciliations(
    Expression<bool> Function($$ReconciliationsTableFilterComposer f) f,
  ) {
    final $$ReconciliationsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.reconciliations,
      getReferencedColumn: (t) => t.debitPostingUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ReconciliationsTableFilterComposer(
            $db: $db,
            $table: $db.reconciliations,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> creditReconciliations(
    Expression<bool> Function($$ReconciliationsTableFilterComposer f) f,
  ) {
    final $$ReconciliationsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.reconciliations,
      getReferencedColumn: (t) => t.creditPostingUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ReconciliationsTableFilterComposer(
            $db: $db,
            $table: $db.reconciliations,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$PostingsTableOrderingComposer
    extends Composer<_$AppDatabase, $PostingsTable> {
  $$PostingsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ownerId => $composableBuilder(
    column: $table.ownerId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get syncSeq => $composableBuilder(
    column: $table.syncSeq,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get syncScope => $composableBuilder(
    column: $table.syncScope,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get debitMinor => $composableBuilder(
    column: $table.debitMinor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get creditMinor => $composableBuilder(
    column: $table.creditMinor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get dueDate => $composableBuilder(
    column: $table.dueDate,
    builder: (column) => ColumnOrderings(column),
  );

  $$EntriesTableOrderingComposer get entryUuid {
    final $$EntriesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.entryUuid,
      referencedTable: $db.entries,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$EntriesTableOrderingComposer(
            $db: $db,
            $table: $db.entries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$AccountsTableOrderingComposer get accountUuid {
    final $$AccountsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.accountUuid,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableOrderingComposer(
            $db: $db,
            $table: $db.accounts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$PeopleTableOrderingComposer get personUuid {
    final $$PeopleTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.personUuid,
      referencedTable: $db.people,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PeopleTableOrderingComposer(
            $db: $db,
            $table: $db.people,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$CurrenciesTableOrderingComposer get currencyCode {
    final $$CurrenciesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.currencyCode,
      referencedTable: $db.currencies,
      getReferencedColumn: (t) => t.code,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CurrenciesTableOrderingComposer(
            $db: $db,
            $table: $db.currencies,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$PostingsTableAnnotationComposer
    extends Composer<_$AppDatabase, $PostingsTable> {
  $$PostingsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uuid =>
      $composableBuilder(column: $table.uuid, builder: (column) => column);

  GeneratedColumn<String> get ownerId =>
      $composableBuilder(column: $table.ownerId, builder: (column) => column);

  GeneratedColumn<int> get syncSeq =>
      $composableBuilder(column: $table.syncSeq, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<String> get syncScope =>
      $composableBuilder(column: $table.syncScope, builder: (column) => column);

  GeneratedColumn<int> get debitMinor => $composableBuilder(
    column: $table.debitMinor,
    builder: (column) => column,
  );

  GeneratedColumn<int> get creditMinor => $composableBuilder(
    column: $table.creditMinor,
    builder: (column) => column,
  );

  GeneratedColumn<String> get dueDate =>
      $composableBuilder(column: $table.dueDate, builder: (column) => column);

  $$EntriesTableAnnotationComposer get entryUuid {
    final $$EntriesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.entryUuid,
      referencedTable: $db.entries,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$EntriesTableAnnotationComposer(
            $db: $db,
            $table: $db.entries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$AccountsTableAnnotationComposer get accountUuid {
    final $$AccountsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.accountUuid,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableAnnotationComposer(
            $db: $db,
            $table: $db.accounts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$PeopleTableAnnotationComposer get personUuid {
    final $$PeopleTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.personUuid,
      referencedTable: $db.people,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PeopleTableAnnotationComposer(
            $db: $db,
            $table: $db.people,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$CurrenciesTableAnnotationComposer get currencyCode {
    final $$CurrenciesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.currencyCode,
      referencedTable: $db.currencies,
      getReferencedColumn: (t) => t.code,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CurrenciesTableAnnotationComposer(
            $db: $db,
            $table: $db.currencies,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> postingTagsRefs<T extends Object>(
    Expression<T> Function($$PostingTagsTableAnnotationComposer a) f,
  ) {
    final $$PostingTagsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.postingTags,
      getReferencedColumn: (t) => t.postingUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PostingTagsTableAnnotationComposer(
            $db: $db,
            $table: $db.postingTags,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> debitReconciliations<T extends Object>(
    Expression<T> Function($$ReconciliationsTableAnnotationComposer a) f,
  ) {
    final $$ReconciliationsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.reconciliations,
      getReferencedColumn: (t) => t.debitPostingUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ReconciliationsTableAnnotationComposer(
            $db: $db,
            $table: $db.reconciliations,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> creditReconciliations<T extends Object>(
    Expression<T> Function($$ReconciliationsTableAnnotationComposer a) f,
  ) {
    final $$ReconciliationsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.reconciliations,
      getReferencedColumn: (t) => t.creditPostingUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ReconciliationsTableAnnotationComposer(
            $db: $db,
            $table: $db.reconciliations,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$PostingsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $PostingsTable,
          PostingRow,
          $$PostingsTableFilterComposer,
          $$PostingsTableOrderingComposer,
          $$PostingsTableAnnotationComposer,
          $$PostingsTableCreateCompanionBuilder,
          $$PostingsTableUpdateCompanionBuilder,
          (PostingRow, $$PostingsTableReferences),
          PostingRow,
          PrefetchHooks Function({
            bool entryUuid,
            bool accountUuid,
            bool personUuid,
            bool currencyCode,
            bool postingTagsRefs,
            bool debitReconciliations,
            bool creditReconciliations,
          })
        > {
  $$PostingsTableTableManager(_$AppDatabase db, $PostingsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PostingsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PostingsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PostingsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> uuid = const Value.absent(),
                Value<String> ownerId = const Value.absent(),
                Value<int> syncSeq = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<String> syncScope = const Value.absent(),
                Value<String> entryUuid = const Value.absent(),
                Value<String> accountUuid = const Value.absent(),
                Value<String?> personUuid = const Value.absent(),
                Value<int> debitMinor = const Value.absent(),
                Value<int> creditMinor = const Value.absent(),
                Value<String> currencyCode = const Value.absent(),
                Value<String?> dueDate = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PostingsCompanion(
                uuid: uuid,
                ownerId: ownerId,
                syncSeq: syncSeq,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                syncScope: syncScope,
                entryUuid: entryUuid,
                accountUuid: accountUuid,
                personUuid: personUuid,
                debitMinor: debitMinor,
                creditMinor: creditMinor,
                currencyCode: currencyCode,
                dueDate: dueDate,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String uuid,
                Value<String> ownerId = const Value.absent(),
                Value<int> syncSeq = const Value.absent(),
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                Value<String> syncScope = const Value.absent(),
                required String entryUuid,
                required String accountUuid,
                Value<String?> personUuid = const Value.absent(),
                Value<int> debitMinor = const Value.absent(),
                Value<int> creditMinor = const Value.absent(),
                required String currencyCode,
                Value<String?> dueDate = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PostingsCompanion.insert(
                uuid: uuid,
                ownerId: ownerId,
                syncSeq: syncSeq,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                syncScope: syncScope,
                entryUuid: entryUuid,
                accountUuid: accountUuid,
                personUuid: personUuid,
                debitMinor: debitMinor,
                creditMinor: creditMinor,
                currencyCode: currencyCode,
                dueDate: dueDate,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$PostingsTable, PostingRow>(table),
                  $$PostingsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                entryUuid = false,
                accountUuid = false,
                personUuid = false,
                currencyCode = false,
                postingTagsRefs = false,
                debitReconciliations = false,
                creditReconciliations = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (postingTagsRefs) db.postingTags,
                    if (debitReconciliations) db.reconciliations,
                    if (creditReconciliations) db.reconciliations,
                  ],
                  addJoins:
                      <
                        T extends TableManagerState<
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic
                        >
                      >(state) {
                        if (entryUuid) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.entryUuid,
                            referencedTable: $$PostingsTableReferences
                                ._entryUuidTable(db),
                            referencedColumn: $$PostingsTableReferences
                                ._entryUuidTable(db)
                                .uuid,
                          ) as T;
                        }
                        if (accountUuid) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.accountUuid,
                            referencedTable: $$PostingsTableReferences
                                ._accountUuidTable(db),
                            referencedColumn: $$PostingsTableReferences
                                ._accountUuidTable(db)
                                .uuid,
                          ) as T;
                        }
                        if (personUuid) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.personUuid,
                            referencedTable: $$PostingsTableReferences
                                ._personUuidTable(db),
                            referencedColumn: $$PostingsTableReferences
                                ._personUuidTable(db)
                                .uuid,
                          ) as T;
                        }
                        if (currencyCode) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.currencyCode,
                            referencedTable: $$PostingsTableReferences
                                ._currencyCodeTable(db),
                            referencedColumn: $$PostingsTableReferences
                                ._currencyCodeTable(db)
                                .code,
                          ) as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (postingTagsRefs)
                        await $_getPrefetchedDataByColumns<
                          PostingRow,
                          $PostingsTable,
                          PostingTagRow,
                          $PostingTagsTable
                        >(
                          currentTable: table,
                          referencedTable: $$PostingsTableReferences
                              ._postingTagsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$PostingsTableReferences(
                                db,
                                table,
                                p0,
                              ).postingTagsRefs,
                          currentColumn: 'uuid',
                          referencedColumn: 'posting_uuid',
                          typedResults: items,
                        ),
                      if (debitReconciliations)
                        await $_getPrefetchedDataByColumns<
                          PostingRow,
                          $PostingsTable,
                          ReconciliationRow,
                          $ReconciliationsTable
                        >(
                          currentTable: table,
                          referencedTable: $$PostingsTableReferences
                              ._debitReconciliationsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$PostingsTableReferences(
                                db,
                                table,
                                p0,
                              ).debitReconciliations,
                          currentColumn: 'uuid',
                          referencedColumn: 'debit_posting_uuid',
                          typedResults: items,
                        ),
                      if (creditReconciliations)
                        await $_getPrefetchedDataByColumns<
                          PostingRow,
                          $PostingsTable,
                          ReconciliationRow,
                          $ReconciliationsTable
                        >(
                          currentTable: table,
                          referencedTable: $$PostingsTableReferences
                              ._creditReconciliationsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$PostingsTableReferences(
                                db,
                                table,
                                p0,
                              ).creditReconciliations,
                          currentColumn: 'uuid',
                          referencedColumn: 'credit_posting_uuid',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$PostingsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $PostingsTable,
      PostingRow,
      $$PostingsTableFilterComposer,
      $$PostingsTableOrderingComposer,
      $$PostingsTableAnnotationComposer,
      $$PostingsTableCreateCompanionBuilder,
      $$PostingsTableUpdateCompanionBuilder,
      (PostingRow, $$PostingsTableReferences),
      PostingRow,
      PrefetchHooks Function({
        bool entryUuid,
        bool accountUuid,
        bool personUuid,
        bool currencyCode,
        bool postingTagsRefs,
        bool debitReconciliations,
        bool creditReconciliations,
      })
    >;
typedef $$PostingTagsTableCreateCompanionBuilder =
    PostingTagsCompanion Function({
      required String postingUuid,
      required String tagUuid,
      Value<int> rowid,
    });
typedef $$PostingTagsTableUpdateCompanionBuilder =
    PostingTagsCompanion Function({
      Value<String> postingUuid,
      Value<String> tagUuid,
      Value<int> rowid,
    });

final class $$PostingTagsTableReferences
    extends BaseReferences<_$AppDatabase, $PostingTagsTable, PostingTagRow> {
  $$PostingTagsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $PostingsTable _postingUuidTable(_$AppDatabase db) =>
      db.postings.createAlias('posting_tags__posting_uuid__postings__uuid');

  $$PostingsTableProcessedTableManager get postingUuid {
    final $_column = $_itemColumn<String>('posting_uuid')!;

    final manager = $$PostingsTableTableManager(
      $_db,
      $_db.postings,
    ).filter((f) => f.uuid.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_postingUuidTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $LedgerTagsTable _tagUuidTable(_$AppDatabase db) =>
      db.ledgerTags.createAlias('posting_tags__tag_uuid__ledger_tags__uuid');

  $$LedgerTagsTableProcessedTableManager get tagUuid {
    final $_column = $_itemColumn<String>('tag_uuid')!;

    final manager = $$LedgerTagsTableTableManager(
      $_db,
      $_db.ledgerTags,
    ).filter((f) => f.uuid.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_tagUuidTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$PostingTagsTableFilterComposer
    extends Composer<_$AppDatabase, $PostingTagsTable> {
  $$PostingTagsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  $$PostingsTableFilterComposer get postingUuid {
    final $$PostingsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.postingUuid,
      referencedTable: $db.postings,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PostingsTableFilterComposer(
            $db: $db,
            $table: $db.postings,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$LedgerTagsTableFilterComposer get tagUuid {
    final $$LedgerTagsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.tagUuid,
      referencedTable: $db.ledgerTags,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$LedgerTagsTableFilterComposer(
            $db: $db,
            $table: $db.ledgerTags,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$PostingTagsTableOrderingComposer
    extends Composer<_$AppDatabase, $PostingTagsTable> {
  $$PostingTagsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  $$PostingsTableOrderingComposer get postingUuid {
    final $$PostingsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.postingUuid,
      referencedTable: $db.postings,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PostingsTableOrderingComposer(
            $db: $db,
            $table: $db.postings,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$LedgerTagsTableOrderingComposer get tagUuid {
    final $$LedgerTagsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.tagUuid,
      referencedTable: $db.ledgerTags,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$LedgerTagsTableOrderingComposer(
            $db: $db,
            $table: $db.ledgerTags,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$PostingTagsTableAnnotationComposer
    extends Composer<_$AppDatabase, $PostingTagsTable> {
  $$PostingTagsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  $$PostingsTableAnnotationComposer get postingUuid {
    final $$PostingsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.postingUuid,
      referencedTable: $db.postings,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PostingsTableAnnotationComposer(
            $db: $db,
            $table: $db.postings,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$LedgerTagsTableAnnotationComposer get tagUuid {
    final $$LedgerTagsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.tagUuid,
      referencedTable: $db.ledgerTags,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$LedgerTagsTableAnnotationComposer(
            $db: $db,
            $table: $db.ledgerTags,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$PostingTagsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $PostingTagsTable,
          PostingTagRow,
          $$PostingTagsTableFilterComposer,
          $$PostingTagsTableOrderingComposer,
          $$PostingTagsTableAnnotationComposer,
          $$PostingTagsTableCreateCompanionBuilder,
          $$PostingTagsTableUpdateCompanionBuilder,
          (PostingTagRow, $$PostingTagsTableReferences),
          PostingTagRow,
          PrefetchHooks Function({bool postingUuid, bool tagUuid})
        > {
  $$PostingTagsTableTableManager(_$AppDatabase db, $PostingTagsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PostingTagsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PostingTagsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PostingTagsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> postingUuid = const Value.absent(),
                Value<String> tagUuid = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PostingTagsCompanion(
                postingUuid: postingUuid,
                tagUuid: tagUuid,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String postingUuid,
                required String tagUuid,
                Value<int> rowid = const Value.absent(),
              }) => PostingTagsCompanion.insert(
                postingUuid: postingUuid,
                tagUuid: tagUuid,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$PostingTagsTable, PostingTagRow>(table),
                  $$PostingTagsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({postingUuid = false, tagUuid = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (postingUuid) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.postingUuid,
                        referencedTable: $$PostingTagsTableReferences
                            ._postingUuidTable(db),
                        referencedColumn: $$PostingTagsTableReferences
                            ._postingUuidTable(db)
                            .uuid,
                      ) as T;
                    }
                    if (tagUuid) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.tagUuid,
                        referencedTable: $$PostingTagsTableReferences
                            ._tagUuidTable(db),
                        referencedColumn: $$PostingTagsTableReferences
                            ._tagUuidTable(db)
                            .uuid,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$PostingTagsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $PostingTagsTable,
      PostingTagRow,
      $$PostingTagsTableFilterComposer,
      $$PostingTagsTableOrderingComposer,
      $$PostingTagsTableAnnotationComposer,
      $$PostingTagsTableCreateCompanionBuilder,
      $$PostingTagsTableUpdateCompanionBuilder,
      (PostingTagRow, $$PostingTagsTableReferences),
      PostingTagRow,
      PrefetchHooks Function({bool postingUuid, bool tagUuid})
    >;
typedef $$ScheduleCadencesTableCreateCompanionBuilder =
    ScheduleCadencesCompanion Function({
      required String uuid,
      Value<String> ownerId,
      Value<int> syncSeq,
      required int updatedAt,
      Value<int?> deletedAt,
      Value<String> syncScope,
      required String name,
      required String intervalUnit,
      Value<int> intervalCount,
      Value<String?> dayOfMonthSpec,
      Value<bool> active,
      Value<int> rowid,
    });
typedef $$ScheduleCadencesTableUpdateCompanionBuilder =
    ScheduleCadencesCompanion Function({
      Value<String> uuid,
      Value<String> ownerId,
      Value<int> syncSeq,
      Value<int> updatedAt,
      Value<int?> deletedAt,
      Value<String> syncScope,
      Value<String> name,
      Value<String> intervalUnit,
      Value<int> intervalCount,
      Value<String?> dayOfMonthSpec,
      Value<bool> active,
      Value<int> rowid,
    });

final class $$ScheduleCadencesTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $ScheduleCadencesTable,
          ScheduleCadenceRow
        > {
  $$ScheduleCadencesTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static MultiTypedResultKey<$SchedulesTable, List<ScheduleRow>>
  _schedulesRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.schedules,
    aliasName: 'schedule_cadences__uuid__schedules__cadence_uuid',
  );

  $$SchedulesTableProcessedTableManager get schedulesRefs {
    final manager = $$SchedulesTableTableManager($_db, $_db.schedules).filter(
      (f) => f.cadenceUuid.uuid.sqlEquals($_itemColumn<String>('uuid')!),
    );

    final cache = $_typedResult.readTableOrNull(_schedulesRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$ScheduleCadencesTableFilterComposer
    extends Composer<_$AppDatabase, $ScheduleCadencesTable> {
  $$ScheduleCadencesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ownerId => $composableBuilder(
    column: $table.ownerId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get syncSeq => $composableBuilder(
    column: $table.syncSeq,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get syncScope => $composableBuilder(
    column: $table.syncScope,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get intervalUnit => $composableBuilder(
    column: $table.intervalUnit,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get intervalCount => $composableBuilder(
    column: $table.intervalCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get dayOfMonthSpec => $composableBuilder(
    column: $table.dayOfMonthSpec,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get active => $composableBuilder(
    column: $table.active,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> schedulesRefs(
    Expression<bool> Function($$SchedulesTableFilterComposer f) f,
  ) {
    final $$SchedulesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.schedules,
      getReferencedColumn: (t) => t.cadenceUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SchedulesTableFilterComposer(
            $db: $db,
            $table: $db.schedules,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ScheduleCadencesTableOrderingComposer
    extends Composer<_$AppDatabase, $ScheduleCadencesTable> {
  $$ScheduleCadencesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ownerId => $composableBuilder(
    column: $table.ownerId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get syncSeq => $composableBuilder(
    column: $table.syncSeq,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get syncScope => $composableBuilder(
    column: $table.syncScope,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get intervalUnit => $composableBuilder(
    column: $table.intervalUnit,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get intervalCount => $composableBuilder(
    column: $table.intervalCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get dayOfMonthSpec => $composableBuilder(
    column: $table.dayOfMonthSpec,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get active => $composableBuilder(
    column: $table.active,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ScheduleCadencesTableAnnotationComposer
    extends Composer<_$AppDatabase, $ScheduleCadencesTable> {
  $$ScheduleCadencesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uuid =>
      $composableBuilder(column: $table.uuid, builder: (column) => column);

  GeneratedColumn<String> get ownerId =>
      $composableBuilder(column: $table.ownerId, builder: (column) => column);

  GeneratedColumn<int> get syncSeq =>
      $composableBuilder(column: $table.syncSeq, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<String> get syncScope =>
      $composableBuilder(column: $table.syncScope, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get intervalUnit => $composableBuilder(
    column: $table.intervalUnit,
    builder: (column) => column,
  );

  GeneratedColumn<int> get intervalCount => $composableBuilder(
    column: $table.intervalCount,
    builder: (column) => column,
  );

  GeneratedColumn<String> get dayOfMonthSpec => $composableBuilder(
    column: $table.dayOfMonthSpec,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get active =>
      $composableBuilder(column: $table.active, builder: (column) => column);

  Expression<T> schedulesRefs<T extends Object>(
    Expression<T> Function($$SchedulesTableAnnotationComposer a) f,
  ) {
    final $$SchedulesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.schedules,
      getReferencedColumn: (t) => t.cadenceUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SchedulesTableAnnotationComposer(
            $db: $db,
            $table: $db.schedules,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ScheduleCadencesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ScheduleCadencesTable,
          ScheduleCadenceRow,
          $$ScheduleCadencesTableFilterComposer,
          $$ScheduleCadencesTableOrderingComposer,
          $$ScheduleCadencesTableAnnotationComposer,
          $$ScheduleCadencesTableCreateCompanionBuilder,
          $$ScheduleCadencesTableUpdateCompanionBuilder,
          (ScheduleCadenceRow, $$ScheduleCadencesTableReferences),
          ScheduleCadenceRow,
          PrefetchHooks Function({bool schedulesRefs})
        > {
  $$ScheduleCadencesTableTableManager(
    _$AppDatabase db,
    $ScheduleCadencesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ScheduleCadencesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ScheduleCadencesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ScheduleCadencesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> uuid = const Value.absent(),
                Value<String> ownerId = const Value.absent(),
                Value<int> syncSeq = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<String> syncScope = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> intervalUnit = const Value.absent(),
                Value<int> intervalCount = const Value.absent(),
                Value<String?> dayOfMonthSpec = const Value.absent(),
                Value<bool> active = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ScheduleCadencesCompanion(
                uuid: uuid,
                ownerId: ownerId,
                syncSeq: syncSeq,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                syncScope: syncScope,
                name: name,
                intervalUnit: intervalUnit,
                intervalCount: intervalCount,
                dayOfMonthSpec: dayOfMonthSpec,
                active: active,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String uuid,
                Value<String> ownerId = const Value.absent(),
                Value<int> syncSeq = const Value.absent(),
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                Value<String> syncScope = const Value.absent(),
                required String name,
                required String intervalUnit,
                Value<int> intervalCount = const Value.absent(),
                Value<String?> dayOfMonthSpec = const Value.absent(),
                Value<bool> active = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ScheduleCadencesCompanion.insert(
                uuid: uuid,
                ownerId: ownerId,
                syncSeq: syncSeq,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                syncScope: syncScope,
                name: name,
                intervalUnit: intervalUnit,
                intervalCount: intervalCount,
                dayOfMonthSpec: dayOfMonthSpec,
                active: active,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ScheduleCadencesTable, ScheduleCadenceRow>(
                    table,
                  ),
                  $$ScheduleCadencesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({schedulesRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [if (schedulesRefs) db.schedules],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (schedulesRefs)
                    await $_getPrefetchedDataByColumns<
                      ScheduleCadenceRow,
                      $ScheduleCadencesTable,
                      ScheduleRow,
                      $SchedulesTable
                    >(
                      currentTable: table,
                      referencedTable: $$ScheduleCadencesTableReferences
                          ._schedulesRefsTable(db),
                      managerFromTypedResult: (p0) =>
                          $$ScheduleCadencesTableReferences(
                            db,
                            table,
                            p0,
                          ).schedulesRefs,
                      currentColumn: 'uuid',
                      referencedColumn: 'cadence_uuid',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$ScheduleCadencesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ScheduleCadencesTable,
      ScheduleCadenceRow,
      $$ScheduleCadencesTableFilterComposer,
      $$ScheduleCadencesTableOrderingComposer,
      $$ScheduleCadencesTableAnnotationComposer,
      $$ScheduleCadencesTableCreateCompanionBuilder,
      $$ScheduleCadencesTableUpdateCompanionBuilder,
      (ScheduleCadenceRow, $$ScheduleCadencesTableReferences),
      ScheduleCadenceRow,
      PrefetchHooks Function({bool schedulesRefs})
    >;
typedef $$PersonContactsTableCreateCompanionBuilder =
    PersonContactsCompanion Function({
      required String uuid,
      Value<String> ownerId,
      Value<int> syncSeq,
      required int updatedAt,
      Value<int?> deletedAt,
      Value<String> syncScope,
      required String personUuid,
      required String label,
      Value<String?> phone,
      Value<String?> email,
      Value<bool> isPrimary,
      Value<int> rowid,
    });
typedef $$PersonContactsTableUpdateCompanionBuilder =
    PersonContactsCompanion Function({
      Value<String> uuid,
      Value<String> ownerId,
      Value<int> syncSeq,
      Value<int> updatedAt,
      Value<int?> deletedAt,
      Value<String> syncScope,
      Value<String> personUuid,
      Value<String> label,
      Value<String?> phone,
      Value<String?> email,
      Value<bool> isPrimary,
      Value<int> rowid,
    });

final class $$PersonContactsTableReferences
    extends
        BaseReferences<_$AppDatabase, $PersonContactsTable, PersonContactRow> {
  $$PersonContactsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $PeopleTable _personUuidTable(_$AppDatabase db) =>
      db.people.createAlias('person_contacts__person_uuid__people__uuid');

  $$PeopleTableProcessedTableManager get personUuid {
    final $_column = $_itemColumn<String>('person_uuid')!;

    final manager = $$PeopleTableTableManager(
      $_db,
      $_db.people,
    ).filter((f) => f.uuid.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_personUuidTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$PersonContactsTableFilterComposer
    extends Composer<_$AppDatabase, $PersonContactsTable> {
  $$PersonContactsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ownerId => $composableBuilder(
    column: $table.ownerId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get syncSeq => $composableBuilder(
    column: $table.syncSeq,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get syncScope => $composableBuilder(
    column: $table.syncScope,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get label => $composableBuilder(
    column: $table.label,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get phone => $composableBuilder(
    column: $table.phone,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get email => $composableBuilder(
    column: $table.email,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isPrimary => $composableBuilder(
    column: $table.isPrimary,
    builder: (column) => ColumnFilters(column),
  );

  $$PeopleTableFilterComposer get personUuid {
    final $$PeopleTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.personUuid,
      referencedTable: $db.people,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PeopleTableFilterComposer(
            $db: $db,
            $table: $db.people,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$PersonContactsTableOrderingComposer
    extends Composer<_$AppDatabase, $PersonContactsTable> {
  $$PersonContactsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ownerId => $composableBuilder(
    column: $table.ownerId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get syncSeq => $composableBuilder(
    column: $table.syncSeq,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get syncScope => $composableBuilder(
    column: $table.syncScope,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get label => $composableBuilder(
    column: $table.label,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get phone => $composableBuilder(
    column: $table.phone,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get email => $composableBuilder(
    column: $table.email,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isPrimary => $composableBuilder(
    column: $table.isPrimary,
    builder: (column) => ColumnOrderings(column),
  );

  $$PeopleTableOrderingComposer get personUuid {
    final $$PeopleTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.personUuid,
      referencedTable: $db.people,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PeopleTableOrderingComposer(
            $db: $db,
            $table: $db.people,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$PersonContactsTableAnnotationComposer
    extends Composer<_$AppDatabase, $PersonContactsTable> {
  $$PersonContactsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uuid =>
      $composableBuilder(column: $table.uuid, builder: (column) => column);

  GeneratedColumn<String> get ownerId =>
      $composableBuilder(column: $table.ownerId, builder: (column) => column);

  GeneratedColumn<int> get syncSeq =>
      $composableBuilder(column: $table.syncSeq, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<String> get syncScope =>
      $composableBuilder(column: $table.syncScope, builder: (column) => column);

  GeneratedColumn<String> get label =>
      $composableBuilder(column: $table.label, builder: (column) => column);

  GeneratedColumn<String> get phone =>
      $composableBuilder(column: $table.phone, builder: (column) => column);

  GeneratedColumn<String> get email =>
      $composableBuilder(column: $table.email, builder: (column) => column);

  GeneratedColumn<bool> get isPrimary =>
      $composableBuilder(column: $table.isPrimary, builder: (column) => column);

  $$PeopleTableAnnotationComposer get personUuid {
    final $$PeopleTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.personUuid,
      referencedTable: $db.people,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PeopleTableAnnotationComposer(
            $db: $db,
            $table: $db.people,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$PersonContactsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $PersonContactsTable,
          PersonContactRow,
          $$PersonContactsTableFilterComposer,
          $$PersonContactsTableOrderingComposer,
          $$PersonContactsTableAnnotationComposer,
          $$PersonContactsTableCreateCompanionBuilder,
          $$PersonContactsTableUpdateCompanionBuilder,
          (PersonContactRow, $$PersonContactsTableReferences),
          PersonContactRow,
          PrefetchHooks Function({bool personUuid})
        > {
  $$PersonContactsTableTableManager(
    _$AppDatabase db,
    $PersonContactsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PersonContactsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PersonContactsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PersonContactsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> uuid = const Value.absent(),
                Value<String> ownerId = const Value.absent(),
                Value<int> syncSeq = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<String> syncScope = const Value.absent(),
                Value<String> personUuid = const Value.absent(),
                Value<String> label = const Value.absent(),
                Value<String?> phone = const Value.absent(),
                Value<String?> email = const Value.absent(),
                Value<bool> isPrimary = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PersonContactsCompanion(
                uuid: uuid,
                ownerId: ownerId,
                syncSeq: syncSeq,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                syncScope: syncScope,
                personUuid: personUuid,
                label: label,
                phone: phone,
                email: email,
                isPrimary: isPrimary,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String uuid,
                Value<String> ownerId = const Value.absent(),
                Value<int> syncSeq = const Value.absent(),
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                Value<String> syncScope = const Value.absent(),
                required String personUuid,
                required String label,
                Value<String?> phone = const Value.absent(),
                Value<String?> email = const Value.absent(),
                Value<bool> isPrimary = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PersonContactsCompanion.insert(
                uuid: uuid,
                ownerId: ownerId,
                syncSeq: syncSeq,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                syncScope: syncScope,
                personUuid: personUuid,
                label: label,
                phone: phone,
                email: email,
                isPrimary: isPrimary,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$PersonContactsTable, PersonContactRow>(table),
                  $$PersonContactsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({personUuid = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (personUuid) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.personUuid,
                        referencedTable: $$PersonContactsTableReferences
                            ._personUuidTable(db),
                        referencedColumn: $$PersonContactsTableReferences
                            ._personUuidTable(db)
                            .uuid,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$PersonContactsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $PersonContactsTable,
      PersonContactRow,
      $$PersonContactsTableFilterComposer,
      $$PersonContactsTableOrderingComposer,
      $$PersonContactsTableAnnotationComposer,
      $$PersonContactsTableCreateCompanionBuilder,
      $$PersonContactsTableUpdateCompanionBuilder,
      (PersonContactRow, $$PersonContactsTableReferences),
      PersonContactRow,
      PrefetchHooks Function({bool personUuid})
    >;
typedef $$PersonChannelsTableCreateCompanionBuilder =
    PersonChannelsCompanion Function({
      required String uuid,
      Value<String> ownerId,
      Value<int> syncSeq,
      required int updatedAt,
      Value<int?> deletedAt,
      Value<String> syncScope,
      required String personUuid,
      required String providerUuid,
      required String accountNumber,
      Value<String?> accountName,
      Value<String?> senderAlias,
      Value<int> rowid,
    });
typedef $$PersonChannelsTableUpdateCompanionBuilder =
    PersonChannelsCompanion Function({
      Value<String> uuid,
      Value<String> ownerId,
      Value<int> syncSeq,
      Value<int> updatedAt,
      Value<int?> deletedAt,
      Value<String> syncScope,
      Value<String> personUuid,
      Value<String> providerUuid,
      Value<String> accountNumber,
      Value<String?> accountName,
      Value<String?> senderAlias,
      Value<int> rowid,
    });

final class $$PersonChannelsTableReferences
    extends
        BaseReferences<_$AppDatabase, $PersonChannelsTable, PersonChannelRow> {
  $$PersonChannelsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $PeopleTable _personUuidTable(_$AppDatabase db) =>
      db.people.createAlias('person_channels__person_uuid__people__uuid');

  $$PeopleTableProcessedTableManager get personUuid {
    final $_column = $_itemColumn<String>('person_uuid')!;

    final manager = $$PeopleTableTableManager(
      $_db,
      $_db.people,
    ).filter((f) => f.uuid.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_personUuidTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $ProvidersTable _providerUuidTable(_$AppDatabase db) => db.providers
      .createAlias('person_channels__provider_uuid__providers__uuid');

  $$ProvidersTableProcessedTableManager get providerUuid {
    final $_column = $_itemColumn<String>('provider_uuid')!;

    final manager = $$ProvidersTableTableManager(
      $_db,
      $_db.providers,
    ).filter((f) => f.uuid.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_providerUuidTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$PersonChannelsTableFilterComposer
    extends Composer<_$AppDatabase, $PersonChannelsTable> {
  $$PersonChannelsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ownerId => $composableBuilder(
    column: $table.ownerId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get syncSeq => $composableBuilder(
    column: $table.syncSeq,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get syncScope => $composableBuilder(
    column: $table.syncScope,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get accountNumber => $composableBuilder(
    column: $table.accountNumber,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get accountName => $composableBuilder(
    column: $table.accountName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get senderAlias => $composableBuilder(
    column: $table.senderAlias,
    builder: (column) => ColumnFilters(column),
  );

  $$PeopleTableFilterComposer get personUuid {
    final $$PeopleTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.personUuid,
      referencedTable: $db.people,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PeopleTableFilterComposer(
            $db: $db,
            $table: $db.people,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$ProvidersTableFilterComposer get providerUuid {
    final $$ProvidersTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.providerUuid,
      referencedTable: $db.providers,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ProvidersTableFilterComposer(
            $db: $db,
            $table: $db.providers,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$PersonChannelsTableOrderingComposer
    extends Composer<_$AppDatabase, $PersonChannelsTable> {
  $$PersonChannelsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ownerId => $composableBuilder(
    column: $table.ownerId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get syncSeq => $composableBuilder(
    column: $table.syncSeq,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get syncScope => $composableBuilder(
    column: $table.syncScope,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get accountNumber => $composableBuilder(
    column: $table.accountNumber,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get accountName => $composableBuilder(
    column: $table.accountName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get senderAlias => $composableBuilder(
    column: $table.senderAlias,
    builder: (column) => ColumnOrderings(column),
  );

  $$PeopleTableOrderingComposer get personUuid {
    final $$PeopleTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.personUuid,
      referencedTable: $db.people,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PeopleTableOrderingComposer(
            $db: $db,
            $table: $db.people,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$ProvidersTableOrderingComposer get providerUuid {
    final $$ProvidersTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.providerUuid,
      referencedTable: $db.providers,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ProvidersTableOrderingComposer(
            $db: $db,
            $table: $db.providers,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$PersonChannelsTableAnnotationComposer
    extends Composer<_$AppDatabase, $PersonChannelsTable> {
  $$PersonChannelsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uuid =>
      $composableBuilder(column: $table.uuid, builder: (column) => column);

  GeneratedColumn<String> get ownerId =>
      $composableBuilder(column: $table.ownerId, builder: (column) => column);

  GeneratedColumn<int> get syncSeq =>
      $composableBuilder(column: $table.syncSeq, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<String> get syncScope =>
      $composableBuilder(column: $table.syncScope, builder: (column) => column);

  GeneratedColumn<String> get accountNumber => $composableBuilder(
    column: $table.accountNumber,
    builder: (column) => column,
  );

  GeneratedColumn<String> get accountName => $composableBuilder(
    column: $table.accountName,
    builder: (column) => column,
  );

  GeneratedColumn<String> get senderAlias => $composableBuilder(
    column: $table.senderAlias,
    builder: (column) => column,
  );

  $$PeopleTableAnnotationComposer get personUuid {
    final $$PeopleTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.personUuid,
      referencedTable: $db.people,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PeopleTableAnnotationComposer(
            $db: $db,
            $table: $db.people,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$ProvidersTableAnnotationComposer get providerUuid {
    final $$ProvidersTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.providerUuid,
      referencedTable: $db.providers,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ProvidersTableAnnotationComposer(
            $db: $db,
            $table: $db.providers,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$PersonChannelsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $PersonChannelsTable,
          PersonChannelRow,
          $$PersonChannelsTableFilterComposer,
          $$PersonChannelsTableOrderingComposer,
          $$PersonChannelsTableAnnotationComposer,
          $$PersonChannelsTableCreateCompanionBuilder,
          $$PersonChannelsTableUpdateCompanionBuilder,
          (PersonChannelRow, $$PersonChannelsTableReferences),
          PersonChannelRow,
          PrefetchHooks Function({bool personUuid, bool providerUuid})
        > {
  $$PersonChannelsTableTableManager(
    _$AppDatabase db,
    $PersonChannelsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PersonChannelsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PersonChannelsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PersonChannelsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> uuid = const Value.absent(),
                Value<String> ownerId = const Value.absent(),
                Value<int> syncSeq = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<String> syncScope = const Value.absent(),
                Value<String> personUuid = const Value.absent(),
                Value<String> providerUuid = const Value.absent(),
                Value<String> accountNumber = const Value.absent(),
                Value<String?> accountName = const Value.absent(),
                Value<String?> senderAlias = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PersonChannelsCompanion(
                uuid: uuid,
                ownerId: ownerId,
                syncSeq: syncSeq,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                syncScope: syncScope,
                personUuid: personUuid,
                providerUuid: providerUuid,
                accountNumber: accountNumber,
                accountName: accountName,
                senderAlias: senderAlias,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String uuid,
                Value<String> ownerId = const Value.absent(),
                Value<int> syncSeq = const Value.absent(),
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                Value<String> syncScope = const Value.absent(),
                required String personUuid,
                required String providerUuid,
                required String accountNumber,
                Value<String?> accountName = const Value.absent(),
                Value<String?> senderAlias = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PersonChannelsCompanion.insert(
                uuid: uuid,
                ownerId: ownerId,
                syncSeq: syncSeq,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                syncScope: syncScope,
                personUuid: personUuid,
                providerUuid: providerUuid,
                accountNumber: accountNumber,
                accountName: accountName,
                senderAlias: senderAlias,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$PersonChannelsTable, PersonChannelRow>(table),
                  $$PersonChannelsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({personUuid = false, providerUuid = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (personUuid) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.personUuid,
                        referencedTable: $$PersonChannelsTableReferences
                            ._personUuidTable(db),
                        referencedColumn: $$PersonChannelsTableReferences
                            ._personUuidTable(db)
                            .uuid,
                      ) as T;
                    }
                    if (providerUuid) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.providerUuid,
                        referencedTable: $$PersonChannelsTableReferences
                            ._providerUuidTable(db),
                        referencedColumn: $$PersonChannelsTableReferences
                            ._providerUuidTable(db)
                            .uuid,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$PersonChannelsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $PersonChannelsTable,
      PersonChannelRow,
      $$PersonChannelsTableFilterComposer,
      $$PersonChannelsTableOrderingComposer,
      $$PersonChannelsTableAnnotationComposer,
      $$PersonChannelsTableCreateCompanionBuilder,
      $$PersonChannelsTableUpdateCompanionBuilder,
      (PersonChannelRow, $$PersonChannelsTableReferences),
      PersonChannelRow,
      PrefetchHooks Function({bool personUuid, bool providerUuid})
    >;
typedef $$ProviderPackagesTableCreateCompanionBuilder =
    ProviderPackagesCompanion Function({
      required String uuid,
      Value<String> ownerId,
      Value<int> syncSeq,
      required int updatedAt,
      Value<int?> deletedAt,
      Value<String> syncScope,
      required String providerUuid,
      required String androidPackage,
      Value<int> priority,
      Value<bool> active,
      Value<int> rowid,
    });
typedef $$ProviderPackagesTableUpdateCompanionBuilder =
    ProviderPackagesCompanion Function({
      Value<String> uuid,
      Value<String> ownerId,
      Value<int> syncSeq,
      Value<int> updatedAt,
      Value<int?> deletedAt,
      Value<String> syncScope,
      Value<String> providerUuid,
      Value<String> androidPackage,
      Value<int> priority,
      Value<bool> active,
      Value<int> rowid,
    });

final class $$ProviderPackagesTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $ProviderPackagesTable,
          ProviderPackageRow
        > {
  $$ProviderPackagesTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $ProvidersTable _providerUuidTable(_$AppDatabase db) => db.providers
      .createAlias('provider_packages__provider_uuid__providers__uuid');

  $$ProvidersTableProcessedTableManager get providerUuid {
    final $_column = $_itemColumn<String>('provider_uuid')!;

    final manager = $$ProvidersTableTableManager(
      $_db,
      $_db.providers,
    ).filter((f) => f.uuid.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_providerUuidTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$ProviderPackagesTableFilterComposer
    extends Composer<_$AppDatabase, $ProviderPackagesTable> {
  $$ProviderPackagesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ownerId => $composableBuilder(
    column: $table.ownerId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get syncSeq => $composableBuilder(
    column: $table.syncSeq,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get syncScope => $composableBuilder(
    column: $table.syncScope,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get androidPackage => $composableBuilder(
    column: $table.androidPackage,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get priority => $composableBuilder(
    column: $table.priority,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get active => $composableBuilder(
    column: $table.active,
    builder: (column) => ColumnFilters(column),
  );

  $$ProvidersTableFilterComposer get providerUuid {
    final $$ProvidersTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.providerUuid,
      referencedTable: $db.providers,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ProvidersTableFilterComposer(
            $db: $db,
            $table: $db.providers,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ProviderPackagesTableOrderingComposer
    extends Composer<_$AppDatabase, $ProviderPackagesTable> {
  $$ProviderPackagesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ownerId => $composableBuilder(
    column: $table.ownerId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get syncSeq => $composableBuilder(
    column: $table.syncSeq,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get syncScope => $composableBuilder(
    column: $table.syncScope,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get androidPackage => $composableBuilder(
    column: $table.androidPackage,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get priority => $composableBuilder(
    column: $table.priority,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get active => $composableBuilder(
    column: $table.active,
    builder: (column) => ColumnOrderings(column),
  );

  $$ProvidersTableOrderingComposer get providerUuid {
    final $$ProvidersTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.providerUuid,
      referencedTable: $db.providers,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ProvidersTableOrderingComposer(
            $db: $db,
            $table: $db.providers,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ProviderPackagesTableAnnotationComposer
    extends Composer<_$AppDatabase, $ProviderPackagesTable> {
  $$ProviderPackagesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uuid =>
      $composableBuilder(column: $table.uuid, builder: (column) => column);

  GeneratedColumn<String> get ownerId =>
      $composableBuilder(column: $table.ownerId, builder: (column) => column);

  GeneratedColumn<int> get syncSeq =>
      $composableBuilder(column: $table.syncSeq, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<String> get syncScope =>
      $composableBuilder(column: $table.syncScope, builder: (column) => column);

  GeneratedColumn<String> get androidPackage => $composableBuilder(
    column: $table.androidPackage,
    builder: (column) => column,
  );

  GeneratedColumn<int> get priority =>
      $composableBuilder(column: $table.priority, builder: (column) => column);

  GeneratedColumn<bool> get active =>
      $composableBuilder(column: $table.active, builder: (column) => column);

  $$ProvidersTableAnnotationComposer get providerUuid {
    final $$ProvidersTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.providerUuid,
      referencedTable: $db.providers,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ProvidersTableAnnotationComposer(
            $db: $db,
            $table: $db.providers,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ProviderPackagesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ProviderPackagesTable,
          ProviderPackageRow,
          $$ProviderPackagesTableFilterComposer,
          $$ProviderPackagesTableOrderingComposer,
          $$ProviderPackagesTableAnnotationComposer,
          $$ProviderPackagesTableCreateCompanionBuilder,
          $$ProviderPackagesTableUpdateCompanionBuilder,
          (ProviderPackageRow, $$ProviderPackagesTableReferences),
          ProviderPackageRow,
          PrefetchHooks Function({bool providerUuid})
        > {
  $$ProviderPackagesTableTableManager(
    _$AppDatabase db,
    $ProviderPackagesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ProviderPackagesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ProviderPackagesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ProviderPackagesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> uuid = const Value.absent(),
                Value<String> ownerId = const Value.absent(),
                Value<int> syncSeq = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<String> syncScope = const Value.absent(),
                Value<String> providerUuid = const Value.absent(),
                Value<String> androidPackage = const Value.absent(),
                Value<int> priority = const Value.absent(),
                Value<bool> active = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ProviderPackagesCompanion(
                uuid: uuid,
                ownerId: ownerId,
                syncSeq: syncSeq,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                syncScope: syncScope,
                providerUuid: providerUuid,
                androidPackage: androidPackage,
                priority: priority,
                active: active,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String uuid,
                Value<String> ownerId = const Value.absent(),
                Value<int> syncSeq = const Value.absent(),
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                Value<String> syncScope = const Value.absent(),
                required String providerUuid,
                required String androidPackage,
                Value<int> priority = const Value.absent(),
                Value<bool> active = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ProviderPackagesCompanion.insert(
                uuid: uuid,
                ownerId: ownerId,
                syncSeq: syncSeq,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                syncScope: syncScope,
                providerUuid: providerUuid,
                androidPackage: androidPackage,
                priority: priority,
                active: active,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ProviderPackagesTable, ProviderPackageRow>(
                    table,
                  ),
                  $$ProviderPackagesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({providerUuid = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (providerUuid) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.providerUuid,
                        referencedTable: $$ProviderPackagesTableReferences
                            ._providerUuidTable(db),
                        referencedColumn: $$ProviderPackagesTableReferences
                            ._providerUuidTable(db)
                            .uuid,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$ProviderPackagesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ProviderPackagesTable,
      ProviderPackageRow,
      $$ProviderPackagesTableFilterComposer,
      $$ProviderPackagesTableOrderingComposer,
      $$ProviderPackagesTableAnnotationComposer,
      $$ProviderPackagesTableCreateCompanionBuilder,
      $$ProviderPackagesTableUpdateCompanionBuilder,
      (ProviderPackageRow, $$ProviderPackagesTableReferences),
      ProviderPackageRow,
      PrefetchHooks Function({bool providerUuid})
    >;
typedef $$MerchantAliasesTableCreateCompanionBuilder =
    MerchantAliasesCompanion Function({
      required String uuid,
      Value<String> ownerId,
      Value<int> syncSeq,
      required int updatedAt,
      Value<int?> deletedAt,
      Value<String> syncScope,
      required String merchantUuid,
      required String rawPattern,
      Value<String?> defaultAccountUuid,
      Value<int> rowid,
    });
typedef $$MerchantAliasesTableUpdateCompanionBuilder =
    MerchantAliasesCompanion Function({
      Value<String> uuid,
      Value<String> ownerId,
      Value<int> syncSeq,
      Value<int> updatedAt,
      Value<int?> deletedAt,
      Value<String> syncScope,
      Value<String> merchantUuid,
      Value<String> rawPattern,
      Value<String?> defaultAccountUuid,
      Value<int> rowid,
    });

final class $$MerchantAliasesTableReferences
    extends
        BaseReferences<_$AppDatabase, $MerchantAliasesTable, MerchantAliasRow> {
  $$MerchantAliasesTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $MerchantsTable _merchantUuidTable(_$AppDatabase db) => db.merchants
      .createAlias('merchant_aliases__merchant_uuid__merchants__uuid');

  $$MerchantsTableProcessedTableManager get merchantUuid {
    final $_column = $_itemColumn<String>('merchant_uuid')!;

    final manager = $$MerchantsTableTableManager(
      $_db,
      $_db.merchants,
    ).filter((f) => f.uuid.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_merchantUuidTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $AccountsTable _defaultAccountUuidTable(_$AppDatabase db) => db
      .accounts
      .createAlias('merchant_aliases__default_account_uuid__accounts__uuid');

  $$AccountsTableProcessedTableManager? get defaultAccountUuid {
    final $_column = $_itemColumn<String>('default_account_uuid');
    if ($_column == null) return null;
    final manager = $$AccountsTableTableManager(
      $_db,
      $_db.accounts,
    ).filter((f) => f.uuid.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_defaultAccountUuidTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$MerchantAliasesTableFilterComposer
    extends Composer<_$AppDatabase, $MerchantAliasesTable> {
  $$MerchantAliasesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ownerId => $composableBuilder(
    column: $table.ownerId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get syncSeq => $composableBuilder(
    column: $table.syncSeq,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get syncScope => $composableBuilder(
    column: $table.syncScope,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get rawPattern => $composableBuilder(
    column: $table.rawPattern,
    builder: (column) => ColumnFilters(column),
  );

  $$MerchantsTableFilterComposer get merchantUuid {
    final $$MerchantsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.merchantUuid,
      referencedTable: $db.merchants,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MerchantsTableFilterComposer(
            $db: $db,
            $table: $db.merchants,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$AccountsTableFilterComposer get defaultAccountUuid {
    final $$AccountsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.defaultAccountUuid,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableFilterComposer(
            $db: $db,
            $table: $db.accounts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$MerchantAliasesTableOrderingComposer
    extends Composer<_$AppDatabase, $MerchantAliasesTable> {
  $$MerchantAliasesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ownerId => $composableBuilder(
    column: $table.ownerId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get syncSeq => $composableBuilder(
    column: $table.syncSeq,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get syncScope => $composableBuilder(
    column: $table.syncScope,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get rawPattern => $composableBuilder(
    column: $table.rawPattern,
    builder: (column) => ColumnOrderings(column),
  );

  $$MerchantsTableOrderingComposer get merchantUuid {
    final $$MerchantsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.merchantUuid,
      referencedTable: $db.merchants,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MerchantsTableOrderingComposer(
            $db: $db,
            $table: $db.merchants,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$AccountsTableOrderingComposer get defaultAccountUuid {
    final $$AccountsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.defaultAccountUuid,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableOrderingComposer(
            $db: $db,
            $table: $db.accounts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$MerchantAliasesTableAnnotationComposer
    extends Composer<_$AppDatabase, $MerchantAliasesTable> {
  $$MerchantAliasesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uuid =>
      $composableBuilder(column: $table.uuid, builder: (column) => column);

  GeneratedColumn<String> get ownerId =>
      $composableBuilder(column: $table.ownerId, builder: (column) => column);

  GeneratedColumn<int> get syncSeq =>
      $composableBuilder(column: $table.syncSeq, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<String> get syncScope =>
      $composableBuilder(column: $table.syncScope, builder: (column) => column);

  GeneratedColumn<String> get rawPattern => $composableBuilder(
    column: $table.rawPattern,
    builder: (column) => column,
  );

  $$MerchantsTableAnnotationComposer get merchantUuid {
    final $$MerchantsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.merchantUuid,
      referencedTable: $db.merchants,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MerchantsTableAnnotationComposer(
            $db: $db,
            $table: $db.merchants,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$AccountsTableAnnotationComposer get defaultAccountUuid {
    final $$AccountsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.defaultAccountUuid,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableAnnotationComposer(
            $db: $db,
            $table: $db.accounts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$MerchantAliasesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $MerchantAliasesTable,
          MerchantAliasRow,
          $$MerchantAliasesTableFilterComposer,
          $$MerchantAliasesTableOrderingComposer,
          $$MerchantAliasesTableAnnotationComposer,
          $$MerchantAliasesTableCreateCompanionBuilder,
          $$MerchantAliasesTableUpdateCompanionBuilder,
          (MerchantAliasRow, $$MerchantAliasesTableReferences),
          MerchantAliasRow,
          PrefetchHooks Function({bool merchantUuid, bool defaultAccountUuid})
        > {
  $$MerchantAliasesTableTableManager(
    _$AppDatabase db,
    $MerchantAliasesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MerchantAliasesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MerchantAliasesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MerchantAliasesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> uuid = const Value.absent(),
                Value<String> ownerId = const Value.absent(),
                Value<int> syncSeq = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<String> syncScope = const Value.absent(),
                Value<String> merchantUuid = const Value.absent(),
                Value<String> rawPattern = const Value.absent(),
                Value<String?> defaultAccountUuid = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MerchantAliasesCompanion(
                uuid: uuid,
                ownerId: ownerId,
                syncSeq: syncSeq,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                syncScope: syncScope,
                merchantUuid: merchantUuid,
                rawPattern: rawPattern,
                defaultAccountUuid: defaultAccountUuid,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String uuid,
                Value<String> ownerId = const Value.absent(),
                Value<int> syncSeq = const Value.absent(),
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                Value<String> syncScope = const Value.absent(),
                required String merchantUuid,
                required String rawPattern,
                Value<String?> defaultAccountUuid = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MerchantAliasesCompanion.insert(
                uuid: uuid,
                ownerId: ownerId,
                syncSeq: syncSeq,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                syncScope: syncScope,
                merchantUuid: merchantUuid,
                rawPattern: rawPattern,
                defaultAccountUuid: defaultAccountUuid,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$MerchantAliasesTable, MerchantAliasRow>(table),
                  $$MerchantAliasesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({merchantUuid = false, defaultAccountUuid = false}) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [],
                  addJoins:
                      <
                        T extends TableManagerState<
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic
                        >
                      >(state) {
                        if (merchantUuid) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.merchantUuid,
                            referencedTable: $$MerchantAliasesTableReferences
                                ._merchantUuidTable(db),
                            referencedColumn: $$MerchantAliasesTableReferences
                                ._merchantUuidTable(db)
                                .uuid,
                          ) as T;
                        }
                        if (defaultAccountUuid) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.defaultAccountUuid,
                            referencedTable: $$MerchantAliasesTableReferences
                                ._defaultAccountUuidTable(db),
                            referencedColumn: $$MerchantAliasesTableReferences
                                ._defaultAccountUuidTable(db)
                                .uuid,
                          ) as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [];
                  },
                );
              },
        ),
      );
}

typedef $$MerchantAliasesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $MerchantAliasesTable,
      MerchantAliasRow,
      $$MerchantAliasesTableFilterComposer,
      $$MerchantAliasesTableOrderingComposer,
      $$MerchantAliasesTableAnnotationComposer,
      $$MerchantAliasesTableCreateCompanionBuilder,
      $$MerchantAliasesTableUpdateCompanionBuilder,
      (MerchantAliasRow, $$MerchantAliasesTableReferences),
      MerchantAliasRow,
      PrefetchHooks Function({bool merchantUuid, bool defaultAccountUuid})
    >;
typedef $$ReconciliationsTableCreateCompanionBuilder =
    ReconciliationsCompanion Function({
      required String uuid,
      Value<String> ownerId,
      Value<int> syncSeq,
      required int updatedAt,
      Value<int?> deletedAt,
      Value<String> syncScope,
      required String debitPostingUuid,
      required String creditPostingUuid,
      required int amountMinor,
      required int reconciledAt,
      Value<int> rowid,
    });
typedef $$ReconciliationsTableUpdateCompanionBuilder =
    ReconciliationsCompanion Function({
      Value<String> uuid,
      Value<String> ownerId,
      Value<int> syncSeq,
      Value<int> updatedAt,
      Value<int?> deletedAt,
      Value<String> syncScope,
      Value<String> debitPostingUuid,
      Value<String> creditPostingUuid,
      Value<int> amountMinor,
      Value<int> reconciledAt,
      Value<int> rowid,
    });

final class $$ReconciliationsTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $ReconciliationsTable,
          ReconciliationRow
        > {
  $$ReconciliationsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $PostingsTable _debitPostingUuidTable(_$AppDatabase db) => db.postings
      .createAlias('reconciliations__debit_posting_uuid__postings__uuid');

  $$PostingsTableProcessedTableManager get debitPostingUuid {
    final $_column = $_itemColumn<String>('debit_posting_uuid')!;

    final manager = $$PostingsTableTableManager(
      $_db,
      $_db.postings,
    ).filter((f) => f.uuid.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_debitPostingUuidTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $PostingsTable _creditPostingUuidTable(_$AppDatabase db) => db.postings
      .createAlias('reconciliations__credit_posting_uuid__postings__uuid');

  $$PostingsTableProcessedTableManager get creditPostingUuid {
    final $_column = $_itemColumn<String>('credit_posting_uuid')!;

    final manager = $$PostingsTableTableManager(
      $_db,
      $_db.postings,
    ).filter((f) => f.uuid.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_creditPostingUuidTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$ReconciliationsTableFilterComposer
    extends Composer<_$AppDatabase, $ReconciliationsTable> {
  $$ReconciliationsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ownerId => $composableBuilder(
    column: $table.ownerId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get syncSeq => $composableBuilder(
    column: $table.syncSeq,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get syncScope => $composableBuilder(
    column: $table.syncScope,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get amountMinor => $composableBuilder(
    column: $table.amountMinor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get reconciledAt => $composableBuilder(
    column: $table.reconciledAt,
    builder: (column) => ColumnFilters(column),
  );

  $$PostingsTableFilterComposer get debitPostingUuid {
    final $$PostingsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.debitPostingUuid,
      referencedTable: $db.postings,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PostingsTableFilterComposer(
            $db: $db,
            $table: $db.postings,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$PostingsTableFilterComposer get creditPostingUuid {
    final $$PostingsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.creditPostingUuid,
      referencedTable: $db.postings,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PostingsTableFilterComposer(
            $db: $db,
            $table: $db.postings,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ReconciliationsTableOrderingComposer
    extends Composer<_$AppDatabase, $ReconciliationsTable> {
  $$ReconciliationsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ownerId => $composableBuilder(
    column: $table.ownerId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get syncSeq => $composableBuilder(
    column: $table.syncSeq,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get syncScope => $composableBuilder(
    column: $table.syncScope,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get amountMinor => $composableBuilder(
    column: $table.amountMinor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get reconciledAt => $composableBuilder(
    column: $table.reconciledAt,
    builder: (column) => ColumnOrderings(column),
  );

  $$PostingsTableOrderingComposer get debitPostingUuid {
    final $$PostingsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.debitPostingUuid,
      referencedTable: $db.postings,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PostingsTableOrderingComposer(
            $db: $db,
            $table: $db.postings,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$PostingsTableOrderingComposer get creditPostingUuid {
    final $$PostingsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.creditPostingUuid,
      referencedTable: $db.postings,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PostingsTableOrderingComposer(
            $db: $db,
            $table: $db.postings,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ReconciliationsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ReconciliationsTable> {
  $$ReconciliationsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uuid =>
      $composableBuilder(column: $table.uuid, builder: (column) => column);

  GeneratedColumn<String> get ownerId =>
      $composableBuilder(column: $table.ownerId, builder: (column) => column);

  GeneratedColumn<int> get syncSeq =>
      $composableBuilder(column: $table.syncSeq, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<String> get syncScope =>
      $composableBuilder(column: $table.syncScope, builder: (column) => column);

  GeneratedColumn<int> get amountMinor => $composableBuilder(
    column: $table.amountMinor,
    builder: (column) => column,
  );

  GeneratedColumn<int> get reconciledAt => $composableBuilder(
    column: $table.reconciledAt,
    builder: (column) => column,
  );

  $$PostingsTableAnnotationComposer get debitPostingUuid {
    final $$PostingsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.debitPostingUuid,
      referencedTable: $db.postings,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PostingsTableAnnotationComposer(
            $db: $db,
            $table: $db.postings,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$PostingsTableAnnotationComposer get creditPostingUuid {
    final $$PostingsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.creditPostingUuid,
      referencedTable: $db.postings,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PostingsTableAnnotationComposer(
            $db: $db,
            $table: $db.postings,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ReconciliationsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ReconciliationsTable,
          ReconciliationRow,
          $$ReconciliationsTableFilterComposer,
          $$ReconciliationsTableOrderingComposer,
          $$ReconciliationsTableAnnotationComposer,
          $$ReconciliationsTableCreateCompanionBuilder,
          $$ReconciliationsTableUpdateCompanionBuilder,
          (ReconciliationRow, $$ReconciliationsTableReferences),
          ReconciliationRow,
          PrefetchHooks Function({
            bool debitPostingUuid,
            bool creditPostingUuid,
          })
        > {
  $$ReconciliationsTableTableManager(
    _$AppDatabase db,
    $ReconciliationsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ReconciliationsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ReconciliationsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ReconciliationsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> uuid = const Value.absent(),
                Value<String> ownerId = const Value.absent(),
                Value<int> syncSeq = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<String> syncScope = const Value.absent(),
                Value<String> debitPostingUuid = const Value.absent(),
                Value<String> creditPostingUuid = const Value.absent(),
                Value<int> amountMinor = const Value.absent(),
                Value<int> reconciledAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ReconciliationsCompanion(
                uuid: uuid,
                ownerId: ownerId,
                syncSeq: syncSeq,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                syncScope: syncScope,
                debitPostingUuid: debitPostingUuid,
                creditPostingUuid: creditPostingUuid,
                amountMinor: amountMinor,
                reconciledAt: reconciledAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String uuid,
                Value<String> ownerId = const Value.absent(),
                Value<int> syncSeq = const Value.absent(),
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                Value<String> syncScope = const Value.absent(),
                required String debitPostingUuid,
                required String creditPostingUuid,
                required int amountMinor,
                required int reconciledAt,
                Value<int> rowid = const Value.absent(),
              }) => ReconciliationsCompanion.insert(
                uuid: uuid,
                ownerId: ownerId,
                syncSeq: syncSeq,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                syncScope: syncScope,
                debitPostingUuid: debitPostingUuid,
                creditPostingUuid: creditPostingUuid,
                amountMinor: amountMinor,
                reconciledAt: reconciledAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ReconciliationsTable, ReconciliationRow>(table),
                  $$ReconciliationsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({debitPostingUuid = false, creditPostingUuid = false}) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [],
                  addJoins:
                      <
                        T extends TableManagerState<
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic
                        >
                      >(state) {
                        if (debitPostingUuid) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.debitPostingUuid,
                            referencedTable: $$ReconciliationsTableReferences
                                ._debitPostingUuidTable(db),
                            referencedColumn: $$ReconciliationsTableReferences
                                ._debitPostingUuidTable(db)
                                .uuid,
                          ) as T;
                        }
                        if (creditPostingUuid) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.creditPostingUuid,
                            referencedTable: $$ReconciliationsTableReferences
                                ._creditPostingUuidTable(db),
                            referencedColumn: $$ReconciliationsTableReferences
                                ._creditPostingUuidTable(db)
                                .uuid,
                          ) as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [];
                  },
                );
              },
        ),
      );
}

typedef $$ReconciliationsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ReconciliationsTable,
      ReconciliationRow,
      $$ReconciliationsTableFilterComposer,
      $$ReconciliationsTableOrderingComposer,
      $$ReconciliationsTableAnnotationComposer,
      $$ReconciliationsTableCreateCompanionBuilder,
      $$ReconciliationsTableUpdateCompanionBuilder,
      (ReconciliationRow, $$ReconciliationsTableReferences),
      ReconciliationRow,
      PrefetchHooks Function({bool debitPostingUuid, bool creditPostingUuid})
    >;
typedef $$ReceiptItemsTableCreateCompanionBuilder =
    ReceiptItemsCompanion Function({
      required String uuid,
      Value<String> ownerId,
      Value<int> syncSeq,
      required int updatedAt,
      Value<int?> deletedAt,
      Value<String> syncScope,
      required String entryUuid,
      required String name,
      Value<double> qty,
      required int unitPriceMinor,
      required int lineTotalMinor,
      required String expenseAccountUuid,
      Value<String?> componentsJson,
      Value<int> rowid,
    });
typedef $$ReceiptItemsTableUpdateCompanionBuilder =
    ReceiptItemsCompanion Function({
      Value<String> uuid,
      Value<String> ownerId,
      Value<int> syncSeq,
      Value<int> updatedAt,
      Value<int?> deletedAt,
      Value<String> syncScope,
      Value<String> entryUuid,
      Value<String> name,
      Value<double> qty,
      Value<int> unitPriceMinor,
      Value<int> lineTotalMinor,
      Value<String> expenseAccountUuid,
      Value<String?> componentsJson,
      Value<int> rowid,
    });

final class $$ReceiptItemsTableReferences
    extends BaseReferences<_$AppDatabase, $ReceiptItemsTable, ReceiptItemRow> {
  $$ReceiptItemsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $EntriesTable _entryUuidTable(_$AppDatabase db) =>
      db.entries.createAlias('receipt_items__entry_uuid__entries__uuid');

  $$EntriesTableProcessedTableManager get entryUuid {
    final $_column = $_itemColumn<String>('entry_uuid')!;

    final manager = $$EntriesTableTableManager(
      $_db,
      $_db.entries,
    ).filter((f) => f.uuid.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_entryUuidTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $AccountsTable _expenseAccountUuidTable(_$AppDatabase db) => db
      .accounts
      .createAlias('receipt_items__expense_account_uuid__accounts__uuid');

  $$AccountsTableProcessedTableManager get expenseAccountUuid {
    final $_column = $_itemColumn<String>('expense_account_uuid')!;

    final manager = $$AccountsTableTableManager(
      $_db,
      $_db.accounts,
    ).filter((f) => f.uuid.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_expenseAccountUuidTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<
    $ReceiptItemAssigneesTable,
    List<ReceiptItemAssigneeRow>
  >
  _receiptItemAssigneesRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.receiptItemAssignees,
        aliasName:
            'receipt_items__uuid__receipt_item_assignees__receipt_item_uuid',
      );

  $$ReceiptItemAssigneesTableProcessedTableManager
  get receiptItemAssigneesRefs {
    final manager =
        $$ReceiptItemAssigneesTableTableManager(
          $_db,
          $_db.receiptItemAssignees,
        ).filter(
          (f) =>
              f.receiptItemUuid.uuid.sqlEquals($_itemColumn<String>('uuid')!),
        );

    final cache = $_typedResult.readTableOrNull(
      _receiptItemAssigneesRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$ReceiptItemsTableFilterComposer
    extends Composer<_$AppDatabase, $ReceiptItemsTable> {
  $$ReceiptItemsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ownerId => $composableBuilder(
    column: $table.ownerId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get syncSeq => $composableBuilder(
    column: $table.syncSeq,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get syncScope => $composableBuilder(
    column: $table.syncScope,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get qty => $composableBuilder(
    column: $table.qty,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get unitPriceMinor => $composableBuilder(
    column: $table.unitPriceMinor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lineTotalMinor => $composableBuilder(
    column: $table.lineTotalMinor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get componentsJson => $composableBuilder(
    column: $table.componentsJson,
    builder: (column) => ColumnFilters(column),
  );

  $$EntriesTableFilterComposer get entryUuid {
    final $$EntriesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.entryUuid,
      referencedTable: $db.entries,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$EntriesTableFilterComposer(
            $db: $db,
            $table: $db.entries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$AccountsTableFilterComposer get expenseAccountUuid {
    final $$AccountsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.expenseAccountUuid,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableFilterComposer(
            $db: $db,
            $table: $db.accounts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> receiptItemAssigneesRefs(
    Expression<bool> Function($$ReceiptItemAssigneesTableFilterComposer f) f,
  ) {
    final $$ReceiptItemAssigneesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.receiptItemAssignees,
      getReferencedColumn: (t) => t.receiptItemUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ReceiptItemAssigneesTableFilterComposer(
            $db: $db,
            $table: $db.receiptItemAssignees,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ReceiptItemsTableOrderingComposer
    extends Composer<_$AppDatabase, $ReceiptItemsTable> {
  $$ReceiptItemsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ownerId => $composableBuilder(
    column: $table.ownerId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get syncSeq => $composableBuilder(
    column: $table.syncSeq,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get syncScope => $composableBuilder(
    column: $table.syncScope,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get qty => $composableBuilder(
    column: $table.qty,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get unitPriceMinor => $composableBuilder(
    column: $table.unitPriceMinor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lineTotalMinor => $composableBuilder(
    column: $table.lineTotalMinor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get componentsJson => $composableBuilder(
    column: $table.componentsJson,
    builder: (column) => ColumnOrderings(column),
  );

  $$EntriesTableOrderingComposer get entryUuid {
    final $$EntriesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.entryUuid,
      referencedTable: $db.entries,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$EntriesTableOrderingComposer(
            $db: $db,
            $table: $db.entries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$AccountsTableOrderingComposer get expenseAccountUuid {
    final $$AccountsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.expenseAccountUuid,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableOrderingComposer(
            $db: $db,
            $table: $db.accounts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ReceiptItemsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ReceiptItemsTable> {
  $$ReceiptItemsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uuid =>
      $composableBuilder(column: $table.uuid, builder: (column) => column);

  GeneratedColumn<String> get ownerId =>
      $composableBuilder(column: $table.ownerId, builder: (column) => column);

  GeneratedColumn<int> get syncSeq =>
      $composableBuilder(column: $table.syncSeq, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<String> get syncScope =>
      $composableBuilder(column: $table.syncScope, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<double> get qty =>
      $composableBuilder(column: $table.qty, builder: (column) => column);

  GeneratedColumn<int> get unitPriceMinor => $composableBuilder(
    column: $table.unitPriceMinor,
    builder: (column) => column,
  );

  GeneratedColumn<int> get lineTotalMinor => $composableBuilder(
    column: $table.lineTotalMinor,
    builder: (column) => column,
  );

  GeneratedColumn<String> get componentsJson => $composableBuilder(
    column: $table.componentsJson,
    builder: (column) => column,
  );

  $$EntriesTableAnnotationComposer get entryUuid {
    final $$EntriesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.entryUuid,
      referencedTable: $db.entries,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$EntriesTableAnnotationComposer(
            $db: $db,
            $table: $db.entries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$AccountsTableAnnotationComposer get expenseAccountUuid {
    final $$AccountsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.expenseAccountUuid,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableAnnotationComposer(
            $db: $db,
            $table: $db.accounts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> receiptItemAssigneesRefs<T extends Object>(
    Expression<T> Function($$ReceiptItemAssigneesTableAnnotationComposer a) f,
  ) {
    final $$ReceiptItemAssigneesTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.uuid,
          referencedTable: $db.receiptItemAssignees,
          getReferencedColumn: (t) => t.receiptItemUuid,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$ReceiptItemAssigneesTableAnnotationComposer(
                $db: $db,
                $table: $db.receiptItemAssignees,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }
}

class $$ReceiptItemsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ReceiptItemsTable,
          ReceiptItemRow,
          $$ReceiptItemsTableFilterComposer,
          $$ReceiptItemsTableOrderingComposer,
          $$ReceiptItemsTableAnnotationComposer,
          $$ReceiptItemsTableCreateCompanionBuilder,
          $$ReceiptItemsTableUpdateCompanionBuilder,
          (ReceiptItemRow, $$ReceiptItemsTableReferences),
          ReceiptItemRow,
          PrefetchHooks Function({
            bool entryUuid,
            bool expenseAccountUuid,
            bool receiptItemAssigneesRefs,
          })
        > {
  $$ReceiptItemsTableTableManager(_$AppDatabase db, $ReceiptItemsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ReceiptItemsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ReceiptItemsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ReceiptItemsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> uuid = const Value.absent(),
                Value<String> ownerId = const Value.absent(),
                Value<int> syncSeq = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<String> syncScope = const Value.absent(),
                Value<String> entryUuid = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<double> qty = const Value.absent(),
                Value<int> unitPriceMinor = const Value.absent(),
                Value<int> lineTotalMinor = const Value.absent(),
                Value<String> expenseAccountUuid = const Value.absent(),
                Value<String?> componentsJson = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ReceiptItemsCompanion(
                uuid: uuid,
                ownerId: ownerId,
                syncSeq: syncSeq,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                syncScope: syncScope,
                entryUuid: entryUuid,
                name: name,
                qty: qty,
                unitPriceMinor: unitPriceMinor,
                lineTotalMinor: lineTotalMinor,
                expenseAccountUuid: expenseAccountUuid,
                componentsJson: componentsJson,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String uuid,
                Value<String> ownerId = const Value.absent(),
                Value<int> syncSeq = const Value.absent(),
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                Value<String> syncScope = const Value.absent(),
                required String entryUuid,
                required String name,
                Value<double> qty = const Value.absent(),
                required int unitPriceMinor,
                required int lineTotalMinor,
                required String expenseAccountUuid,
                Value<String?> componentsJson = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ReceiptItemsCompanion.insert(
                uuid: uuid,
                ownerId: ownerId,
                syncSeq: syncSeq,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                syncScope: syncScope,
                entryUuid: entryUuid,
                name: name,
                qty: qty,
                unitPriceMinor: unitPriceMinor,
                lineTotalMinor: lineTotalMinor,
                expenseAccountUuid: expenseAccountUuid,
                componentsJson: componentsJson,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ReceiptItemsTable, ReceiptItemRow>(table),
                  $$ReceiptItemsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                entryUuid = false,
                expenseAccountUuid = false,
                receiptItemAssigneesRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (receiptItemAssigneesRefs) db.receiptItemAssignees,
                  ],
                  addJoins:
                      <
                        T extends TableManagerState<
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic
                        >
                      >(state) {
                        if (entryUuid) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.entryUuid,
                            referencedTable: $$ReceiptItemsTableReferences
                                ._entryUuidTable(db),
                            referencedColumn: $$ReceiptItemsTableReferences
                                ._entryUuidTable(db)
                                .uuid,
                          ) as T;
                        }
                        if (expenseAccountUuid) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.expenseAccountUuid,
                            referencedTable: $$ReceiptItemsTableReferences
                                ._expenseAccountUuidTable(db),
                            referencedColumn: $$ReceiptItemsTableReferences
                                ._expenseAccountUuidTable(db)
                                .uuid,
                          ) as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (receiptItemAssigneesRefs)
                        await $_getPrefetchedDataByColumns<
                          ReceiptItemRow,
                          $ReceiptItemsTable,
                          ReceiptItemAssigneeRow,
                          $ReceiptItemAssigneesTable
                        >(
                          currentTable: table,
                          referencedTable: $$ReceiptItemsTableReferences
                              ._receiptItemAssigneesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ReceiptItemsTableReferences(
                                db,
                                table,
                                p0,
                              ).receiptItemAssigneesRefs,
                          currentColumn: 'uuid',
                          referencedColumn: 'receipt_item_uuid',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$ReceiptItemsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ReceiptItemsTable,
      ReceiptItemRow,
      $$ReceiptItemsTableFilterComposer,
      $$ReceiptItemsTableOrderingComposer,
      $$ReceiptItemsTableAnnotationComposer,
      $$ReceiptItemsTableCreateCompanionBuilder,
      $$ReceiptItemsTableUpdateCompanionBuilder,
      (ReceiptItemRow, $$ReceiptItemsTableReferences),
      ReceiptItemRow,
      PrefetchHooks Function({
        bool entryUuid,
        bool expenseAccountUuid,
        bool receiptItemAssigneesRefs,
      })
    >;
typedef $$ReceiptItemAssigneesTableCreateCompanionBuilder =
    ReceiptItemAssigneesCompanion Function({
      required String receiptItemUuid,
      required String personUuid,
      Value<int> rowid,
    });
typedef $$ReceiptItemAssigneesTableUpdateCompanionBuilder =
    ReceiptItemAssigneesCompanion Function({
      Value<String> receiptItemUuid,
      Value<String> personUuid,
      Value<int> rowid,
    });

final class $$ReceiptItemAssigneesTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $ReceiptItemAssigneesTable,
          ReceiptItemAssigneeRow
        > {
  $$ReceiptItemAssigneesTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $ReceiptItemsTable _receiptItemUuidTable(_$AppDatabase db) =>
      db.receiptItems.createAlias(
        'receipt_item_assignees__receipt_item_uuid__receipt_items__uuid',
      );

  $$ReceiptItemsTableProcessedTableManager get receiptItemUuid {
    final $_column = $_itemColumn<String>('receipt_item_uuid')!;

    final manager = $$ReceiptItemsTableTableManager(
      $_db,
      $_db.receiptItems,
    ).filter((f) => f.uuid.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_receiptItemUuidTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $PeopleTable _personUuidTable(_$AppDatabase db) => db.people
      .createAlias('receipt_item_assignees__person_uuid__people__uuid');

  $$PeopleTableProcessedTableManager get personUuid {
    final $_column = $_itemColumn<String>('person_uuid')!;

    final manager = $$PeopleTableTableManager(
      $_db,
      $_db.people,
    ).filter((f) => f.uuid.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_personUuidTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$ReceiptItemAssigneesTableFilterComposer
    extends Composer<_$AppDatabase, $ReceiptItemAssigneesTable> {
  $$ReceiptItemAssigneesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  $$ReceiptItemsTableFilterComposer get receiptItemUuid {
    final $$ReceiptItemsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.receiptItemUuid,
      referencedTable: $db.receiptItems,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ReceiptItemsTableFilterComposer(
            $db: $db,
            $table: $db.receiptItems,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$PeopleTableFilterComposer get personUuid {
    final $$PeopleTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.personUuid,
      referencedTable: $db.people,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PeopleTableFilterComposer(
            $db: $db,
            $table: $db.people,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ReceiptItemAssigneesTableOrderingComposer
    extends Composer<_$AppDatabase, $ReceiptItemAssigneesTable> {
  $$ReceiptItemAssigneesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  $$ReceiptItemsTableOrderingComposer get receiptItemUuid {
    final $$ReceiptItemsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.receiptItemUuid,
      referencedTable: $db.receiptItems,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ReceiptItemsTableOrderingComposer(
            $db: $db,
            $table: $db.receiptItems,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$PeopleTableOrderingComposer get personUuid {
    final $$PeopleTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.personUuid,
      referencedTable: $db.people,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PeopleTableOrderingComposer(
            $db: $db,
            $table: $db.people,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ReceiptItemAssigneesTableAnnotationComposer
    extends Composer<_$AppDatabase, $ReceiptItemAssigneesTable> {
  $$ReceiptItemAssigneesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  $$ReceiptItemsTableAnnotationComposer get receiptItemUuid {
    final $$ReceiptItemsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.receiptItemUuid,
      referencedTable: $db.receiptItems,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ReceiptItemsTableAnnotationComposer(
            $db: $db,
            $table: $db.receiptItems,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$PeopleTableAnnotationComposer get personUuid {
    final $$PeopleTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.personUuid,
      referencedTable: $db.people,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PeopleTableAnnotationComposer(
            $db: $db,
            $table: $db.people,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ReceiptItemAssigneesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ReceiptItemAssigneesTable,
          ReceiptItemAssigneeRow,
          $$ReceiptItemAssigneesTableFilterComposer,
          $$ReceiptItemAssigneesTableOrderingComposer,
          $$ReceiptItemAssigneesTableAnnotationComposer,
          $$ReceiptItemAssigneesTableCreateCompanionBuilder,
          $$ReceiptItemAssigneesTableUpdateCompanionBuilder,
          (ReceiptItemAssigneeRow, $$ReceiptItemAssigneesTableReferences),
          ReceiptItemAssigneeRow,
          PrefetchHooks Function({bool receiptItemUuid, bool personUuid})
        > {
  $$ReceiptItemAssigneesTableTableManager(
    _$AppDatabase db,
    $ReceiptItemAssigneesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ReceiptItemAssigneesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ReceiptItemAssigneesTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$ReceiptItemAssigneesTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> receiptItemUuid = const Value.absent(),
                Value<String> personUuid = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ReceiptItemAssigneesCompanion(
                receiptItemUuid: receiptItemUuid,
                personUuid: personUuid,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String receiptItemUuid,
                required String personUuid,
                Value<int> rowid = const Value.absent(),
              }) => ReceiptItemAssigneesCompanion.insert(
                receiptItemUuid: receiptItemUuid,
                personUuid: personUuid,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<
                    $ReceiptItemAssigneesTable,
                    ReceiptItemAssigneeRow
                  >(table),
                  $$ReceiptItemAssigneesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({receiptItemUuid = false, personUuid = false}) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [],
                  addJoins:
                      <
                        T extends TableManagerState<
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic
                        >
                      >(state) {
                        if (receiptItemUuid) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.receiptItemUuid,
                            referencedTable:
                                $$ReceiptItemAssigneesTableReferences
                                    ._receiptItemUuidTable(db),
                            referencedColumn:
                                $$ReceiptItemAssigneesTableReferences
                                    ._receiptItemUuidTable(db)
                                    .uuid,
                          ) as T;
                        }
                        if (personUuid) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.personUuid,
                            referencedTable:
                                $$ReceiptItemAssigneesTableReferences
                                    ._personUuidTable(db),
                            referencedColumn:
                                $$ReceiptItemAssigneesTableReferences
                                    ._personUuidTable(db)
                                    .uuid,
                          ) as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [];
                  },
                );
              },
        ),
      );
}

typedef $$ReceiptItemAssigneesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ReceiptItemAssigneesTable,
      ReceiptItemAssigneeRow,
      $$ReceiptItemAssigneesTableFilterComposer,
      $$ReceiptItemAssigneesTableOrderingComposer,
      $$ReceiptItemAssigneesTableAnnotationComposer,
      $$ReceiptItemAssigneesTableCreateCompanionBuilder,
      $$ReceiptItemAssigneesTableUpdateCompanionBuilder,
      (ReceiptItemAssigneeRow, $$ReceiptItemAssigneesTableReferences),
      ReceiptItemAssigneeRow,
      PrefetchHooks Function({bool receiptItemUuid, bool personUuid})
    >;
typedef $$AttachmentsTableCreateCompanionBuilder =
    AttachmentsCompanion Function({
      required String uuid,
      Value<String> ownerId,
      Value<int> syncSeq,
      required int updatedAt,
      Value<int?> deletedAt,
      Value<String> syncScope,
      required String entryUuid,
      required String mimeType,
      required String relativePath,
      required String sha256,
      Value<int> rowid,
    });
typedef $$AttachmentsTableUpdateCompanionBuilder =
    AttachmentsCompanion Function({
      Value<String> uuid,
      Value<String> ownerId,
      Value<int> syncSeq,
      Value<int> updatedAt,
      Value<int?> deletedAt,
      Value<String> syncScope,
      Value<String> entryUuid,
      Value<String> mimeType,
      Value<String> relativePath,
      Value<String> sha256,
      Value<int> rowid,
    });

final class $$AttachmentsTableReferences
    extends BaseReferences<_$AppDatabase, $AttachmentsTable, AttachmentRow> {
  $$AttachmentsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $EntriesTable _entryUuidTable(_$AppDatabase db) =>
      db.entries.createAlias('attachments__entry_uuid__entries__uuid');

  $$EntriesTableProcessedTableManager get entryUuid {
    final $_column = $_itemColumn<String>('entry_uuid')!;

    final manager = $$EntriesTableTableManager(
      $_db,
      $_db.entries,
    ).filter((f) => f.uuid.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_entryUuidTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$AttachmentsTableFilterComposer
    extends Composer<_$AppDatabase, $AttachmentsTable> {
  $$AttachmentsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ownerId => $composableBuilder(
    column: $table.ownerId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get syncSeq => $composableBuilder(
    column: $table.syncSeq,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get syncScope => $composableBuilder(
    column: $table.syncScope,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mimeType => $composableBuilder(
    column: $table.mimeType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get relativePath => $composableBuilder(
    column: $table.relativePath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sha256 => $composableBuilder(
    column: $table.sha256,
    builder: (column) => ColumnFilters(column),
  );

  $$EntriesTableFilterComposer get entryUuid {
    final $$EntriesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.entryUuid,
      referencedTable: $db.entries,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$EntriesTableFilterComposer(
            $db: $db,
            $table: $db.entries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AttachmentsTableOrderingComposer
    extends Composer<_$AppDatabase, $AttachmentsTable> {
  $$AttachmentsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ownerId => $composableBuilder(
    column: $table.ownerId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get syncSeq => $composableBuilder(
    column: $table.syncSeq,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get syncScope => $composableBuilder(
    column: $table.syncScope,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mimeType => $composableBuilder(
    column: $table.mimeType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get relativePath => $composableBuilder(
    column: $table.relativePath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sha256 => $composableBuilder(
    column: $table.sha256,
    builder: (column) => ColumnOrderings(column),
  );

  $$EntriesTableOrderingComposer get entryUuid {
    final $$EntriesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.entryUuid,
      referencedTable: $db.entries,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$EntriesTableOrderingComposer(
            $db: $db,
            $table: $db.entries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AttachmentsTableAnnotationComposer
    extends Composer<_$AppDatabase, $AttachmentsTable> {
  $$AttachmentsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uuid =>
      $composableBuilder(column: $table.uuid, builder: (column) => column);

  GeneratedColumn<String> get ownerId =>
      $composableBuilder(column: $table.ownerId, builder: (column) => column);

  GeneratedColumn<int> get syncSeq =>
      $composableBuilder(column: $table.syncSeq, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<String> get syncScope =>
      $composableBuilder(column: $table.syncScope, builder: (column) => column);

  GeneratedColumn<String> get mimeType =>
      $composableBuilder(column: $table.mimeType, builder: (column) => column);

  GeneratedColumn<String> get relativePath => $composableBuilder(
    column: $table.relativePath,
    builder: (column) => column,
  );

  GeneratedColumn<String> get sha256 =>
      $composableBuilder(column: $table.sha256, builder: (column) => column);

  $$EntriesTableAnnotationComposer get entryUuid {
    final $$EntriesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.entryUuid,
      referencedTable: $db.entries,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$EntriesTableAnnotationComposer(
            $db: $db,
            $table: $db.entries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AttachmentsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AttachmentsTable,
          AttachmentRow,
          $$AttachmentsTableFilterComposer,
          $$AttachmentsTableOrderingComposer,
          $$AttachmentsTableAnnotationComposer,
          $$AttachmentsTableCreateCompanionBuilder,
          $$AttachmentsTableUpdateCompanionBuilder,
          (AttachmentRow, $$AttachmentsTableReferences),
          AttachmentRow,
          PrefetchHooks Function({bool entryUuid})
        > {
  $$AttachmentsTableTableManager(_$AppDatabase db, $AttachmentsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AttachmentsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AttachmentsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AttachmentsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> uuid = const Value.absent(),
                Value<String> ownerId = const Value.absent(),
                Value<int> syncSeq = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<String> syncScope = const Value.absent(),
                Value<String> entryUuid = const Value.absent(),
                Value<String> mimeType = const Value.absent(),
                Value<String> relativePath = const Value.absent(),
                Value<String> sha256 = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AttachmentsCompanion(
                uuid: uuid,
                ownerId: ownerId,
                syncSeq: syncSeq,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                syncScope: syncScope,
                entryUuid: entryUuid,
                mimeType: mimeType,
                relativePath: relativePath,
                sha256: sha256,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String uuid,
                Value<String> ownerId = const Value.absent(),
                Value<int> syncSeq = const Value.absent(),
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                Value<String> syncScope = const Value.absent(),
                required String entryUuid,
                required String mimeType,
                required String relativePath,
                required String sha256,
                Value<int> rowid = const Value.absent(),
              }) => AttachmentsCompanion.insert(
                uuid: uuid,
                ownerId: ownerId,
                syncSeq: syncSeq,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                syncScope: syncScope,
                entryUuid: entryUuid,
                mimeType: mimeType,
                relativePath: relativePath,
                sha256: sha256,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AttachmentsTable, AttachmentRow>(table),
                  $$AttachmentsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({entryUuid = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (entryUuid) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.entryUuid,
                        referencedTable: $$AttachmentsTableReferences
                            ._entryUuidTable(db),
                        referencedColumn: $$AttachmentsTableReferences
                            ._entryUuidTable(db)
                            .uuid,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$AttachmentsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AttachmentsTable,
      AttachmentRow,
      $$AttachmentsTableFilterComposer,
      $$AttachmentsTableOrderingComposer,
      $$AttachmentsTableAnnotationComposer,
      $$AttachmentsTableCreateCompanionBuilder,
      $$AttachmentsTableUpdateCompanionBuilder,
      (AttachmentRow, $$AttachmentsTableReferences),
      AttachmentRow,
      PrefetchHooks Function({bool entryUuid})
    >;
typedef $$SchedulesTableCreateCompanionBuilder = SchedulesCompanion Function({
  required String uuid,
  Value<String> ownerId,
  Value<int> syncSeq,
  required int updatedAt,
  Value<int?> deletedAt,
  Value<String> syncScope,
  required String name,
  required String kind,
  Value<String> timingMode,
  Value<String?> cadenceUuid,
  Value<String?> providerUuid,
  Value<String?> merchantUuid,
  Value<String?> accountUuid,
  required String nextRunDate,
  Value<int?> remainingCycles,
  required String templateJson,
  Value<bool> active,
  Value<int> rowid,
});
typedef $$SchedulesTableUpdateCompanionBuilder = SchedulesCompanion Function({
  Value<String> uuid,
  Value<String> ownerId,
  Value<int> syncSeq,
  Value<int> updatedAt,
  Value<int?> deletedAt,
  Value<String> syncScope,
  Value<String> name,
  Value<String> kind,
  Value<String> timingMode,
  Value<String?> cadenceUuid,
  Value<String?> providerUuid,
  Value<String?> merchantUuid,
  Value<String?> accountUuid,
  Value<String> nextRunDate,
  Value<int?> remainingCycles,
  Value<String> templateJson,
  Value<bool> active,
  Value<int> rowid,
});

final class $$SchedulesTableReferences
    extends BaseReferences<_$AppDatabase, $SchedulesTable, ScheduleRow> {
  $$SchedulesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $ScheduleCadencesTable _cadenceUuidTable(_$AppDatabase db) => db
      .scheduleCadences
      .createAlias('schedules__cadence_uuid__schedule_cadences__uuid');

  $$ScheduleCadencesTableProcessedTableManager? get cadenceUuid {
    final $_column = $_itemColumn<String>('cadence_uuid');
    if ($_column == null) return null;
    final manager = $$ScheduleCadencesTableTableManager(
      $_db,
      $_db.scheduleCadences,
    ).filter((f) => f.uuid.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_cadenceUuidTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $ProvidersTable _providerUuidTable(_$AppDatabase db) =>
      db.providers.createAlias('schedules__provider_uuid__providers__uuid');

  $$ProvidersTableProcessedTableManager? get providerUuid {
    final $_column = $_itemColumn<String>('provider_uuid');
    if ($_column == null) return null;
    final manager = $$ProvidersTableTableManager(
      $_db,
      $_db.providers,
    ).filter((f) => f.uuid.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_providerUuidTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $MerchantsTable _merchantUuidTable(_$AppDatabase db) =>
      db.merchants.createAlias('schedules__merchant_uuid__merchants__uuid');

  $$MerchantsTableProcessedTableManager? get merchantUuid {
    final $_column = $_itemColumn<String>('merchant_uuid');
    if ($_column == null) return null;
    final manager = $$MerchantsTableTableManager(
      $_db,
      $_db.merchants,
    ).filter((f) => f.uuid.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_merchantUuidTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $AccountsTable _accountUuidTable(_$AppDatabase db) =>
      db.accounts.createAlias('schedules__account_uuid__accounts__uuid');

  $$AccountsTableProcessedTableManager? get accountUuid {
    final $_column = $_itemColumn<String>('account_uuid');
    if ($_column == null) return null;
    final manager = $$AccountsTableTableManager(
      $_db,
      $_db.accounts,
    ).filter((f) => f.uuid.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_accountUuidTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<
    $ScheduleOccurrencesTable,
    List<ScheduleOccurrenceRow>
  >
  _scheduleOccurrencesRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.scheduleOccurrences,
        aliasName: 'schedules__uuid__schedule_occurrences__schedule_uuid',
      );

  $$ScheduleOccurrencesTableProcessedTableManager get scheduleOccurrencesRefs {
    final manager =
        $$ScheduleOccurrencesTableTableManager(
          $_db,
          $_db.scheduleOccurrences,
        ).filter(
          (f) => f.scheduleUuid.uuid.sqlEquals($_itemColumn<String>('uuid')!),
        );

    final cache = $_typedResult.readTableOrNull(
      _scheduleOccurrencesRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$SchedulesTableFilterComposer
    extends Composer<_$AppDatabase, $SchedulesTable> {
  $$SchedulesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ownerId => $composableBuilder(
    column: $table.ownerId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get syncSeq => $composableBuilder(
    column: $table.syncSeq,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get syncScope => $composableBuilder(
    column: $table.syncScope,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get timingMode => $composableBuilder(
    column: $table.timingMode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get nextRunDate => $composableBuilder(
    column: $table.nextRunDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get remainingCycles => $composableBuilder(
    column: $table.remainingCycles,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get templateJson => $composableBuilder(
    column: $table.templateJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get active => $composableBuilder(
    column: $table.active,
    builder: (column) => ColumnFilters(column),
  );

  $$ScheduleCadencesTableFilterComposer get cadenceUuid {
    final $$ScheduleCadencesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.cadenceUuid,
      referencedTable: $db.scheduleCadences,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ScheduleCadencesTableFilterComposer(
            $db: $db,
            $table: $db.scheduleCadences,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$ProvidersTableFilterComposer get providerUuid {
    final $$ProvidersTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.providerUuid,
      referencedTable: $db.providers,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ProvidersTableFilterComposer(
            $db: $db,
            $table: $db.providers,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$MerchantsTableFilterComposer get merchantUuid {
    final $$MerchantsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.merchantUuid,
      referencedTable: $db.merchants,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MerchantsTableFilterComposer(
            $db: $db,
            $table: $db.merchants,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$AccountsTableFilterComposer get accountUuid {
    final $$AccountsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.accountUuid,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableFilterComposer(
            $db: $db,
            $table: $db.accounts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> scheduleOccurrencesRefs(
    Expression<bool> Function($$ScheduleOccurrencesTableFilterComposer f) f,
  ) {
    final $$ScheduleOccurrencesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.uuid,
      referencedTable: $db.scheduleOccurrences,
      getReferencedColumn: (t) => t.scheduleUuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ScheduleOccurrencesTableFilterComposer(
            $db: $db,
            $table: $db.scheduleOccurrences,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$SchedulesTableOrderingComposer
    extends Composer<_$AppDatabase, $SchedulesTable> {
  $$SchedulesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ownerId => $composableBuilder(
    column: $table.ownerId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get syncSeq => $composableBuilder(
    column: $table.syncSeq,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get syncScope => $composableBuilder(
    column: $table.syncScope,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get timingMode => $composableBuilder(
    column: $table.timingMode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get nextRunDate => $composableBuilder(
    column: $table.nextRunDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get remainingCycles => $composableBuilder(
    column: $table.remainingCycles,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get templateJson => $composableBuilder(
    column: $table.templateJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get active => $composableBuilder(
    column: $table.active,
    builder: (column) => ColumnOrderings(column),
  );

  $$ScheduleCadencesTableOrderingComposer get cadenceUuid {
    final $$ScheduleCadencesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.cadenceUuid,
      referencedTable: $db.scheduleCadences,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ScheduleCadencesTableOrderingComposer(
            $db: $db,
            $table: $db.scheduleCadences,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$ProvidersTableOrderingComposer get providerUuid {
    final $$ProvidersTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.providerUuid,
      referencedTable: $db.providers,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ProvidersTableOrderingComposer(
            $db: $db,
            $table: $db.providers,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$MerchantsTableOrderingComposer get merchantUuid {
    final $$MerchantsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.merchantUuid,
      referencedTable: $db.merchants,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MerchantsTableOrderingComposer(
            $db: $db,
            $table: $db.merchants,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$AccountsTableOrderingComposer get accountUuid {
    final $$AccountsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.accountUuid,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableOrderingComposer(
            $db: $db,
            $table: $db.accounts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$SchedulesTableAnnotationComposer
    extends Composer<_$AppDatabase, $SchedulesTable> {
  $$SchedulesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uuid =>
      $composableBuilder(column: $table.uuid, builder: (column) => column);

  GeneratedColumn<String> get ownerId =>
      $composableBuilder(column: $table.ownerId, builder: (column) => column);

  GeneratedColumn<int> get syncSeq =>
      $composableBuilder(column: $table.syncSeq, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<String> get syncScope =>
      $composableBuilder(column: $table.syncScope, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get timingMode => $composableBuilder(
    column: $table.timingMode,
    builder: (column) => column,
  );

  GeneratedColumn<String> get nextRunDate => $composableBuilder(
    column: $table.nextRunDate,
    builder: (column) => column,
  );

  GeneratedColumn<int> get remainingCycles => $composableBuilder(
    column: $table.remainingCycles,
    builder: (column) => column,
  );

  GeneratedColumn<String> get templateJson => $composableBuilder(
    column: $table.templateJson,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get active =>
      $composableBuilder(column: $table.active, builder: (column) => column);

  $$ScheduleCadencesTableAnnotationComposer get cadenceUuid {
    final $$ScheduleCadencesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.cadenceUuid,
      referencedTable: $db.scheduleCadences,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ScheduleCadencesTableAnnotationComposer(
            $db: $db,
            $table: $db.scheduleCadences,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$ProvidersTableAnnotationComposer get providerUuid {
    final $$ProvidersTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.providerUuid,
      referencedTable: $db.providers,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ProvidersTableAnnotationComposer(
            $db: $db,
            $table: $db.providers,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$MerchantsTableAnnotationComposer get merchantUuid {
    final $$MerchantsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.merchantUuid,
      referencedTable: $db.merchants,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MerchantsTableAnnotationComposer(
            $db: $db,
            $table: $db.merchants,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$AccountsTableAnnotationComposer get accountUuid {
    final $$AccountsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.accountUuid,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableAnnotationComposer(
            $db: $db,
            $table: $db.accounts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> scheduleOccurrencesRefs<T extends Object>(
    Expression<T> Function($$ScheduleOccurrencesTableAnnotationComposer a) f,
  ) {
    final $$ScheduleOccurrencesTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.uuid,
          referencedTable: $db.scheduleOccurrences,
          getReferencedColumn: (t) => t.scheduleUuid,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$ScheduleOccurrencesTableAnnotationComposer(
                $db: $db,
                $table: $db.scheduleOccurrences,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }
}

class $$SchedulesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SchedulesTable,
          ScheduleRow,
          $$SchedulesTableFilterComposer,
          $$SchedulesTableOrderingComposer,
          $$SchedulesTableAnnotationComposer,
          $$SchedulesTableCreateCompanionBuilder,
          $$SchedulesTableUpdateCompanionBuilder,
          (ScheduleRow, $$SchedulesTableReferences),
          ScheduleRow,
          PrefetchHooks Function({
            bool cadenceUuid,
            bool providerUuid,
            bool merchantUuid,
            bool accountUuid,
            bool scheduleOccurrencesRefs,
          })
        > {
  $$SchedulesTableTableManager(_$AppDatabase db, $SchedulesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SchedulesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SchedulesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SchedulesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> uuid = const Value.absent(),
                Value<String> ownerId = const Value.absent(),
                Value<int> syncSeq = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<String> syncScope = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String> timingMode = const Value.absent(),
                Value<String?> cadenceUuid = const Value.absent(),
                Value<String?> providerUuid = const Value.absent(),
                Value<String?> merchantUuid = const Value.absent(),
                Value<String?> accountUuid = const Value.absent(),
                Value<String> nextRunDate = const Value.absent(),
                Value<int?> remainingCycles = const Value.absent(),
                Value<String> templateJson = const Value.absent(),
                Value<bool> active = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SchedulesCompanion(
                uuid: uuid,
                ownerId: ownerId,
                syncSeq: syncSeq,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                syncScope: syncScope,
                name: name,
                kind: kind,
                timingMode: timingMode,
                cadenceUuid: cadenceUuid,
                providerUuid: providerUuid,
                merchantUuid: merchantUuid,
                accountUuid: accountUuid,
                nextRunDate: nextRunDate,
                remainingCycles: remainingCycles,
                templateJson: templateJson,
                active: active,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String uuid,
                Value<String> ownerId = const Value.absent(),
                Value<int> syncSeq = const Value.absent(),
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                Value<String> syncScope = const Value.absent(),
                required String name,
                required String kind,
                Value<String> timingMode = const Value.absent(),
                Value<String?> cadenceUuid = const Value.absent(),
                Value<String?> providerUuid = const Value.absent(),
                Value<String?> merchantUuid = const Value.absent(),
                Value<String?> accountUuid = const Value.absent(),
                required String nextRunDate,
                Value<int?> remainingCycles = const Value.absent(),
                required String templateJson,
                Value<bool> active = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SchedulesCompanion.insert(
                uuid: uuid,
                ownerId: ownerId,
                syncSeq: syncSeq,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                syncScope: syncScope,
                name: name,
                kind: kind,
                timingMode: timingMode,
                cadenceUuid: cadenceUuid,
                providerUuid: providerUuid,
                merchantUuid: merchantUuid,
                accountUuid: accountUuid,
                nextRunDate: nextRunDate,
                remainingCycles: remainingCycles,
                templateJson: templateJson,
                active: active,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SchedulesTable, ScheduleRow>(table),
                  $$SchedulesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                cadenceUuid = false,
                providerUuid = false,
                merchantUuid = false,
                accountUuid = false,
                scheduleOccurrencesRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (scheduleOccurrencesRefs) db.scheduleOccurrences,
                  ],
                  addJoins:
                      <
                        T extends TableManagerState<
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic
                        >
                      >(state) {
                        if (cadenceUuid) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.cadenceUuid,
                            referencedTable: $$SchedulesTableReferences
                                ._cadenceUuidTable(db),
                            referencedColumn: $$SchedulesTableReferences
                                ._cadenceUuidTable(db)
                                .uuid,
                          ) as T;
                        }
                        if (providerUuid) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.providerUuid,
                            referencedTable: $$SchedulesTableReferences
                                ._providerUuidTable(db),
                            referencedColumn: $$SchedulesTableReferences
                                ._providerUuidTable(db)
                                .uuid,
                          ) as T;
                        }
                        if (merchantUuid) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.merchantUuid,
                            referencedTable: $$SchedulesTableReferences
                                ._merchantUuidTable(db),
                            referencedColumn: $$SchedulesTableReferences
                                ._merchantUuidTable(db)
                                .uuid,
                          ) as T;
                        }
                        if (accountUuid) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.accountUuid,
                            referencedTable: $$SchedulesTableReferences
                                ._accountUuidTable(db),
                            referencedColumn: $$SchedulesTableReferences
                                ._accountUuidTable(db)
                                .uuid,
                          ) as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (scheduleOccurrencesRefs)
                        await $_getPrefetchedDataByColumns<
                          ScheduleRow,
                          $SchedulesTable,
                          ScheduleOccurrenceRow,
                          $ScheduleOccurrencesTable
                        >(
                          currentTable: table,
                          referencedTable: $$SchedulesTableReferences
                              ._scheduleOccurrencesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$SchedulesTableReferences(
                                db,
                                table,
                                p0,
                              ).scheduleOccurrencesRefs,
                          currentColumn: 'uuid',
                          referencedColumn: 'schedule_uuid',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$SchedulesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SchedulesTable,
      ScheduleRow,
      $$SchedulesTableFilterComposer,
      $$SchedulesTableOrderingComposer,
      $$SchedulesTableAnnotationComposer,
      $$SchedulesTableCreateCompanionBuilder,
      $$SchedulesTableUpdateCompanionBuilder,
      (ScheduleRow, $$SchedulesTableReferences),
      ScheduleRow,
      PrefetchHooks Function({
        bool cadenceUuid,
        bool providerUuid,
        bool merchantUuid,
        bool accountUuid,
        bool scheduleOccurrencesRefs,
      })
    >;
typedef $$ScheduleOccurrencesTableCreateCompanionBuilder =
    ScheduleOccurrencesCompanion Function({
      required String uuid,
      Value<String> ownerId,
      Value<int> syncSeq,
      required int updatedAt,
      Value<int?> deletedAt,
      Value<String> syncScope,
      required String scheduleUuid,
      Value<int> sequence,
      required String dueDate,
      required int amountMinor,
      required String currencyCode,
      Value<String> status,
      Value<String?> paidDate,
      Value<String?> linkedEntryUuid,
      Value<String?> memo,
      Value<int> rowid,
    });
typedef $$ScheduleOccurrencesTableUpdateCompanionBuilder =
    ScheduleOccurrencesCompanion Function({
      Value<String> uuid,
      Value<String> ownerId,
      Value<int> syncSeq,
      Value<int> updatedAt,
      Value<int?> deletedAt,
      Value<String> syncScope,
      Value<String> scheduleUuid,
      Value<int> sequence,
      Value<String> dueDate,
      Value<int> amountMinor,
      Value<String> currencyCode,
      Value<String> status,
      Value<String?> paidDate,
      Value<String?> linkedEntryUuid,
      Value<String?> memo,
      Value<int> rowid,
    });

final class $$ScheduleOccurrencesTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $ScheduleOccurrencesTable,
          ScheduleOccurrenceRow
        > {
  $$ScheduleOccurrencesTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $SchedulesTable _scheduleUuidTable(_$AppDatabase db) => db.schedules
      .createAlias('schedule_occurrences__schedule_uuid__schedules__uuid');

  $$SchedulesTableProcessedTableManager get scheduleUuid {
    final $_column = $_itemColumn<String>('schedule_uuid')!;

    final manager = $$SchedulesTableTableManager(
      $_db,
      $_db.schedules,
    ).filter((f) => f.uuid.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_scheduleUuidTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $CurrenciesTable _currencyCodeTable(_$AppDatabase db) => db.currencies
      .createAlias('schedule_occurrences__currency_code__currencies__code');

  $$CurrenciesTableProcessedTableManager get currencyCode {
    final $_column = $_itemColumn<String>('currency_code')!;

    final manager = $$CurrenciesTableTableManager(
      $_db,
      $_db.currencies,
    ).filter((f) => f.code.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_currencyCodeTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $EntriesTable _linkedEntryUuidTable(_$AppDatabase db) => db.entries
      .createAlias('schedule_occurrences__linked_entry_uuid__entries__uuid');

  $$EntriesTableProcessedTableManager? get linkedEntryUuid {
    final $_column = $_itemColumn<String>('linked_entry_uuid');
    if ($_column == null) return null;
    final manager = $$EntriesTableTableManager(
      $_db,
      $_db.entries,
    ).filter((f) => f.uuid.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_linkedEntryUuidTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$ScheduleOccurrencesTableFilterComposer
    extends Composer<_$AppDatabase, $ScheduleOccurrencesTable> {
  $$ScheduleOccurrencesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ownerId => $composableBuilder(
    column: $table.ownerId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get syncSeq => $composableBuilder(
    column: $table.syncSeq,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get syncScope => $composableBuilder(
    column: $table.syncScope,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sequence => $composableBuilder(
    column: $table.sequence,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get dueDate => $composableBuilder(
    column: $table.dueDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get amountMinor => $composableBuilder(
    column: $table.amountMinor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get paidDate => $composableBuilder(
    column: $table.paidDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get memo => $composableBuilder(
    column: $table.memo,
    builder: (column) => ColumnFilters(column),
  );

  $$SchedulesTableFilterComposer get scheduleUuid {
    final $$SchedulesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.scheduleUuid,
      referencedTable: $db.schedules,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SchedulesTableFilterComposer(
            $db: $db,
            $table: $db.schedules,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$CurrenciesTableFilterComposer get currencyCode {
    final $$CurrenciesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.currencyCode,
      referencedTable: $db.currencies,
      getReferencedColumn: (t) => t.code,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CurrenciesTableFilterComposer(
            $db: $db,
            $table: $db.currencies,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$EntriesTableFilterComposer get linkedEntryUuid {
    final $$EntriesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.linkedEntryUuid,
      referencedTable: $db.entries,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$EntriesTableFilterComposer(
            $db: $db,
            $table: $db.entries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ScheduleOccurrencesTableOrderingComposer
    extends Composer<_$AppDatabase, $ScheduleOccurrencesTable> {
  $$ScheduleOccurrencesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ownerId => $composableBuilder(
    column: $table.ownerId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get syncSeq => $composableBuilder(
    column: $table.syncSeq,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get syncScope => $composableBuilder(
    column: $table.syncScope,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sequence => $composableBuilder(
    column: $table.sequence,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get dueDate => $composableBuilder(
    column: $table.dueDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get amountMinor => $composableBuilder(
    column: $table.amountMinor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get paidDate => $composableBuilder(
    column: $table.paidDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get memo => $composableBuilder(
    column: $table.memo,
    builder: (column) => ColumnOrderings(column),
  );

  $$SchedulesTableOrderingComposer get scheduleUuid {
    final $$SchedulesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.scheduleUuid,
      referencedTable: $db.schedules,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SchedulesTableOrderingComposer(
            $db: $db,
            $table: $db.schedules,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$CurrenciesTableOrderingComposer get currencyCode {
    final $$CurrenciesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.currencyCode,
      referencedTable: $db.currencies,
      getReferencedColumn: (t) => t.code,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CurrenciesTableOrderingComposer(
            $db: $db,
            $table: $db.currencies,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$EntriesTableOrderingComposer get linkedEntryUuid {
    final $$EntriesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.linkedEntryUuid,
      referencedTable: $db.entries,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$EntriesTableOrderingComposer(
            $db: $db,
            $table: $db.entries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ScheduleOccurrencesTableAnnotationComposer
    extends Composer<_$AppDatabase, $ScheduleOccurrencesTable> {
  $$ScheduleOccurrencesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uuid =>
      $composableBuilder(column: $table.uuid, builder: (column) => column);

  GeneratedColumn<String> get ownerId =>
      $composableBuilder(column: $table.ownerId, builder: (column) => column);

  GeneratedColumn<int> get syncSeq =>
      $composableBuilder(column: $table.syncSeq, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<String> get syncScope =>
      $composableBuilder(column: $table.syncScope, builder: (column) => column);

  GeneratedColumn<int> get sequence =>
      $composableBuilder(column: $table.sequence, builder: (column) => column);

  GeneratedColumn<String> get dueDate =>
      $composableBuilder(column: $table.dueDate, builder: (column) => column);

  GeneratedColumn<int> get amountMinor => $composableBuilder(
    column: $table.amountMinor,
    builder: (column) => column,
  );

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<String> get paidDate =>
      $composableBuilder(column: $table.paidDate, builder: (column) => column);

  GeneratedColumn<String> get memo =>
      $composableBuilder(column: $table.memo, builder: (column) => column);

  $$SchedulesTableAnnotationComposer get scheduleUuid {
    final $$SchedulesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.scheduleUuid,
      referencedTable: $db.schedules,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SchedulesTableAnnotationComposer(
            $db: $db,
            $table: $db.schedules,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$CurrenciesTableAnnotationComposer get currencyCode {
    final $$CurrenciesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.currencyCode,
      referencedTable: $db.currencies,
      getReferencedColumn: (t) => t.code,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CurrenciesTableAnnotationComposer(
            $db: $db,
            $table: $db.currencies,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$EntriesTableAnnotationComposer get linkedEntryUuid {
    final $$EntriesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.linkedEntryUuid,
      referencedTable: $db.entries,
      getReferencedColumn: (t) => t.uuid,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$EntriesTableAnnotationComposer(
            $db: $db,
            $table: $db.entries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ScheduleOccurrencesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ScheduleOccurrencesTable,
          ScheduleOccurrenceRow,
          $$ScheduleOccurrencesTableFilterComposer,
          $$ScheduleOccurrencesTableOrderingComposer,
          $$ScheduleOccurrencesTableAnnotationComposer,
          $$ScheduleOccurrencesTableCreateCompanionBuilder,
          $$ScheduleOccurrencesTableUpdateCompanionBuilder,
          (ScheduleOccurrenceRow, $$ScheduleOccurrencesTableReferences),
          ScheduleOccurrenceRow,
          PrefetchHooks Function({
            bool scheduleUuid,
            bool currencyCode,
            bool linkedEntryUuid,
          })
        > {
  $$ScheduleOccurrencesTableTableManager(
    _$AppDatabase db,
    $ScheduleOccurrencesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ScheduleOccurrencesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ScheduleOccurrencesTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$ScheduleOccurrencesTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> uuid = const Value.absent(),
                Value<String> ownerId = const Value.absent(),
                Value<int> syncSeq = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<String> syncScope = const Value.absent(),
                Value<String> scheduleUuid = const Value.absent(),
                Value<int> sequence = const Value.absent(),
                Value<String> dueDate = const Value.absent(),
                Value<int> amountMinor = const Value.absent(),
                Value<String> currencyCode = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<String?> paidDate = const Value.absent(),
                Value<String?> linkedEntryUuid = const Value.absent(),
                Value<String?> memo = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ScheduleOccurrencesCompanion(
                uuid: uuid,
                ownerId: ownerId,
                syncSeq: syncSeq,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                syncScope: syncScope,
                scheduleUuid: scheduleUuid,
                sequence: sequence,
                dueDate: dueDate,
                amountMinor: amountMinor,
                currencyCode: currencyCode,
                status: status,
                paidDate: paidDate,
                linkedEntryUuid: linkedEntryUuid,
                memo: memo,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String uuid,
                Value<String> ownerId = const Value.absent(),
                Value<int> syncSeq = const Value.absent(),
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                Value<String> syncScope = const Value.absent(),
                required String scheduleUuid,
                Value<int> sequence = const Value.absent(),
                required String dueDate,
                required int amountMinor,
                required String currencyCode,
                Value<String> status = const Value.absent(),
                Value<String?> paidDate = const Value.absent(),
                Value<String?> linkedEntryUuid = const Value.absent(),
                Value<String?> memo = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ScheduleOccurrencesCompanion.insert(
                uuid: uuid,
                ownerId: ownerId,
                syncSeq: syncSeq,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                syncScope: syncScope,
                scheduleUuid: scheduleUuid,
                sequence: sequence,
                dueDate: dueDate,
                amountMinor: amountMinor,
                currencyCode: currencyCode,
                status: status,
                paidDate: paidDate,
                linkedEntryUuid: linkedEntryUuid,
                memo: memo,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ScheduleOccurrencesTable, ScheduleOccurrenceRow>(
                    table,
                  ),
                  $$ScheduleOccurrencesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                scheduleUuid = false,
                currencyCode = false,
                linkedEntryUuid = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [],
                  addJoins:
                      <
                        T extends TableManagerState<
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic
                        >
                      >(state) {
                        if (scheduleUuid) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.scheduleUuid,
                            referencedTable:
                                $$ScheduleOccurrencesTableReferences
                                    ._scheduleUuidTable(db),
                            referencedColumn:
                                $$ScheduleOccurrencesTableReferences
                                    ._scheduleUuidTable(db)
                                    .uuid,
                          ) as T;
                        }
                        if (currencyCode) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.currencyCode,
                            referencedTable:
                                $$ScheduleOccurrencesTableReferences
                                    ._currencyCodeTable(db),
                            referencedColumn:
                                $$ScheduleOccurrencesTableReferences
                                    ._currencyCodeTable(db)
                                    .code,
                          ) as T;
                        }
                        if (linkedEntryUuid) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.linkedEntryUuid,
                            referencedTable:
                                $$ScheduleOccurrencesTableReferences
                                    ._linkedEntryUuidTable(db),
                            referencedColumn:
                                $$ScheduleOccurrencesTableReferences
                                    ._linkedEntryUuidTable(db)
                                    .uuid,
                          ) as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [];
                  },
                );
              },
        ),
      );
}

typedef $$ScheduleOccurrencesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ScheduleOccurrencesTable,
      ScheduleOccurrenceRow,
      $$ScheduleOccurrencesTableFilterComposer,
      $$ScheduleOccurrencesTableOrderingComposer,
      $$ScheduleOccurrencesTableAnnotationComposer,
      $$ScheduleOccurrencesTableCreateCompanionBuilder,
      $$ScheduleOccurrencesTableUpdateCompanionBuilder,
      (ScheduleOccurrenceRow, $$ScheduleOccurrencesTableReferences),
      ScheduleOccurrenceRow,
      PrefetchHooks Function({
        bool scheduleUuid,
        bool currencyCode,
        bool linkedEntryUuid,
      })
    >;
typedef $$StagedEventsTableCreateCompanionBuilder =
    StagedEventsCompanion Function({
      required String uuid,
      required int receivedAt,
      required String androidPackage,
      required String rawTitle,
      required String rawBody,
      Value<int?> parsedAmountMinor,
      Value<String?> parsedCurrency,
      Value<String?> resolvedProviderUuid,
      Value<String?> resolvedMerchantUuid,
      required String dedupeHash,
      Value<String?> notificationKey,
      Value<String> status,
      Value<String?> linkedEntryUuid,
      Value<int> rowid,
    });
typedef $$StagedEventsTableUpdateCompanionBuilder =
    StagedEventsCompanion Function({
      Value<String> uuid,
      Value<int> receivedAt,
      Value<String> androidPackage,
      Value<String> rawTitle,
      Value<String> rawBody,
      Value<int?> parsedAmountMinor,
      Value<String?> parsedCurrency,
      Value<String?> resolvedProviderUuid,
      Value<String?> resolvedMerchantUuid,
      Value<String> dedupeHash,
      Value<String?> notificationKey,
      Value<String> status,
      Value<String?> linkedEntryUuid,
      Value<int> rowid,
    });

class $$StagedEventsTableFilterComposer
    extends Composer<_$AppDatabase, $StagedEventsTable> {
  $$StagedEventsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get receivedAt => $composableBuilder(
    column: $table.receivedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get androidPackage => $composableBuilder(
    column: $table.androidPackage,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get rawTitle => $composableBuilder(
    column: $table.rawTitle,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get rawBody => $composableBuilder(
    column: $table.rawBody,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get parsedAmountMinor => $composableBuilder(
    column: $table.parsedAmountMinor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get parsedCurrency => $composableBuilder(
    column: $table.parsedCurrency,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get resolvedProviderUuid => $composableBuilder(
    column: $table.resolvedProviderUuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get resolvedMerchantUuid => $composableBuilder(
    column: $table.resolvedMerchantUuid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get dedupeHash => $composableBuilder(
    column: $table.dedupeHash,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get notificationKey => $composableBuilder(
    column: $table.notificationKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get linkedEntryUuid => $composableBuilder(
    column: $table.linkedEntryUuid,
    builder: (column) => ColumnFilters(column),
  );
}

class $$StagedEventsTableOrderingComposer
    extends Composer<_$AppDatabase, $StagedEventsTable> {
  $$StagedEventsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uuid => $composableBuilder(
    column: $table.uuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get receivedAt => $composableBuilder(
    column: $table.receivedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get androidPackage => $composableBuilder(
    column: $table.androidPackage,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get rawTitle => $composableBuilder(
    column: $table.rawTitle,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get rawBody => $composableBuilder(
    column: $table.rawBody,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get parsedAmountMinor => $composableBuilder(
    column: $table.parsedAmountMinor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get parsedCurrency => $composableBuilder(
    column: $table.parsedCurrency,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get resolvedProviderUuid => $composableBuilder(
    column: $table.resolvedProviderUuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get resolvedMerchantUuid => $composableBuilder(
    column: $table.resolvedMerchantUuid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get dedupeHash => $composableBuilder(
    column: $table.dedupeHash,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get notificationKey => $composableBuilder(
    column: $table.notificationKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get linkedEntryUuid => $composableBuilder(
    column: $table.linkedEntryUuid,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$StagedEventsTableAnnotationComposer
    extends Composer<_$AppDatabase, $StagedEventsTable> {
  $$StagedEventsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uuid =>
      $composableBuilder(column: $table.uuid, builder: (column) => column);

  GeneratedColumn<int> get receivedAt => $composableBuilder(
    column: $table.receivedAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get androidPackage => $composableBuilder(
    column: $table.androidPackage,
    builder: (column) => column,
  );

  GeneratedColumn<String> get rawTitle =>
      $composableBuilder(column: $table.rawTitle, builder: (column) => column);

  GeneratedColumn<String> get rawBody =>
      $composableBuilder(column: $table.rawBody, builder: (column) => column);

  GeneratedColumn<int> get parsedAmountMinor => $composableBuilder(
    column: $table.parsedAmountMinor,
    builder: (column) => column,
  );

  GeneratedColumn<String> get parsedCurrency => $composableBuilder(
    column: $table.parsedCurrency,
    builder: (column) => column,
  );

  GeneratedColumn<String> get resolvedProviderUuid => $composableBuilder(
    column: $table.resolvedProviderUuid,
    builder: (column) => column,
  );

  GeneratedColumn<String> get resolvedMerchantUuid => $composableBuilder(
    column: $table.resolvedMerchantUuid,
    builder: (column) => column,
  );

  GeneratedColumn<String> get dedupeHash => $composableBuilder(
    column: $table.dedupeHash,
    builder: (column) => column,
  );

  GeneratedColumn<String> get notificationKey => $composableBuilder(
    column: $table.notificationKey,
    builder: (column) => column,
  );

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<String> get linkedEntryUuid => $composableBuilder(
    column: $table.linkedEntryUuid,
    builder: (column) => column,
  );
}

class $$StagedEventsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $StagedEventsTable,
          StagedEventRow,
          $$StagedEventsTableFilterComposer,
          $$StagedEventsTableOrderingComposer,
          $$StagedEventsTableAnnotationComposer,
          $$StagedEventsTableCreateCompanionBuilder,
          $$StagedEventsTableUpdateCompanionBuilder,
          (
            StagedEventRow,
            BaseReferences<_$AppDatabase, $StagedEventsTable, StagedEventRow>,
          ),
          StagedEventRow,
          PrefetchHooks Function()
        > {
  $$StagedEventsTableTableManager(_$AppDatabase db, $StagedEventsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$StagedEventsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$StagedEventsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$StagedEventsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> uuid = const Value.absent(),
                Value<int> receivedAt = const Value.absent(),
                Value<String> androidPackage = const Value.absent(),
                Value<String> rawTitle = const Value.absent(),
                Value<String> rawBody = const Value.absent(),
                Value<int?> parsedAmountMinor = const Value.absent(),
                Value<String?> parsedCurrency = const Value.absent(),
                Value<String?> resolvedProviderUuid = const Value.absent(),
                Value<String?> resolvedMerchantUuid = const Value.absent(),
                Value<String> dedupeHash = const Value.absent(),
                Value<String?> notificationKey = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<String?> linkedEntryUuid = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => StagedEventsCompanion(
                uuid: uuid,
                receivedAt: receivedAt,
                androidPackage: androidPackage,
                rawTitle: rawTitle,
                rawBody: rawBody,
                parsedAmountMinor: parsedAmountMinor,
                parsedCurrency: parsedCurrency,
                resolvedProviderUuid: resolvedProviderUuid,
                resolvedMerchantUuid: resolvedMerchantUuid,
                dedupeHash: dedupeHash,
                notificationKey: notificationKey,
                status: status,
                linkedEntryUuid: linkedEntryUuid,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String uuid,
                required int receivedAt,
                required String androidPackage,
                required String rawTitle,
                required String rawBody,
                Value<int?> parsedAmountMinor = const Value.absent(),
                Value<String?> parsedCurrency = const Value.absent(),
                Value<String?> resolvedProviderUuid = const Value.absent(),
                Value<String?> resolvedMerchantUuid = const Value.absent(),
                required String dedupeHash,
                Value<String?> notificationKey = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<String?> linkedEntryUuid = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => StagedEventsCompanion.insert(
                uuid: uuid,
                receivedAt: receivedAt,
                androidPackage: androidPackage,
                rawTitle: rawTitle,
                rawBody: rawBody,
                parsedAmountMinor: parsedAmountMinor,
                parsedCurrency: parsedCurrency,
                resolvedProviderUuid: resolvedProviderUuid,
                resolvedMerchantUuid: resolvedMerchantUuid,
                dedupeHash: dedupeHash,
                notificationKey: notificationKey,
                status: status,
                linkedEntryUuid: linkedEntryUuid,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$StagedEventsTable, StagedEventRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $StagedEventsTable,
                    StagedEventRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$StagedEventsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $StagedEventsTable,
      StagedEventRow,
      $$StagedEventsTableFilterComposer,
      $$StagedEventsTableOrderingComposer,
      $$StagedEventsTableAnnotationComposer,
      $$StagedEventsTableCreateCompanionBuilder,
      $$StagedEventsTableUpdateCompanionBuilder,
      (
        StagedEventRow,
        BaseReferences<_$AppDatabase, $StagedEventsTable, StagedEventRow>,
      ),
      StagedEventRow,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$CurrenciesTableTableManager get currencies =>
      $$CurrenciesTableTableManager(_db, _db.currencies);
  $$AccountGroupsTableTableManager get accountGroups =>
      $$AccountGroupsTableTableManager(_db, _db.accountGroups);
  $$ProvidersTableTableManager get providers =>
      $$ProvidersTableTableManager(_db, _db.providers);
  $$AccountsTableTableManager get accounts =>
      $$AccountsTableTableManager(_db, _db.accounts);
  $$LedgerTagsTableTableManager get ledgerTags =>
      $$LedgerTagsTableTableManager(_db, _db.ledgerTags);
  $$MerchantsTableTableManager get merchants =>
      $$MerchantsTableTableManager(_db, _db.merchants);
  $$EntriesTableTableManager get entries =>
      $$EntriesTableTableManager(_db, _db.entries);
  $$PeopleTableTableManager get people =>
      $$PeopleTableTableManager(_db, _db.people);
  $$PostingsTableTableManager get postings =>
      $$PostingsTableTableManager(_db, _db.postings);
  $$PostingTagsTableTableManager get postingTags =>
      $$PostingTagsTableTableManager(_db, _db.postingTags);
  $$ScheduleCadencesTableTableManager get scheduleCadences =>
      $$ScheduleCadencesTableTableManager(_db, _db.scheduleCadences);
  $$PersonContactsTableTableManager get personContacts =>
      $$PersonContactsTableTableManager(_db, _db.personContacts);
  $$PersonChannelsTableTableManager get personChannels =>
      $$PersonChannelsTableTableManager(_db, _db.personChannels);
  $$ProviderPackagesTableTableManager get providerPackages =>
      $$ProviderPackagesTableTableManager(_db, _db.providerPackages);
  $$MerchantAliasesTableTableManager get merchantAliases =>
      $$MerchantAliasesTableTableManager(_db, _db.merchantAliases);
  $$ReconciliationsTableTableManager get reconciliations =>
      $$ReconciliationsTableTableManager(_db, _db.reconciliations);
  $$ReceiptItemsTableTableManager get receiptItems =>
      $$ReceiptItemsTableTableManager(_db, _db.receiptItems);
  $$ReceiptItemAssigneesTableTableManager get receiptItemAssignees =>
      $$ReceiptItemAssigneesTableTableManager(_db, _db.receiptItemAssignees);
  $$AttachmentsTableTableManager get attachments =>
      $$AttachmentsTableTableManager(_db, _db.attachments);
  $$SchedulesTableTableManager get schedules =>
      $$SchedulesTableTableManager(_db, _db.schedules);
  $$ScheduleOccurrencesTableTableManager get scheduleOccurrences =>
      $$ScheduleOccurrencesTableTableManager(_db, _db.scheduleOccurrences);
  $$StagedEventsTableTableManager get stagedEvents =>
      $$StagedEventsTableTableManager(_db, _db.stagedEvents);
}
