// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:butterfly_mobile/native/ota/ota_update_bridge_impl.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('MobileOtaUpdateService', () {
    late HttpServer server;
    late String baseUrl;
    var apiStatusCode = HttpStatus.ok;
    var webRedirectStatus = HttpStatus.movedTemporarily;

    setUp(() async {
      apiStatusCode = HttpStatus.ok;
      webRedirectStatus = HttpStatus.movedTemporarily;
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      baseUrl = 'http://127.0.0.1:${server.port}';
      server.listen((req) async {
        final path = req.uri.path;
        if (path == '/api/latest') {
          req.response.statusCode = apiStatusCode;
          if (apiStatusCode == HttpStatus.ok) {
            req.response.write(
              jsonEncode({
                'tag_name': 'v2.7.2',
                'body': 'API release notes',
                'assets': [
                  {
                    'name': 'red-cracker-v2.7.2-standard-release.apk',
                    'browser_download_url':
                        '$baseUrl/angyNeko/butterfly/releases/download/v2.7.2/red-cracker-v2.7.2-standard-release.apk',
                    'size': 25000000,
                  },
                  {
                    'name': 'red-cracker-v2.7.2-auto-release.apk',
                    'browser_download_url':
                        '$baseUrl/angyNeko/butterfly/releases/download/v2.7.2/red-cracker-v2.7.2-auto-release.apk',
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
              '$baseUrl/angyNeko/butterfly/releases/tag/v2.7.2',
            );
          }
          await req.response.close();
          return;
        }

        if (path == '/angyNeko/butterfly/releases/expanded_assets/v2.7.2') {
          req.response.statusCode = HttpStatus.ok;
          req.response.write('''
<ul>
  <li><a href="/angyNeko/butterfly/releases/download/v2.7.2/red-cracker-v2.7.2-standard-release.apk">standard</a></li>
  <li><a href="/angyNeko/butterfly/releases/download/v2.7.2/red-cracker-v2.7.2-auto-release.apk">auto</a></li>
</ul>
''');
          await req.response.close();
          return;
        }

        if (path == '/angyNeko/butterfly/raw/v2.7.2/docs/releases/v2.7.2.md') {
          req.response.statusCode = HttpStatus.ok;
          req.response.write('Fallback release notes from docs');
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
        currentVersionOverride: '2.7.1',
      );
      final summary = await service.checkForUpdate();
      expect(summary.updateAvailable, isTrue);
      expect(summary.latestVersion, '2.7.2');
      expect(summary.apkName, 'red-cracker-v2.7.2-auto-release.apk');
      expect(summary.releaseNotes, 'API release notes');
      expect(summary.apkSizeBytes, 26000000);
    });

    test('falls back to github.com redirect + expanded_assets on HTTP 403 rate limit',
        () async {
      apiStatusCode = HttpStatus.forbidden;

      final autoService = MobileOtaUpdateService(
        preferAutoFlavor: true,
        apiLatestUrl: '$baseUrl/api/latest',
        webBaseUrl: baseUrl,
        currentVersionOverride: '2.7.1',
      );
      final summary = await autoService.checkForUpdate();
      expect(summary.updateAvailable, isTrue);
      expect(summary.latestVersion, '2.7.2');
      expect(summary.apkName, 'red-cracker-v2.7.2-auto-release.apk');
      expect(
        summary.downloadUrl,
        '$baseUrl/angyNeko/butterfly/releases/download/v2.7.2/red-cracker-v2.7.2-auto-release.apk',
      );
      expect(summary.releaseNotes, 'Fallback release notes from docs');

      final standardService = MobileOtaUpdateService(
        preferAutoFlavor: false,
        apiLatestUrl: '$baseUrl/api/latest',
        webBaseUrl: baseUrl,
        currentVersionOverride: '2.7.1',
      );
      final standardSummary = await standardService.checkForUpdate();
      expect(standardSummary.updateAvailable, isTrue);
      expect(
        standardSummary.apkName,
        'red-cracker-v2.7.2-standard-release.apk',
      );
    });

    test('throws instead of claiming up-to-date when both API and web fallback fail',
        () async {
      apiStatusCode = HttpStatus.forbidden;
      webRedirectStatus = HttpStatus.serviceUnavailable;

      final service = MobileOtaUpdateService(
        preferAutoFlavor: true,
        apiLatestUrl: '$baseUrl/api/latest',
        webBaseUrl: baseUrl,
        currentVersionOverride: '2.7.1',
      );
      await expectLater(service.checkForUpdate(), throwsA(isA<HttpException>()));
    });
  });
}
