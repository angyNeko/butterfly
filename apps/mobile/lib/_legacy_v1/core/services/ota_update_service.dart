// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class ReleaseInfo {
  final String tagName;
  final String version;
  final String releaseNotes;
  final String apkUrl;
  final String apkName;
  final int? apkSizeBytes;
  final DateTime? publishedAt;
  final String? htmlUrl;

  const ReleaseInfo({
    required this.tagName,
    required this.version,
    required this.releaseNotes,
    required this.apkUrl,
    required this.apkName,
    this.apkSizeBytes,
    this.publishedAt,
    this.htmlUrl,
  });
}

class UpdateCheckResult {
  final String currentVersion;
  final String currentBuildNumber;
  final bool isDevBuild;
  final ReleaseInfo? latestRelease;
  final bool updateAvailable;

  const UpdateCheckResult({
    required this.currentVersion,
    required this.currentBuildNumber,
    required this.isDevBuild,
    required this.latestRelease,
    required this.updateAvailable,
  });
}

/// Checks GitHub Releases for newer APKs, downloads them into app cache, and
/// hands them off to Android's package installer via [MethodChannel].
class OtaUpdateService {
  static const repoOwner = 'angyNeko';
  static const repoName = 'butterfly';
  static const _latestReleaseUrl =
      'https://api.github.com/repos/$repoOwner/$repoName/releases/latest';
  static const _channel = MethodChannel('com.angyorg.butterfly/updater');
  static const _updatesSubdir = 'updates';

