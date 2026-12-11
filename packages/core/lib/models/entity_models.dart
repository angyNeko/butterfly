// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'sync_meta.dart';

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Table 7: `people`.
class Person {
  final String uuid;
  final String name;
  final bool isSelf;
  final String? avatarColor;

  /// Optional default receiving wallet (`accounts.uuid`) that this person
  /// usually sends payments to (pre-selected when sharing collection receipts
  /// or recording collections).
  final String? defaultCollectionAccountUuid;

  final bool archived;
  final SyncMeta sync;

  const Person({
    required this.uuid,
    required this.name,
    this.isSelf = false,
    this.avatarColor,
    this.defaultCollectionAccountUuid,
    this.archived = false,
    this.sync = const SyncMeta(),
  });

  Person copyWith({
    String? uuid,
    String? name,
    bool? isSelf,
    String? avatarColor,
    bool clearAvatarColor = false,
    String? defaultCollectionAccountUuid,
    bool clearDefaultCollectionAccountUuid = false,
    bool? archived,
    SyncMeta? sync,
  }) {
    return Person(
      uuid: uuid ?? this.uuid,
      name: name ?? this.name,
      isSelf: isSelf ?? this.isSelf,
      avatarColor: clearAvatarColor ? null : (avatarColor ?? this.avatarColor),
      defaultCollectionAccountUuid: clearDefaultCollectionAccountUuid
          ? null
          : (defaultCollectionAccountUuid ?? this.defaultCollectionAccountUuid),
      archived: archived ?? this.archived,
      sync: sync ?? this.sync,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Person &&
          uuid == other.uuid &&
          name == other.name &&
          isSelf == other.isSelf &&
          avatarColor == other.avatarColor &&
          defaultCollectionAccountUuid == other.defaultCollectionAccountUuid &&
          archived == other.archived &&
          sync == other.sync;

  @override
  int get hashCode => Object.hash(
        uuid,
        name,
        isSelf,
        avatarColor,
        defaultCollectionAccountUuid,
        archived,
        sync,
      );
}

/// Table 8: `person_contacts`.
class PersonContact {
  final String uuid;
  final String personUuid;
  final String label;
  final String? phone;
  final String? email;
  final bool isPrimary;
  final SyncMeta sync;

  const PersonContact({
    required this.uuid,
    required this.personUuid,
    required this.label,
    this.phone,
    this.email,
    this.isPrimary = false,
    this.sync = const SyncMeta(),
  });

  PersonContact copyWith({
    String? uuid,
    String? personUuid,
    String? label,
    String? phone,
    bool clearPhone = false,
    String? email,
    bool clearEmail = false,
    bool? isPrimary,
    SyncMeta? sync,
  }) {
    return PersonContact(
      uuid: uuid ?? this.uuid,
      personUuid: personUuid ?? this.personUuid,
      label: label ?? this.label,
      phone: clearPhone ? null : (phone ?? this.phone),
      email: clearEmail ? null : (email ?? this.email),
      isPrimary: isPrimary ?? this.isPrimary,
      sync: sync ?? this.sync,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PersonContact &&
          uuid == other.uuid &&
          personUuid == other.personUuid &&
          label == other.label &&
          phone == other.phone &&
          email == other.email &&
          isPrimary == other.isPrimary &&
          sync == other.sync;

  @override
  int get hashCode =>
      Object.hash(uuid, personUuid, label, phone, email, isPrimary, sync);
}

/// Table 9: `person_channels`.
class PersonChannel {
  final String uuid;
  final String personUuid;
  final String providerUuid;
  final String accountNumber;
  final String? accountName;
  final String? senderAlias;
  final SyncMeta sync;

  const PersonChannel({
    required this.uuid,
    required this.personUuid,
    required this.providerUuid,
    required this.accountNumber,
    this.accountName,
    this.senderAlias,
    this.sync = const SyncMeta(),
  });

  PersonChannel copyWith({
    String? uuid,
    String? personUuid,
    String? providerUuid,
    String? accountNumber,
    String? accountName,
    bool clearAccountName = false,
    String? senderAlias,
    bool clearSenderAlias = false,
    SyncMeta? sync,
  }) {
    return PersonChannel(
      uuid: uuid ?? this.uuid,
      personUuid: personUuid ?? this.personUuid,
      providerUuid: providerUuid ?? this.providerUuid,
      accountNumber: accountNumber ?? this.accountNumber,
      accountName: clearAccountName ? null : (accountName ?? this.accountName),
      senderAlias: clearSenderAlias ? null : (senderAlias ?? this.senderAlias),
      sync: sync ?? this.sync,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PersonChannel &&
          uuid == other.uuid &&
          personUuid == other.personUuid &&
          providerUuid == other.providerUuid &&
          accountNumber == other.accountNumber &&
          accountName == other.accountName &&
          senderAlias == other.senderAlias &&
          sync == other.sync;

  @override
  int get hashCode => Object.hash(
        uuid,
        personUuid,
        providerUuid,
        accountNumber,
        accountName,
        senderAlias,
        sync,
      );
}

/// Aggregate view combining a [Person] with their decoupled contacts & payment channels.
class PersonWithDetails {
  final Person person;
  final List<PersonContact> contacts;
  final List<PersonChannel> channels;

  const PersonWithDetails({
    required this.person,
    this.contacts = const [],
    this.channels = const [],
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PersonWithDetails &&
          person == other.person &&
          _listEquals(contacts, other.contacts) &&
          _listEquals(channels, other.channels);

  @override
  int get hashCode => Object.hash(
        person,
        Object.hashAll(contacts),
        Object.hashAll(channels),
      );
}

/// Table 10: `providers` (financial institutions and platforms).
class FinancialProvider {
  final String uuid;
  final String name;
  final String? iconKey;
  final String? colorHex;
  final bool archived;
  final SyncMeta sync;

  const FinancialProvider({
    required this.uuid,
    required this.name,
    this.iconKey,
    this.colorHex,
    this.archived = false,
    this.sync = const SyncMeta(),
  });

  FinancialProvider copyWith({
    String? uuid,
    String? name,
    String? iconKey,
    bool clearIconKey = false,
    String? colorHex,
    bool clearColorHex = false,
    bool? archived,
    SyncMeta? sync,
  }) {
    return FinancialProvider(
      uuid: uuid ?? this.uuid,
      name: name ?? this.name,
      iconKey: clearIconKey ? null : (iconKey ?? this.iconKey),
      colorHex: clearColorHex ? null : (colorHex ?? this.colorHex),
      archived: archived ?? this.archived,
      sync: sync ?? this.sync,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FinancialProvider &&
          uuid == other.uuid &&
          name == other.name &&
          iconKey == other.iconKey &&
          colorHex == other.colorHex &&
          archived == other.archived &&
          sync == other.sync;

  @override
  int get hashCode =>
      Object.hash(uuid, name, iconKey, colorHex, archived, sync);
}

/// Table 11: `provider_packages` (non-hardcoded Android notification routing).
class ProviderPackage {
  final String uuid;
  final String providerUuid;
  final String androidPackage;
  final int priority;
  final bool active;
  final SyncMeta sync;

  const ProviderPackage({
    required this.uuid,
    required this.providerUuid,
    required this.androidPackage,
    this.priority = 10,
    this.active = true,
    this.sync = const SyncMeta(),
  });

  ProviderPackage copyWith({
    String? uuid,
    String? providerUuid,
    String? androidPackage,
    int? priority,
    bool? active,
    SyncMeta? sync,
  }) {
    return ProviderPackage(
      uuid: uuid ?? this.uuid,
      providerUuid: providerUuid ?? this.providerUuid,
      androidPackage: androidPackage ?? this.androidPackage,
      priority: priority ?? this.priority,
      active: active ?? this.active,
      sync: sync ?? this.sync,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ProviderPackage &&
          uuid == other.uuid &&
          providerUuid == other.providerUuid &&
          androidPackage == other.androidPackage &&
          priority == other.priority &&
          active == other.active &&
          sync == other.sync;

  @override
  int get hashCode =>
      Object.hash(uuid, providerUuid, androidPackage, priority, active, sync);
}

/// Table 12: `merchants` (stores, billers, and employers).
class Merchant {
  final String uuid;
  final String? parentUuid;
  final String name;
  final String? defaultExpenseAccountUuid;
  final String? defaultTagUuid;
  final bool archived;
  final SyncMeta sync;

  const Merchant({
    required this.uuid,
    this.parentUuid,
    required this.name,
    this.defaultExpenseAccountUuid,
    this.defaultTagUuid,
    this.archived = false,
    this.sync = const SyncMeta(),
  });

  Merchant copyWith({
    String? uuid,
    String? parentUuid,
    bool clearParentUuid = false,
    String? name,
    String? defaultExpenseAccountUuid,
    bool clearDefaultExpenseAccountUuid = false,
    String? defaultTagUuid,
    bool clearDefaultTagUuid = false,
    bool? archived,
    SyncMeta? sync,
  }) {
    return Merchant(
      uuid: uuid ?? this.uuid,
      parentUuid: clearParentUuid ? null : (parentUuid ?? this.parentUuid),
      name: name ?? this.name,
      defaultExpenseAccountUuid: clearDefaultExpenseAccountUuid
          ? null
          : (defaultExpenseAccountUuid ?? this.defaultExpenseAccountUuid),
      defaultTagUuid:
          clearDefaultTagUuid ? null : (defaultTagUuid ?? this.defaultTagUuid),
      archived: archived ?? this.archived,
      sync: sync ?? this.sync,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Merchant &&
          uuid == other.uuid &&
          parentUuid == other.parentUuid &&
          name == other.name &&
          defaultExpenseAccountUuid == other.defaultExpenseAccountUuid &&
          defaultTagUuid == other.defaultTagUuid &&
          archived == other.archived &&
          sync == other.sync;

  @override
  int get hashCode => Object.hash(
        uuid,
        parentUuid,
        name,
        defaultExpenseAccountUuid,
        defaultTagUuid,
        archived,
        sync,
      );
}

/// Table 13: `merchant_aliases` (learned OCR & notification string rules).
class MerchantAlias {
  final String uuid;
  final String merchantUuid;
  final String rawPattern;
  final String? defaultAccountUuid;
  final SyncMeta sync;

  const MerchantAlias({
    required this.uuid,
    required this.merchantUuid,
    required this.rawPattern,
    this.defaultAccountUuid,
    this.sync = const SyncMeta(),
  });

  MerchantAlias copyWith({
    String? uuid,
    String? merchantUuid,
    String? rawPattern,
    String? defaultAccountUuid,
    bool clearDefaultAccountUuid = false,
    SyncMeta? sync,
  }) {
    return MerchantAlias(
      uuid: uuid ?? this.uuid,
      merchantUuid: merchantUuid ?? this.merchantUuid,
      rawPattern: rawPattern ?? this.rawPattern,
      defaultAccountUuid: clearDefaultAccountUuid
          ? null
          : (defaultAccountUuid ?? this.defaultAccountUuid),
      sync: sync ?? this.sync,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MerchantAlias &&
          uuid == other.uuid &&
          merchantUuid == other.merchantUuid &&
          rawPattern == other.rawPattern &&
          defaultAccountUuid == other.defaultAccountUuid &&
          sync == other.sync;

  @override
  int get hashCode =>
      Object.hash(uuid, merchantUuid, rawPattern, defaultAccountUuid, sync);
}
