// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

/// A single top-level EMVCo Merchant-Presented Mode (MPM) Tag-Length-Value
/// entry, such as Tag `00` (Payload Format Indicator) or Tag `54` (Amount).
///
/// Per EMV QRCPS-MPM §3.1 / Annex B.7, TLV lengths count Unicode characters
/// (code points / runes), whereas Tag `63` CRC-16 is computed over UTF-8
/// bytes. When parsing a non-compliant issuer payload that counted UTF-8
/// bytes instead of characters, [useByteLength] preserves its original wire
/// length so untouched tags round-trip byte-for-byte.
class EmvTlvEntry {
  final String tag;
  final String value;
  final bool useByteLength;

  const EmvTlvEntry(
    this.tag,
    this.value, {
    this.useByteLength = false,
  });

  String encode() {
    final count =
        useByteLength ? utf8.encode(value).length : value.runes.length;
    if (count < 0 || count > 99) {
      throw RangeError.range(
        count,
        0,
        99,
        'length',
        'EMVCo TLV length for tag $tag must be between 00 and 99',
      );
    }
    final len = count.toString().padLeft(2, '0');
    return '$tag$len$value';
  }
}

/// Computes the EMVCo QR Code CRC-16/CCITT-FALSE checksum (ISO/IEC 13239;
/// polynomial `0x1021`, initial value `0xFFFF`, no reflection, no final XOR)
/// over the UTF-8 encoded bytes of [payloadUpTo6304], formatted as a
/// 4-character uppercase hexadecimal string.
String computeEmvQrCrc16(String payloadUpTo6304) {
  var crc = 0xFFFF;
  for (final byte in utf8.encode(payloadUpTo6304)) {
    crc ^= (byte & 0xFF) << 8;
    for (var bit = 0; bit < 8; bit++) {
      if ((crc & 0x8000) != 0) {
        crc = ((crc << 1) ^ 0x1021) & 0xFFFF;
      } else {
        crc = (crc << 1) & 0xFFFF;
      }
    }
  }
  return crc.toRadixString(16).toUpperCase().padLeft(4, '0');
}

/// Parsed representation of an EMVCo Merchant-Presented Mode (MPM) payment QR
/// payload — including BSP **QR Ph / InstaPay** P2P & P2M codes used by Maya,
/// GCash, GoTyme, SeaBank, and Philippine banks.
///
/// Preserves all institution-specific account templates (Tags `26`–`51`) and
/// additional data (Tag `62`) byte-for-byte while supporting safe Tag `54`
/// (Transaction Amount) injection and Tag `63` (CRC-16) recalculation.
class EmvQrPayload {
  static final RegExp _hexCrcRe = RegExp(r'^[0-9A-Fa-f]{4}$');

  final String raw;
  final List<EmvTlvEntry> entries;

  const EmvQrPayload._(this.raw, this.entries);

  static bool _isAsciiDigit(int codeUnit) =>
      codeUnit >= 0x30 && codeUnit <= 0x39;

  static List<EmvTlvEntry>? _parseEntriesByRunes(String input) {
    final runes = input.runes.toList(growable: false);
    final entries = <EmvTlvEntry>[];
    var i = 0;
    while (i < runes.length) {
      if (i + 4 > runes.length) return null;
      if (!_isAsciiDigit(runes[i]) ||
          !_isAsciiDigit(runes[i + 1]) ||
          !_isAsciiDigit(runes[i + 2]) ||
          !_isAsciiDigit(runes[i + 3])) {
        return null;
      }
      final tag = String.fromCharCodes(runes.sublist(i, i + 2));
      final len = (runes[i + 2] - 0x30) * 10 + (runes[i + 3] - 0x30);
      if (i + 4 + len > runes.length) return null;
      final val = String.fromCharCodes(runes.sublist(i + 4, i + 4 + len));
      entries.add(EmvTlvEntry(tag, val));
      i += 4 + len;
    }
    return entries;
  }

  static List<EmvTlvEntry>? _parseEntriesByUtf8Bytes(String input) {
    final bytes = utf8.encode(input);
    final entries = <EmvTlvEntry>[];
    var i = 0;
    while (i < bytes.length) {
      if (i + 4 > bytes.length) return null;
      if (!_isAsciiDigit(bytes[i]) ||
          !_isAsciiDigit(bytes[i + 1]) ||
          !_isAsciiDigit(bytes[i + 2]) ||
          !_isAsciiDigit(bytes[i + 3])) {
        return null;
      }
      final tag = String.fromCharCodes(bytes.sublist(i, i + 2));
      final len = (bytes[i + 2] - 0x30) * 10 + (bytes[i + 3] - 0x30);
      if (i + 4 + len > bytes.length) return null;
      try {
        final val = utf8.decode(
          bytes.sublist(i + 4, i + 4 + len),
          allowMalformed: false,
        );
        entries.add(EmvTlvEntry(tag, val, useByteLength: true));
      } on FormatException {
        return null;
      }
      i += 4 + len;
    }
    return entries;
  }

  /// Parses [raw] if and only if it is a structurally valid EMVCo MPM QR code
  /// (`000201...`) with a matching Tag `63` CRC-16/CCITT-FALSE checksum.
  static EmvQrPayload? tryParse(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.length < 16 || !trimmed.startsWith('000201')) return null;

    // Prefer EMVCo-compliant character (Unicode code point) TLV lengths,
    // falling back to UTF-8 byte lengths for non-compliant issuers.
    List<EmvTlvEntry>? entries = _parseEntriesByRunes(trimmed);
    if (entries == null || entries.isEmpty || entries.last.tag != '63') {
      entries = _parseEntriesByUtf8Bytes(trimmed);
    }
    if (entries == null || entries.isEmpty || entries.last.tag != '63') {
      return null;
    }

