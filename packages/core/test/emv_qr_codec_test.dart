// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:butterfly_core/core.dart';
import 'package:test/test.dart';

String _buildSampleStaticQrPh({String? existingAmount}) {
  final merchantTemplate = [
    const EmvTlvEntry('00', 'com.p2pqrpay').encode(),
    const EmvTlvEntry('01', 'PAPHPHM1XXX').encode(),
    const EmvTlvEntry('02', '+639178881234').encode(),
  ].join();

  final parts = <EmvTlvEntry>[
    const EmvTlvEntry('00', '01'),
    const EmvTlvEntry('01', '11'),
    EmvTlvEntry('27', merchantTemplate),
    const EmvTlvEntry('52', '6016'),
    const EmvTlvEntry('53', '608'),
    if (existingAmount != null) EmvTlvEntry('54', existingAmount),
    const EmvTlvEntry('58', 'PH'),
    const EmvTlvEntry('59', 'JUAN DELA CRUZ'),
    const EmvTlvEntry('60', 'MANILA'),
  ];

  final body = '${parts.map((e) => e.encode()).join()}6304';
  return '$body${computeEmvQrCrc16(body)}';
}

void main() {
  group('EmvQrPayload & CRC-16/CCITT-FALSE', () {
    test('computeEmvQrCrc16 matches standard CCITT-FALSE check value', () {
      expect(computeEmvQrCrc16('123456789'), '29B1');
    });

    test('parses valid static QR Ph payload and rejects invalid CRC/text', () {
      final raw = _buildSampleStaticQrPh();
      final parsed = EmvQrPayload.tryParse(raw);

      expect(parsed, isNotNull);
      expect(parsed!.initiationMethod, '11');
      expect(parsed.numericCurrencyCode, '608');
      expect(parsed.alphaCurrencyCode, 'PHP');
      expect(parsed.countryCode, 'PH');
      expect(parsed.merchantName, 'JUAN DELA CRUZ');
      expect(parsed.isQrPh, isTrue);
      expect(parsed.supportsCurrency('PHP'), isTrue);
      expect(parsed.supportsCurrency('USD'), isFalse);

      // Tamper last hex char -> must reject
      final badCrc = '${raw.substring(0, raw.length - 1)}${raw.endsWith('0') ? '1' : '0'}';
      expect(EmvQrPayload.tryParse(badCrc), isNull);
      expect(EmvQrPayload.tryParse('https://example.com'), isNull);
      expect(EmvQrPayload.tryParse(''), isNull);
    });

    test('injects Tag 54 amount, flips Tag 01 to 12, preserves account tag, and updates CRC', () {
      final staticRaw = _buildSampleStaticQrPh();
      final staticQr = EmvQrPayload.tryParse(staticRaw)!;

      final dynamicRaw = staticQr.withAmount(124550, minorUnitFactor: 100);
      final dynamicQr = EmvQrPayload.tryParse(dynamicRaw);

      expect(dynamicQr, isNotNull);
      expect(dynamicQr!.initiationMethod, '12');
      expect(dynamicQr.existingAmount, '1245.50');
      expect(dynamicQr.tagValue('27'), staticQr.tagValue('27'));
      expect(dynamicQr.merchantName, 'JUAN DELA CRUZ');
      expect(dynamicRaw.contains('530360854071245.505802PH'), isTrue);
    });

    test('replaces existing Tag 54 without creating duplicate amount tags', () {
      final withExisting = _buildSampleStaticQrPh(existingAmount: '100.00');
      final parsed = EmvQrPayload.tryParse(withExisting)!;
      expect(parsed.existingAmount, '100.00');

      final updatedRaw = parsed.withAmount(32000, minorUnitFactor: 100);
      final updated = EmvQrPayload.tryParse(updatedRaw)!;
      expect(updated.existingAmount, '320.00');
      expect(updated.entries.where((e) => e.tag == '54').length, 1);
    });

    test('computes UTF-8 CRC-16 and parses official EMVCo Annex B.7 CJK payload', () {
      const annexBPrefix =
          '00020101021229300012D156000000000510A93FO3230Q'
          '31280012D15600000001030812345678520441115802CN'
          '5914BEST TRANSPORT6007BEIJING'
          '64200002ZH0104最佳运输0202北京'
          '540523.725303156550201'
          '6233030412340603***0708A60086670902ME'
          '91320016A0112233449988770708123456786304';
      expect(computeEmvQrCrc16(annexBPrefix), 'A13A');

      final parsed = EmvQrPayload.tryParse('${annexBPrefix}A13A');
      expect(parsed, isNotNull);
      expect(parsed!.merchantName, 'BEST TRANSPORT');
      expect(parsed.tagValue('64'), '0002ZH0104最佳运输0202北京');
      expect(parsed.existingAmount, '23.72');

      final updatedRaw = parsed.withAmount(5000, minorUnitFactor: 100);
      final updated = EmvQrPayload.tryParse(updatedRaw);
      expect(updated, isNotNull);
      expect(updated!.existingAmount, '50.00');
      expect(updated.tagValue('64'), '0002ZH0104最佳运输0202北京');
    });

    test('handles accented merchant names like Peña in both rune and byte TLV modes', () {
      // 1. Spec-compliant character-length TLV (`5904Peña` -> 4 runes, 5 UTF-8 bytes)
      final merchantTemplate = [
        const EmvTlvEntry('00', 'com.p2pqrpay').encode(),
        const EmvTlvEntry('01', 'PAPHPHM1XXX').encode(),
      ].join();
      final runeBody = '${[
        const EmvTlvEntry('00', '01'),
        const EmvTlvEntry('01', '11'),
        EmvTlvEntry('27', merchantTemplate),
        const EmvTlvEntry('52', '6016'),
        const EmvTlvEntry('53', '608'),
        const EmvTlvEntry('58', 'PH'),
        const EmvTlvEntry('59', 'Peña'),
        const EmvTlvEntry('60', 'MANILA'),
      ].map((e) => e.encode()).join()}6304';
      expect(runeBody.contains('5904Peña'), isTrue);

      final runeQr = '$runeBody${computeEmvQrCrc16(runeBody)}';
      final parsedRune = EmvQrPayload.tryParse(runeQr);
      expect(parsedRune, isNotNull);
      expect(parsedRune!.merchantName, 'Peña');

      final dynamicRune = parsedRune.withAmount(15000, minorUnitFactor: 100);
      final parsedDynamicRune = EmvQrPayload.tryParse(dynamicRune);
      expect(parsedDynamicRune, isNotNull);
      expect(parsedDynamicRune!.merchantName, 'Peña');
      expect(parsedDynamicRune.existingAmount, '150.00');

      // 2. Non-compliant issuer using UTF-8 byte-length TLV (`5905Peña`)
      final byteBody = runeBody.replaceFirst('5904Peña', '5905Peña');
      final byteQr = '$byteBody${computeEmvQrCrc16(byteBody)}';
      final parsedByte = EmvQrPayload.tryParse(byteQr);
      expect(parsedByte, isNotNull);
      expect(parsedByte!.merchantName, 'Peña');

      final dynamicByte = parsedByte.withAmount(25000, minorUnitFactor: 100);
      expect(dynamicByte.contains('5905Peña'), isTrue);
      final parsedDynamicByte = EmvQrPayload.tryParse(dynamicByte);
      expect(parsedDynamicByte, isNotNull);
      expect(parsedDynamicByte!.merchantName, 'Peña');
      expect(parsedDynamicByte.existingAmount, '250.00');
    });
  });
}