  static Future<UpdateCheckResult> checkForUpdate() async {
    final info = await PackageInfo.fromPlatform();
    final isDev = info.packageName.endsWith('.dev');

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client.getUrl(Uri.parse(_latestReleaseUrl));
      request.headers.set(
        HttpHeaders.userAgentHeader,
        'Butterfly-Android/${info.version}',
      );
      request.headers.set(
        HttpHeaders.acceptHeader,
        'application/vnd.github+json',
      );

      final response = await request.close().timeout(
        const Duration(seconds: 15),
      );
      final body = await response.transform(utf8.decoder).join();

      if (response.statusCode == HttpStatus.notFound) {
        return UpdateCheckResult(
          currentVersion: info.version,
          currentBuildNumber: info.buildNumber,
          isDevBuild: isDev,
          latestRelease: null,
          updateAvailable: false,
        );
      }

      if (response.statusCode != HttpStatus.ok) {
        throw Exception('GitHub API returned HTTP ${response.statusCode}.');
      }

      final release = parseLatestRelease(body);
      final hasUpdate =
          release != null && isNewerVersion(release.version, info.version);

      return UpdateCheckResult(
        currentVersion: info.version,
        currentBuildNumber: info.buildNumber,
        isDevBuild: isDev,
        latestRelease: release,
        updateAvailable: hasUpdate,
      );
    } finally {
      client.close(force: true);
    }
  }

  /// Downloads [release]'s APK to `<tempDir>/updates/` and returns the local file.
  static Future<File> downloadApk(
    ReleaseInfo release, {
    void Function(int receivedBytes, int totalBytes)? onProgress,
  }) async {
    final tempDir = await getTemporaryDirectory();
    final updatesDir = Directory(p.join(tempDir.path, _updatesSubdir));
    if (await updatesDir.exists()) {
      // Remove stale APKs from previous update attempts.
      await for (final entity in updatesDir.list()) {
        if (entity is File && entity.path.endsWith('.apk')) {
          try {
            await entity.delete();
          } catch (_) {}
        }
      }
    } else {
      await updatesDir.create(recursive: true);
    }

    final safeName = release.apkName.replaceAll(
      RegExp(r'[^A-Za-z0-9._-]'),
      '_',
    );
    final targetFile = File(p.join(updatesDir.path, safeName));
    final partFile = File('${targetFile.path}.part');

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    IOSink? sink;
    try {
      final request = await client.getUrl(Uri.parse(release.apkUrl));
      request.headers.set(HttpHeaders.userAgentHeader, 'Butterfly-Android');

      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) {
        throw Exception('APK download failed (HTTP ${response.statusCode}).');
      }

      final totalBytes = response.contentLength > 0
          ? response.contentLength
          : (release.apkSizeBytes ?? -1);
      var receivedBytes = 0;

      sink = partFile.openWrite();
      await for (final chunk in response) {
        sink.add(chunk);
        receivedBytes += chunk.length;
        onProgress?.call(receivedBytes, totalBytes);
      }
      await sink.flush();
      await sink.close();
      sink = null;

      if (receivedBytes == 0) {
        throw Exception('Downloaded APK was empty.');
      }
      if (await targetFile.exists()) {
        await targetFile.delete();
      }
      return await partFile.rename(targetFile.path);
    } catch (_) {
      await sink?.close();
      if (await partFile.exists()) {
        try {
          await partFile.delete();
        } catch (_) {}
      }
      rethrow;
    } finally {
      client.close(force: true);
    }
  }

  static Future<bool> canInstallPackages() async {
    if (!Platform.isAndroid) return false;
    return await _channel.invokeMethod<bool>('canInstallPackages') ?? false;
  }

  static Future<bool> requestInstallPermission() async {
    if (!Platform.isAndroid) return false;
    return await _channel.invokeMethod<bool>('requestInstallPermission') ??
        false;
  }

  static Future<void> installApk(String apkPath) async {
    if (!Platform.isAndroid) {
      throw UnsupportedError('APK installation is only supported on Android.');
    }
    await _channel.invokeMethod<bool>('installApk', {'path': apkPath});
  }

  /// Parses GitHub's `/releases/latest` JSON payload. Returns null if no `.apk`
  /// asset is attached to the release.
  @visibleForTesting
  static ReleaseInfo? parseLatestRelease(String jsonBody) {
    final decoded = jsonDecode(jsonBody) as Map<String, dynamic>;
    final tagName = (decoded['tag_name'] as String? ?? '').trim();
    if (tagName.isEmpty) return null;

    final assets = (decoded['assets'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .where((a) {
          final name = (a['name'] as String? ?? '').toLowerCase();
          final url = (a['browser_download_url'] as String? ?? '');
          return name.endsWith('.apk') && url.isNotEmpty;
        })
        .toList();

    if (assets.isEmpty) return null;

    // Prefer an APK whose name doesn't mention "debug" (and prefer "release" if present).
    Map<String, dynamic> chosen = assets.first;
    for (final asset in assets) {
      final name = (asset['name'] as String).toLowerCase();
      if (name.contains('release') && !name.contains('debug')) {
        chosen = asset;
        break;
      }
    }

    final cleanVersion = _normalizeVersion(tagName);
    final publishedRaw = decoded['published_at'] as String?;

    return ReleaseInfo(
      tagName: tagName,
      version: cleanVersion,
      releaseNotes: (decoded['body'] as String? ?? '').trim(),
      apkUrl: chosen['browser_download_url'] as String,
      apkName: chosen['name'] as String,
      apkSizeBytes: (chosen['size'] as num?)?.toInt(),
      publishedAt: publishedRaw != null
          ? DateTime.tryParse(publishedRaw)
          : null,
      htmlUrl: decoded['html_url'] as String?,
    );
  }

  /// Returns true if [candidate] is strictly newer than [current] using semver
  /// (`major.minor.patch`, ignoring any leading `v` or `-prerelease`/`+build`).
  @visibleForTesting
  static bool isNewerVersion(String candidate, String current) {
    final cParts = _parseSemverParts(candidate);
    final curParts = _parseSemverParts(current);
    if (cParts == null || curParts == null) return false;

    final maxLen = cParts.length > curParts.length
        ? cParts.length
        : curParts.length;
    for (var i = 0; i < maxLen; i++) {
      final a = i < cParts.length ? cParts[i] : 0;
      final b = i < curParts.length ? curParts[i] : 0;
      if (a != b) return a > b;
    }
    return false;
  }

  static String _normalizeVersion(String raw) {
    var v = raw.trim();
    if (v.startsWith('v') || v.startsWith('V')) {
      v = v.substring(1);
    }
    return v;
  }

  static List<int>? _parseSemverParts(String raw) {
    final normalized = _normalizeVersion(raw);
    final core = normalized.split(RegExp(r'[-+]')).first;
    if (core.isEmpty) return null;
    final parts = core.split('.');
    final nums = <int>[];
    for (final part in parts) {
      final parsed = int.tryParse(part);
      if (parsed == null) return null;
      nums.add(parsed);
    }
    return nums;
  }
}
