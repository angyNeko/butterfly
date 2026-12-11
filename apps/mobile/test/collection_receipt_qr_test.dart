// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:typed_data';

import 'package:butterfly_core/core.dart';
import 'package:butterfly_mobile/db/app_db.dart';
import 'package:butterfly_mobile/repos/entity_repos.dart';
import 'package:butterfly_mobile/sync/drift_sync_serializer.dart';
import 'package:butterfly_theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Valid 1x1 transparent PNG encoded as base64 for deterministic QR tests.
const String _kTinyPngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+a8b8AAAAASUVORK5CYII=';

void main() {
  group('Wallet QR & Person Default Collection Wallet', () {
    late AppDatabase db;
    late DriftAccountRepository accountRepo;
    late DriftPersonRepository personRepo;

    setUp(() async {
      db = AppDatabase.inMemory();
      accountRepo = DriftAccountRepository(db);
      personRepo = DriftPersonRepository(db);
      // Trigger database creation & initial masterdata seeding.
      await accountRepo.watchAll().first;
    });

    tearDown(() async {
      await db.close();
    });

    test('persists wallet QR fields and person default wallet in Drift v8',
        () async {
      final accounts = await accountRepo.watchAll().first;
      final wallet = accounts.firstWhere(
        (a) => !a.isSystem && a.nature == AccountNature.asset,
      );

      const emvBody =
          '00020101021127310012com.p2pqrpay0111PAPHPHM1XXX5204601653036085802PH5904TEST6006MANILA6304';
      final sampleEmv = '$emvBody${computeEmvQrCrc16(emvBody)}';

      final updatedWallet = wallet.copyWith(
        qrImageBase64: _kTinyPngBase64,
        qrPayload: sampleEmv,
        qrAccountName: 'Juan Dela Cruz',
        qrAccountNumber: '0917 123 4567',
      );
      await accountRepo.upsert(updatedWallet);

      final reloadedWallet = await accountRepo.getByUuid(wallet.uuid);
      expect(reloadedWallet, isNotNull);
      expect(reloadedWallet!.hasQrImage, isTrue);
      expect(reloadedWallet.hasEmvQrPayload, isTrue);
      expect(reloadedWallet.qrImageBase64, _kTinyPngBase64);
      expect(reloadedWallet.qrPayload, sampleEmv);
      expect(reloadedWallet.qrAccountName, 'Juan Dela Cruz');
      expect(reloadedWallet.qrAccountNumber, '0917 123 4567');

      final friend = Person(
        uuid: newUuidV7(),
        name: 'Betty',
        avatarColor: '#EC4899',
        defaultCollectionAccountUuid: wallet.uuid,
      );
      await personRepo.upsert(friend);

      final reloadedFriend = await personRepo.getByUuid(friend.uuid);
      expect(reloadedFriend, isNotNull);
      expect(reloadedFriend!.defaultCollectionAccountUuid, wallet.uuid);
    });

    test('syncs wallet QR and default collection wallet through DriftSyncSerializer',
        () async {
      final accounts = await accountRepo.watchAll().first;
      final wallet = accounts.firstWhere(
        (a) => !a.isSystem && a.nature == AccountNature.asset,
      );
      await accountRepo.upsert(
        wallet.copyWith(
          qrImageBase64: _kTinyPngBase64,
          qrAccountName: 'Red Cracker',
          qrAccountNumber: '0918 555 0000',
        ),
      );
      final friendUuid = newUuidV7();
      await personRepo.upsert(
        Person(
          uuid: friendUuid,
          name: 'Alex',
          defaultCollectionAccountUuid: wallet.uuid,
        ),
      );

      final serializer = DriftSyncSerializer(db);
      final dirtyRows = await serializer.collectDirtyRows(sinceUpdatedAtMs: 0);

      final syncedWallet = dirtyRows.firstWhere(
        (r) => r.table == 'accounts' && r.uuid == wallet.uuid,
      );
      expect(syncedWallet.data['qr_image_base64'], _kTinyPngBase64);
      expect(syncedWallet.data['qr_account_name'], 'Red Cracker');
      expect(syncedWallet.data['qr_account_number'], '0918 555 0000');

      final syncedPerson = dirtyRows.firstWhere(
        (r) => r.table == 'people' && r.uuid == friendUuid,
      );
      expect(
        syncedPerson.data['default_collection_account_uuid'],
        wallet.uuid,
      );

      // Apply into a fresh database to confirm clean round-trip.
      final targetDb = AppDatabase.inMemory();
      addTearDown(targetDb.close);
      await DriftAccountRepository(targetDb).watchAll().first;
      final targetSerializer = DriftSyncSerializer(targetDb);
      await targetSerializer.applyRemoteDelta(
        remoteRows: dirtyRows,
        pushedRows: const [],
        serverSeq: 1,
      );

      final targetWallet =
          await DriftAccountRepository(targetDb).getByUuid(wallet.uuid);
      final targetPerson =
          await DriftPersonRepository(targetDb).getByUuid(friendUuid);
      expect(targetWallet?.qrImageBase64, _kTinyPngBase64);
      expect(targetWallet?.qrAccountName, 'Red Cracker');
      expect(targetPerson?.defaultCollectionAccountUuid, wallet.uuid);
    });

    test('resolveInitialCollectionWallet prefers person default, then QR wallet',
        () {
      const cash = LedgerAccount(
        uuid: 'w-cash',
        accountGroupUuid: 'g-1',
        currencyCode: 'PHP',
        name: 'Cash',
        nature: AccountNature.asset,
      );
      const maya = LedgerAccount(
        uuid: 'w-maya',
        accountGroupUuid: 'g-1',
        currencyCode: 'PHP',
        name: 'Maya',
        nature: AccountNature.asset,
        qrImageBase64: _kTinyPngBase64,
      );
      const gcash = LedgerAccount(
        uuid: 'w-gcash',
        accountGroupUuid: 'g-1',
        currencyCode: 'PHP',
        name: 'GCash',
        nature: AccountNature.asset,
        qrImageBase64: _kTinyPngBase64,
      );
      final wallets = [cash, maya, gcash];

      // 1. Respects explicit person default
      const personWithDefault = Person(
        uuid: 'p-1',
        name: 'Betty',
        defaultCollectionAccountUuid: 'w-gcash',
      );
      expect(
        resolveInitialCollectionWallet(personWithDefault, wallets)?.uuid,
        'w-gcash',
      );

      // 2. Falls back to first wallet with QR if person has no default
      const personNoDefault = Person(uuid: 'p-2', name: 'Sam');
      expect(
        resolveInitialCollectionWallet(personNoDefault, wallets)?.uuid,
        'w-maya',
      );

      // 3. Falls back to first wallet if none have QR
      expect(
        resolveInitialCollectionWallet(personNoDefault, [cash])?.uuid,
        'w-cash',
      );
    });

    testWidgets('CollectionReceiptCard renders breakdown, QR, and details',
        (tester) async {
      const php = CurrencySpec(code: 'PHP', symbol: '₱', minorUnitFactor: 100);
      const wallet = LedgerAccount(
        uuid: 'w-maya',
        accountGroupUuid: 'g-1',
        currencyCode: 'PHP',
        name: 'Maya Wallet',
        nature: AccountNature.asset,
        colorHex: '#00B14F',
        qrImageBase64: _kTinyPngBase64,
        qrAccountName: 'Juan Dela Cruz',
        qrAccountNumber: '0917 123 4567',
      );

      // Sanity-check PNG base64 decodes cleanly.
      expect(base64Decode(_kTinyPngBase64), isNotEmpty);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: CollectionReceiptCard(
                personName: 'Betty',
                lines: [
                  CollectionReceiptLine(
                    title: 'Samgyupsal Dinner',
                    date: '2026-12-10',
                    signedAmountMinor: 55000,
                  ),
                  CollectionReceiptLine(
                    title: 'Coffee',
                    subtitle: 'Offset (I owe)',
                    date: '2026-12-11',
                    signedAmountMinor: -10000,
                  ),
                ],
                totalDueMinor: 45000,
                currencySpec: php,
                dateLabel: 'Dec 11, 2026',
                receivingWallet: wallet,
                receivingProviderName: 'Maya',
                customNote: 'Pa-Maya na lang, thanks!',
              ),
            ),
          ),
        ),
      );

      expect(find.text('COLLECTION RECEIPT'), findsOneWidget);
      expect(find.text('For Betty'), findsOneWidget);
      expect(find.text('₱450.00'), findsNWidgets(2));
      expect(find.text('Samgyupsal Dinner'), findsOneWidget);
      expect(find.text('Coffee'), findsOneWidget);
      expect(find.text('Send to Maya Wallet'), findsOneWidget);
      expect(find.text('Juan Dela Cruz'), findsOneWidget);
      expect(find.text('0917 123 4567'), findsOneWidget);
      expect(find.text('Pa-Maya na lang, thanks!'), findsOneWidget);
      expect(find.byType(Image), findsOneWidget);

      // Verify QR MemoryImage is cached stably across rebuilds (prevents
      // ImageCache misses / 0x0 collapse during RepaintBoundary PNG capture).
      final firstImg = decodedQrMemoryImage(_kTinyPngBase64);
      final secondImg = decodedQrMemoryImage(_kTinyPngBase64);
      expect(firstImg, isNotNull);
      expect(identical(firstImg, secondImg), isTrue);

      final imageSize = tester.getSize(find.byType(Image));
      expect(imageSize.width, greaterThanOrEqualTo(180));
      expect(imageSize.height, greaterThanOrEqualTo(180));
    });

    test('detectQrBoundsFromRgba localizes QR inside tall portrait e-wallet card',
        () {
      // Simulate a tall 240x440 e-wallet export (blue top/bottom banners, white
      // card, and a 25x25 blue QR code placed at x=45..195, y=130..280).
      const w = 240;
      const h = 440;
      final rgba = Uint8List(w * h * 4);

      void setPx(int x, int y, int r, int g, int b) {
        if (x < 0 || x >= w || y < 0 || y >= h) return;
        final o = (y * w + x) * 4;
        rgba[o] = r;
        rgba[o + 1] = g;
        rgba[o + 2] = b;
        rgba[o + 3] = 255;
      }

      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          if (y < 70 || y > 350) {
            setPx(x, y, 0, 125, 254); // Banner
          } else {
            setPx(x, y, 255, 255, 255); // White card
          }
        }
      }

      const qrLeft = 45;
      const qrTop = 130;
      const modules = 25;
      const scale = 6; // 150x150 QR square

      bool isFinder(int r, int c, int top, int left) {
        final dr = r - top;
        final dc = c - left;
        if (dr < 0 || dr >= 7 || dc < 0 || dc >= 7) return false;
        if (dr == 0 || dr == 6 || dc == 0 || dc == 6) return true;
        return dr >= 2 && dr <= 4 && dc >= 2 && dc <= 4;
      }

      for (var mr = 0; mr < modules; mr++) {
        for (var mc = 0; mc < modules; mc++) {
          final dark = isFinder(mr, mc, 0, 0) ||
              isFinder(mr, mc, 0, modules - 7) ||
              isFinder(mr, mc, modules - 7, 0);
          if (!dark) continue;
          for (var dy = 0; dy < scale; dy++) {
            for (var dx = 0; dx < scale; dx++) {
              setPx(qrLeft + mc * scale + dx, qrTop + mr * scale + dy, 0, 125, 254);
            }
          }
        }
      }

      final detected = detectQrBoundsFromRgba(rgba, w, h);
      expect(detected, isNotNull);
      // Crop rect should tightly frame the QR (around x=27..213, y=112..298)
      // and exclude the top/bottom blue banners.
      expect(detected!.cropRect.top, greaterThan(80));
      expect(detected.cropRect.bottom, lessThan(340));
      expect(
        (detected.cropRect.center.dx - (qrLeft + modules * scale / 2)).abs(),
        lessThan(6.0),
      );
      expect(
        (detected.cropRect.center.dy - (qrTop + modules * scale / 2)).abs(),
        lessThan(6.0),
      );
      expect(
        (detected.cropRect.width - detected.cropRect.height).abs(),
        lessThan(1.0),
      );
    });

    test('viewerMatrixForCropRect and cropRectFromViewerMatrix round-trip cleanly',
        () {
      // Zoomed-out case (scale < 1.0, e.g. high-res GCash 1220x2259 export)
      const largeQrRect = Rect.fromLTRB(317.2, 658.1, 902.8, 1243.7);
      final largeMat = viewerMatrixForCropRect(largeQrRect, 276.0);
      final recoveredLarge = cropRectFromViewerMatrix(largeMat, 276.0);
      expect((recoveredLarge.left - largeQrRect.left).abs(), lessThan(0.01));
      expect((recoveredLarge.top - largeQrRect.top).abs(), lessThan(0.01));
      expect((recoveredLarge.right - largeQrRect.right).abs(), lessThan(0.01));
      expect((recoveredLarge.bottom - largeQrRect.bottom).abs(), lessThan(0.01));

      // Zoomed-in case (scale > 1.0, e.g. small 160x160 image)
      const smallQrRect = Rect.fromLTRB(20.0, 30.0, 140.0, 150.0);
      final smallMat = viewerMatrixForCropRect(smallQrRect, 276.0);
      final recoveredSmall = cropRectFromViewerMatrix(smallMat, 276.0);
      expect((recoveredSmall.left - smallQrRect.left).abs(), lessThan(0.01));
      expect((recoveredSmall.top - smallQrRect.top).abs(), lessThan(0.01));
      expect((recoveredSmall.right - smallQrRect.right).abs(), lessThan(0.01));
      expect((recoveredSmall.bottom - smallQrRect.bottom).abs(), lessThan(0.01));
    });

    testWidgets('CollectionReceiptCard renders EmvQrVectorView for dynamic amount QR',
        (tester) async {
      const php = CurrencySpec(code: 'PHP', symbol: '₱', minorUnitFactor: 100);
      const emvBody =
          '00020101021127310012com.p2pqrpay0111PAPHPHM1XXX5204601653036085802PH5904TEST6006MANILA6304';
      final staticQr = EmvQrPayload.tryParse(
        '$emvBody${computeEmvQrCrc16(emvBody)}',
      )!;
      final dynamicPayload = staticQr.withAmount(45000, minorUnitFactor: 100);

      const wallet = LedgerAccount(
        uuid: 'w-maya',
        accountGroupUuid: 'g-1',
        currencyCode: 'PHP',
        name: 'Maya Wallet',
        nature: AccountNature.asset,
        colorHex: '#00B14F',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: CollectionReceiptCard(
                personName: 'Betty',
                lines: const [
                  CollectionReceiptLine(
                    title: 'Dinner',
                    date: '2026-12-11',
                    signedAmountMinor: 45000,
                  ),
                ],
                totalDueMinor: 45000,
                currencySpec: php,
                dateLabel: 'Dec 11, 2026',
                receivingWallet: wallet,
                dynamicQrPayload: dynamicPayload,
                amountPrefilledInQr: true,
              ),
            ),
          ),
        ),
      );

      expect(find.byType(EmvQrVectorView), findsOneWidget);
      expect(find.text('Amount pre-filled (₱450.00)'), findsOneWidget);
    });
  });
}
