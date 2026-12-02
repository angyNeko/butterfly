// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:butterfly_core/core.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// GitHub Releases OTA updater implementation using `MainActivity.kt`'s
/// `com.angyorg.butterfly/updater` FileProvider installer channel.
class MobileOtaUpdateService implements OtaUpdateBridge {
  static const _repoOwner = 'angyNeko';
  static const _repoName = 'butterfly';
  static const _latestReleaseUrl =
      'https://api.github.com/repos/$_repoOwner/$_repoName/releases/latest';
  static const _channel = MethodChannel('com.angyorg.butterfly/updater');

  final bool preferAutoFlavor;

  const MobileOtaUpdateService({this.preferAutoFlavor = true});

  @override
  Future<OtaCheckSummary> checkForUpdate() async {
    final info = await PackageInfo.fromPlatform();
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await client.getUrl(Uri.parse(_latestReleaseUrl));
      req.headers.set(
        HttpHeaders.userAgentHeader,
        'Butterfly-Android/${info.version}',
      );
      req.headers.set(
        HttpHeaders.acceptHeader,
        'application/vnd.github+json',
      );
      final resp = await req.close().timeout(const Duration(seconds: 15));
      final body = await resp.transform(utf8.decoder).join();

      if (resp.statusCode != HttpStatus.ok) {
        return OtaCheckSummary(
          currentVersion: '${info.version}+${info.buildNumber}',
          updateAvailable: false,
        );
      }

      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) {
        return OtaCheckSummary(
          currentVersion: '${info.version}+${info.buildNumber}',
          updateAvailable: false,
        );
      }

      final tag = decoded['tag_name']?.toString() ?? '';
      final latestVersion = tag.replaceFirst(RegExp(r'^v'), '');
      final notes = decoded['body']?.toString() ?? '';
      final assets = (decoded['assets'] as List?) ?? const [];
      final flavorMarker = preferAutoFlavor ? '-auto-' : '-standard-';
      Map<String, dynamic>? apkAsset;
      Map<String, dynamic>? fallbackApkAsset;
      for (final a in assets) {
        if (a is! Map<String, dynamic>) continue;
        final name = a['name']?.toString().toLowerCase() ?? '';
        if (!name.endsWith('.apk')) continue;
        fallbackApkAsset ??= a;
        if (name.contains(flavorMarker)) {
          apkAsset = a;
          break;
        }
      }
      apkAsset ??= fallbackApkAsset;

      final hasUpdate = latestVersion.isNotEmpty &&
          apkAsset != null &&
          _isNewerVersion(latestVersion, info.version);

      return OtaCheckSummary(
        currentVersion: '${info.version}+${info.buildNumber}',
        latestVersion: latestVersion.isEmpty ? null : latestVersion,
        releaseNotes: notes,
        downloadUrl: apkAsset?['browser_download_url']?.toString(),
        apkName: apkAsset?['name']?.toString(),
        apkSizeBytes: (apkAsset?['size'] as num?)?.toInt(),
        updateAvailable: hasUpdate,
      );
    } finally {
      client.close(force: true);
    }
  }

  @override
  Future<bool> downloadAndInstall(
    OtaCheckSummary summary, {
    void Function(double progress)? onProgress,
  }) async {
    if (!Platform.isAndroid || summary.downloadUrl == null) return false;

    final canInstall =
        await _channel.invokeMethod<bool>('canInstallPackages') ?? false;
    if (!canInstall) {
      final granted =
          await _channel.invokeMethod<bool>('requestInstallPermission') ??
              false;
      if (!granted) return false;
    }

    final tempDir = await getTemporaryDirectory();
    final updatesDir = Directory(p.join(tempDir.path, 'updates'));
    if (!await updatesDir.exists()) {
      await updatesDir.create(recursive: true);
    }
    final safeName = (summary.apkName ?? 'butterfly_update.apk')
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final target = File(p.join(updatesDir.path, safeName));

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    IOSink? sink;
    try {
      final req = await client.getUrl(Uri.parse(summary.downloadUrl!));
      req.headers.set(HttpHeaders.userAgentHeader, 'Butterfly-Android');
      final resp = await req.close();
      if (resp.statusCode != HttpStatus.ok) return false;

      final total = resp.contentLength > 0
          ? resp.contentLength
          : (summary.apkSizeBytes ?? -1);
      var received = 0;
      sink = target.openWrite();
      await for (final chunk in resp) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) {
          onProgress?.call((received / total).clamp(0.0, 1.0));
        }
      }
      await sink.flush();
      await sink.close();
      sink = null;

      return await _channel.invokeMethod<bool>(
            'installApk',
            {'path': target.path},
          ) ??
          false;
    } finally {
      await sink?.close();
      client.close(force: true);
    }
  }

  static bool _isNewerVersion(String candidate, String current) {
    List<int> parseParts(String v) => v
        .split('+')
        .first
        .split('-')
        .first
        .split('.')
        .map((s) => int.tryParse(s) ?? 0)
        .toList();
    final a = parseParts(candidate);
    final b = parseParts(current);
    final len = a.length > b.length ? a.length : b.length;
    for (var i = 0; i < len; i++) {
      final av = i < a.length ? a[i] : 0;
      final bv = i < b.length ? b[i] : 0;
      if (av != bv) return av > bv;
    }
    return false;
  }
}
