// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:butterfly_core/core.dart';
import 'package:butterfly_mobile/db/app_db.dart';
import 'package:butterfly_mobile/native/ota/ota_update_bridge_impl.dart';
import 'package:butterfly_mobile/native/saf_backup_service.dart';
import 'package:butterfly_mobile/repos/entity_repos.dart';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  group('MobileOtaUpdateService', () {
    late HttpServer server;
    late String baseUrl;
    var apiStatusCode = HttpStatus.ok;
    var webRedirectStatus = HttpStatus.movedTemporarily;
    var apkDownloadStatus = HttpStatus.ok;

    setUp(() async {
      apiStatusCode = HttpStatus.ok;
      webRedirectStatus = HttpStatus.movedTemporarily;
      apkDownloadStatus = HttpStatus.ok;
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      baseUrl = 'http://127.0.0.1:${server.port}';
      server.listen((req) async {
        final path = req.uri.path;
        if (path == '/api/latest') {
          req.response.statusCode = apiStatusCode;
          if (apiStatusCode == HttpStatus.ok) {
            req.response.write(
              jsonEncode({
                'tag_name': 'v1.0.1',
                'body': 'API release notes',
                'assets': [
                  {
                    'name': 'red-cracker-v1.0.1-standard-release.apk',
                    'browser_download_url':
                        '$baseUrl/angyNeko/butterfly/releases/download/v1.0.1/red-cracker-v1.0.1-standard-release.apk',
                    'size': 25000000,
                  },
                  {
                    'name': 'red-cracker-v1.0.1-auto-release.apk',
                    'browser_download_url':
                        '$baseUrl/angyNeko/butterfly/releases/download/v1.0.1/red-cracker-v1.0.1-auto-release.apk',
                    'size': 26000000,
                  },
                ],
              }),
            );
          } else {
            req.response.write('{"message":"API rate limit exceeded"}');
          }
          await req.response.close();
          return;
        }

        if (path == '/angyNeko/butterfly/releases/latest') {
          req.response.statusCode = webRedirectStatus;
          if (webRedirectStatus == HttpStatus.movedTemporarily) {
            req.response.headers.set(
              HttpHeaders.locationHeader,
              '$baseUrl/angyNeko/butterfly/releases/tag/v1.0.1',
            );
          }
          await req.response.close();
          return;
        }

        if (path == '/angyNeko/butterfly/releases/expanded_assets/v1.0.1') {
          req.response.statusCode = HttpStatus.ok;
          req.response.write('''
<ul>
  <li><a href="/angyNeko/butterfly/releases/download/v1.0.1/red-cracker-v1.0.1-standard-release.apk">standard</a></li>
  <li><a href="/angyNeko/butterfly/releases/download/v1.0.1/red-cracker-v1.0.1-auto-release.apk">auto</a></li>
</ul>
''');
          await req.response.close();
          return;
        }

        if (path == '/angyNeko/butterfly/raw/v1.0.1/docs/releases/v1.0.1.md') {
          req.response.statusCode = HttpStatus.ok;
          req.response.write('Fallback release notes from docs');
          await req.response.close();
          return;
        }

        if (path.endsWith('/SHA256SUMS.txt')) {
          final hash = sha256.convert(utf8.encode('FAKE_APK_PAYLOAD_BYTES')).toString();
          req.response.statusCode = HttpStatus.ok;
          req.response.write(
            '$hash  red-cracker-v1.0.1-auto-release.apk\n'
            '$hash  red-cracker-v1.0.1-standard-release.apk\n'
            '$hash  red-cracker-v1.0.2-auto-release.apk\n',
          );
          await req.response.close();
          return;
        }

        if (path.endsWith('.apk')) {
          req.response.statusCode = apkDownloadStatus;
          if (apkDownloadStatus == HttpStatus.ok) {
            req.response.add(utf8.encode('FAKE_APK_PAYLOAD_BYTES'));
          }
          await req.response.close();
          return;
        }

        req.response.statusCode = HttpStatus.notFound;
        await req.response.close();
      });
    });

    tearDown(() async {
      await server.close(force: true);
    });

    test('uses GitHub API when available and picks matching flavor APK',
        () async {
      final service = MobileOtaUpdateService(
        preferAutoFlavor: true,
        apiLatestUrl: '$baseUrl/api/latest',
        webBaseUrl: baseUrl,
        currentVersionOverride: '1.0.0',
      );
      final summary = await service.checkForUpdate();
      expect(summary.updateAvailable, isTrue);
      expect(summary.latestVersion, '1.0.1');
      expect(summary.apkName, 'red-cracker-v1.0.1-auto-release.apk');
      expect(summary.releaseNotes, 'API release notes');
      expect(summary.apkSizeBytes, 26000000);
    });

    test(
        'falls back to github.com redirect + expanded_assets on HTTP 403 rate limit',
        () async {
      apiStatusCode = HttpStatus.forbidden;

      final autoService = MobileOtaUpdateService(
        preferAutoFlavor: true,
        apiLatestUrl: '$baseUrl/api/latest',
        webBaseUrl: baseUrl,
        currentVersionOverride: '1.0.0',
      );
      final summary = await autoService.checkForUpdate();
      expect(summary.updateAvailable, isTrue);
      expect(summary.latestVersion, '1.0.1');
      expect(summary.apkName, 'red-cracker-v1.0.1-auto-release.apk');
      expect(
        summary.downloadUrl,
        '$baseUrl/angyNeko/butterfly/releases/download/v1.0.1/red-cracker-v1.0.1-auto-release.apk',
      );
      expect(summary.releaseNotes, 'Fallback release notes from docs');

      final standardService = MobileOtaUpdateService(
        preferAutoFlavor: false,
        apiLatestUrl: '$baseUrl/api/latest',
        webBaseUrl: baseUrl,
        currentVersionOverride: '1.0.0',
      );
      final standardSummary = await standardService.checkForUpdate();
      expect(standardSummary.updateAvailable, isTrue);
      expect(
        standardSummary.apkName,
        'red-cracker-v1.0.1-standard-release.apk',
      );
    });

    test(
        'throws instead of claiming up-to-date when both API and web fallback fail',
        () async {
      apiStatusCode = HttpStatus.forbidden;
      webRedirectStatus = HttpStatus.serviceUnavailable;

      final service = MobileOtaUpdateService(
        preferAutoFlavor: true,
        apiLatestUrl: '$baseUrl/api/latest',
        webBaseUrl: baseUrl,
        currentVersionOverride: '1.0.0',
      );
      await expectLater(
        service.checkForUpdate(),
        throwsA(isA<HttpException>()),
      );
    });

    test(
        'auto-backs up before install, skips duplicate writes on retry, overwrites in-place on data change, and restores cleanly',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final prefsRepo = SharedPrefsAppPreferencesRepository(prefs);
      final db = AppDatabase.inMemory();
      final backupDir =
          await Directory.systemTemp.createTemp('butterfly_auto_backup_test_');
      final tempDir =
          await Directory.systemTemp.createTemp('butterfly_ota_tmp_test_');

      try {
        // Seed a wallet and a local-only staged event.
        final accountGroups =
            await DriftAccountGroupRepository(db).watchAll().first;
        final groupUuid = accountGroups.first.uuid;
        final accountRepo = DriftAccountRepository(db);
        await accountRepo.upsert(
          LedgerAccount(
            uuid: 'acct-ota-wallet-1',
            accountGroupUuid: groupUuid,
            name: 'OTA Test Wallet',
            nature: AccountNature.asset,
            currencyCode: 'PHP',
            sync: const SyncMeta(updatedAt: 1700000001000),
          ),
        );
        await DriftStagedEventRepository(db).insertIfNew(
          const StagedEvent(
            uuid: 'staged-ota-local',
            receivedAt: 1700000001000,
            androidPackage: 'com.paymaya',
            rawTitle: 'Maya',
            rawBody: 'Paid PHP 50',
            parsedAmountMinor: 5000,
            parsedCurrency: 'PHP',
            dedupeHash: 'ota-local-hash',
          ),
        );

        final backupService = SafBackupService(
          db: db,
          preferencesRepo: prefsRepo,
          prefs: prefs,
          isDebugBuild: false,
          autoBackupDirectoryOverride: backupDir,
        );

        final installedPaths = <String>[];
        var backupExistedBeforeInstall = false;
        final otaService = MobileOtaUpdateService(
          preferAutoFlavor: true,
          backupBridge: backupService,
          apiLatestUrl: '$baseUrl/api/latest',
          webBaseUrl: baseUrl,
          currentVersionOverride: '1.0.0',
          isAndroidOverride: true,
          canInstallPackagesOverride: () async => true,
          tempDirOverride: () async => tempDir,
          installApkOverride: (apkPath) async {
            final files = backupDir
                .listSync()
                .whereType<File>()
                .where((f) => f.path.endsWith('.sqlite'))
                .toList();
            backupExistedBeforeInstall = files.length == 1;
            installedPaths.add(apkPath);
            return true;
          },
        );

        final summary = await otaService.checkForUpdate();
        final statuses1 = <String>[];
        final started1 = await otaService.downloadAndInstall(
          summary,
          onStatus: statuses1.add,
        );
        expect(started1, isTrue);
        expect(backupExistedBeforeInstall, isTrue);
        expect(installedPaths, hasLength(1));
        expect(
          statuses1.any((s) => s.contains('Auto-backup saved')),
          isTrue,
        );

        // Exactly one canonical backup file should exist.
        List<File> listBackups() => backupDir
            .listSync()
            .whereType<File>()
            .where((f) => f.path.endsWith('.sqlite'))
            .toList();

        expect(listBackups(), hasLength(1));
        expect(
          p.basename(listBackups().single.path),
          'butterfly_auto_backup.sqlite',
        );
        final firstModified = listBackups().single.lastModifiedSync();

        // Retry the same OTA update with unchanged DB -> must NOT duplicate
        // or rewrite the existing backup file.
        final statuses2 = <String>[];
        final started2 = await otaService.downloadAndInstall(
          summary,
          onStatus: statuses2.add,
        );
        expect(started2, isTrue);
        expect(
          statuses2.any((s) => s.contains('already up to date')),
          isTrue,
        );
        expect(listBackups(), hasLength(1));
        expect(listBackups().single.lastModifiedSync(), firstModified);

        // Concurrent calls to createPreUpdateAutoBackup must also keep 1 file.
        final concurrent = await Future.wait([
          backupService.createPreUpdateAutoBackup(
            currentVersion: '1.0.0',
            targetVersion: '1.0.1',
          ),
          backupService.createPreUpdateAutoBackup(
            currentVersion: '1.0.0',
            targetVersion: '1.0.1',
          ),
        ]);
        expect(concurrent[0]?.skippedAsUnchanged, isTrue);
        expect(concurrent[1]?.skippedAsUnchanged, isTrue);
        expect(listBackups(), hasLength(1));

        // Mutate ledger data (new wallet), then run another OTA update ->
        // overwrites the SAME single file in place (still 1 file, zero duplicates).
        await accountRepo.upsert(
          LedgerAccount(
            uuid: 'acct-ota-wallet-2',
            accountGroupUuid: groupUuid,
            name: 'Updated Wallet After v1.0.1',
            nature: AccountNature.asset,
            currencyCode: 'PHP',
            sync: const SyncMeta(updatedAt: 1700000002000),
          ),
        );
        final statuses3 = <String>[];
        final started3 = await otaService.downloadAndInstall(
          OtaCheckSummary(
            currentVersion: '1.0.1',
            latestVersion: '1.0.2',
            downloadUrl:
                '$baseUrl/angyNeko/butterfly/releases/download/v1.0.2/red-cracker-v1.0.2-auto-release.apk',
            apkName: 'red-cracker-v1.0.2-auto-release.apk',
            updateAvailable: true,
          ),
          onStatus: statuses3.add,
        );
        expect(started3, isTrue);
        expect(
          statuses3.any((s) => s.contains('Auto-backup saved')),
          isTrue,
        );
        expect(listBackups(), hasLength(1));

        // Older cached APK should also have been cleaned up (only v1.0.2 APK).
        final cachedApks = Directory(p.join(tempDir.path, 'updates'))
            .listSync()
            .whereType<File>()
            .where((f) => f.path.endsWith('.apk'))
            .toList();
        expect(cachedApks, hasLength(1));
        expect(
          p.basename(cachedApks.single.path),
          'red-cracker-v1.0.2-auto-release.apk',
        );

        // Restore the auto-backup into a brand-new database and confirm latest
        // wallet is present while local-only staged_events were stripped.
        final restoredDb = AppDatabase.inMemory();
        try {
          final restoreService = SafBackupService(
            db: restoredDb,
            preferencesRepo: prefsRepo,
            prefs: prefs,
            isDebugBuild: false,
            autoBackupDirectoryOverride: backupDir,
          );
          final info = await restoreService.getLatestAutoBackupInfo();
          expect(info, isNotNull);
          expect(info!.fromVersion, '1.0.1');
          expect(info.targetVersion, '1.0.2');

          final ok = await restoreService.restoreLatestAutoBackup();
          expect(ok, isTrue);

          final accounts =
              await DriftAccountRepository(restoredDb).watchAll().first;
          expect(
            accounts.map((a) => a.name),
            containsAll(['OTA Test Wallet', 'Updated Wallet After v1.0.1']),
          );
          final staged =
              await DriftStagedEventRepository(restoredDb).watchAll().first;
          expect(staged, isEmpty);
        } finally {
          await restoredDb.close();
        }

        // If user manually deletes the backup file, next update recreates it.
        await listBackups().single.delete();
        expect(await backupService.getLatestAutoBackupInfo(), isNull);
        final recreated = await backupService.createPreUpdateAutoBackup(
          currentVersion: '1.0.1',
          targetVersion: '1.0.2',
        );
        expect(recreated, isNotNull);
        expect(recreated!.skippedAsUnchanged, isFalse);
        expect(listBackups(), hasLength(1));
      } finally {
        await db.close();
        await backupDir.delete(recursive: true);
        await tempDir.delete(recursive: true);
      }
    });

    test('does not create auto-backup or invoke installer when APK download fails',
        () async {
      apkDownloadStatus = HttpStatus.internalServerError;
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final prefsRepo = SharedPrefsAppPreferencesRepository(prefs);
      final db = AppDatabase.inMemory();
      final backupDir =
          await Directory.systemTemp.createTemp('butterfly_auto_backup_fail_');
      final tempDir =
          await Directory.systemTemp.createTemp('butterfly_ota_tmp_fail_');

      try {
        final backupService = SafBackupService(
          db: db,
          preferencesRepo: prefsRepo,
          prefs: prefs,
          isDebugBuild: false,
          autoBackupDirectoryOverride: backupDir,
        );
        var installerCalled = false;
        final otaService = MobileOtaUpdateService(
          preferAutoFlavor: true,
          backupBridge: backupService,
          apiLatestUrl: '$baseUrl/api/latest',
          webBaseUrl: baseUrl,
          currentVersionOverride: '1.0.0',
          isAndroidOverride: true,
          canInstallPackagesOverride: () async => true,
          tempDirOverride: () async => tempDir,
          installApkOverride: (_) async {
            installerCalled = true;
            return true;
          },
        );

        final summary = await otaService.checkForUpdate();
        final started = await otaService.downloadAndInstall(summary);
        expect(started, isFalse);
        expect(installerCalled, isFalse);
        expect(await backupService.getLatestAutoBackupInfo(), isNull);
      } finally {
        await db.close();
        await backupDir.delete(recursive: true);
        await tempDir.delete(recursive: true);
      }
    });

    test('rejects untrusted download URLs and SHA-256 checksum mismatches',
        () async {
      final tempDir =
          await Directory.systemTemp.createTemp('butterfly_ota_sec_test_');
      try {
        var installerCalled = false;
        final otaService = MobileOtaUpdateService(
          preferAutoFlavor: true,
          apiLatestUrl: '$baseUrl/api/latest',
          webBaseUrl: baseUrl,
          requireChecksumOverride: true,
          currentVersionOverride: '1.0.0',
          isAndroidOverride: true,
          canInstallPackagesOverride: () async => true,
          tempDirOverride: () async => tempDir,
          installApkOverride: (_) async {
            installerCalled = true;
            return true;
          },
        );

        // 1. Untrusted external HTTP/HTTPS host is blocked before any download.
        await expectLater(
          () => otaService.downloadAndInstall(
            const OtaCheckSummary(
              currentVersion: '1.0.0',
              latestVersion: '1.0.1',
              downloadUrl: 'https://evil.example/malware.apk',
              apkName: 'malware.apk',
              updateAvailable: true,
            ),
          ),
          throwsA(isA<SecurityException>()),
        );
        expect(installerCalled, isFalse);

        // 2. Tampered SHA-256 digest aborts install and deletes downloaded APK.
        await expectLater(
          () => otaService.downloadAndInstall(
            OtaCheckSummary(
              currentVersion: '1.0.0',
              latestVersion: '1.0.1',
              downloadUrl:
                  '$baseUrl/angyNeko/butterfly/releases/download/v1.0.1/red-cracker-v1.0.1-auto-release.apk',
              apkName: 'red-cracker-v1.0.1-auto-release.apk',
              sha256Hex: '0' * 64,
              updateAvailable: true,
            ),
          ),
          throwsA(isA<SecurityException>()),
        );
        expect(installerCalled, isFalse);
        final leftoverApks = Directory(p.join(tempDir.path, 'updates'))
            .listSync()
            .whereType<File>()
            .where((f) => f.path.endsWith('.apk'));
        expect(leftoverApks, isEmpty);
      } finally {
        await tempDir.delete(recursive: true);
      }
    });
  });
}