    final crcEntry = entries.last;
    if (!_hexCrcRe.hasMatch(crcEntry.value)) return null;

    final bodyUpTo6304 = trimmed.substring(0, trimmed.length - 4);
    final expectedCrc = computeEmvQrCrc16(bodyUpTo6304);
    if (crcEntry.value.toUpperCase() != expectedCrc) return null;

    return EmvQrPayload._(trimmed, List.unmodifiable(entries));
  }

  /// Looks up the first entry value for [tag], or `null` if absent.
  String? tagValue(String tag) {
    for (final e in entries) {
      if (e.tag == tag) return e.value;
    }
    return null;
  }

  /// Point of Initiation Method (`11` = static, `12` = dynamic).
  String? get initiationMethod => tagValue('01');

  /// ISO 4217 numeric currency code (e.g. `608` for PHP).
  String? get numericCurrencyCode => tagValue('53');

  /// Best-effort ISO 4217 alpha currency code corresponding to Tag `53`.
  String? get alphaCurrencyCode => switch (numericCurrencyCode) {
        '608' => 'PHP',
        '840' => 'USD',
        '978' => 'EUR',
        '392' => 'JPY',
        '702' => 'SGD',
        '826' => 'GBP',
        '036' => 'AUD',
        '124' => 'CAD',
        '344' => 'HKD',
        _ => null,
      };

  /// ISO 3166-1 alpha-2 country code (e.g. `PH`).
  String? get countryCode => tagValue('58');

  /// Recipient / merchant name from Tag `59`, if present.
  String? get merchantName => tagValue('59');

  /// Pre-existing Transaction Amount from Tag `54`, if present.
  String? get existingAmount => tagValue('54');

  /// Whether this payload looks like a Philippine QR Ph / InstaPay code.
  bool get isQrPh {
    if (countryCode == 'PH' || numericCurrencyCode == '608') return true;
    final lower = raw.toLowerCase();
    return lower.contains('com.p2pqrpay') || lower.contains('ph.ppmi');
  }

  /// Returns whether this QR's currency matches [currencyCode] (or has no
  /// explicit Tag `53` currency restriction).
  bool supportsCurrency(String currencyCode) {
    final alpha = alphaCurrencyCode;
    if (alpha == null) return numericCurrencyCode == null;
    return alpha.toUpperCase() == currencyCode.toUpperCase();
  }

  /// Formats an integer minor-unit amount (e.g. `32000` with factor `100`) into
  /// an EMVCo Tag `54` amount string (e.g. `"320.00"`).
  static String formatEmvAmount(int amountMinor, {int minorUnitFactor = 100}) {
    if (amountMinor <= 0) {
      throw ArgumentError.value(
        amountMinor,
        'amountMinor',
        'EMVCo Tag 54 amount must be positive',
      );
    }
    if (minorUnitFactor <= 1) {
      return amountMinor.toString();
    }
    final decimals = minorUnitFactor.toString().length - 1;
    final whole = amountMinor ~/ minorUnitFactor;
    final frac = (amountMinor % minorUnitFactor).toString().padLeft(
          decimals,
          '0',
        );
    final formatted = '$whole.$frac';
    if (formatted.length > 13) {
      throw RangeError('Formatted EMVCo amount exceeds 13-character limit');
    }
    return formatted;
  }

  /// Produces a new valid EMVCo QR payload with Tag `54` set to [amountMinor]
  /// and Tag `63` (CRC-16/CCITT-FALSE) recalculated.
  ///
  /// When [dynamicInitiation] is `true` (default per EMVCo spec), Tag `01` is
  /// updated to `12` (dynamic). All institution/account templates (Tags `26`–
  /// `51`), merchant info, and additional data remain untouched.
  String withAmount(
    int amountMinor, {
    int minorUnitFactor = 100,
    bool dynamicInitiation = true,
  }) {
    final amountStr = formatEmvAmount(
      amountMinor,
      minorUnitFactor: minorUnitFactor,
    );
    final amountEntry = EmvTlvEntry('54', amountStr);

    final rebuilt = <EmvTlvEntry>[];
    var insertedAmount = false;
    var sawInitiation = false;

    for (final entry in entries) {
      if (entry.tag == '63') {
        // CRC will be appended freshly at the end.
        continue;
      }
      if (entry.tag == '01') {
        sawInitiation = true;
        rebuilt.add(
          EmvTlvEntry('01', dynamicInitiation ? '12' : entry.value),
        );
        continue;
      }
      if (entry.tag == '54') {
        if (!insertedAmount) {
          rebuilt.add(amountEntry);
          insertedAmount = true;
        }
        continue;
      }
      // Insert Tag 54 right before Tag 58 (Country) if not yet placed.
      if (!insertedAmount && (int.tryParse(entry.tag) ?? 99) > 54) {
        rebuilt.add(amountEntry);
        insertedAmount = true;
      }
      rebuilt.add(entry);
      // Preferred canonical placement: right after Tag 53 (Currency).
      if (!insertedAmount && entry.tag == '53') {
        rebuilt.add(amountEntry);
        insertedAmount = true;
      }
    }

    if (!sawInitiation && dynamicInitiation && rebuilt.isNotEmpty) {
      // Insert Tag 01 right after Tag 00.
      rebuilt.insert(1, const EmvTlvEntry('01', '12'));
    }
    if (!insertedAmount) {
      rebuilt.add(amountEntry);
    }

    final buffer = StringBuffer();
    for (final entry in rebuilt) {
      buffer.write(entry.encode());
    }
    buffer.write('6304');
    final prefix = buffer.toString();
    final crc = computeEmvQrCrc16(prefix);
    return '$prefix$crc';
  }
}
