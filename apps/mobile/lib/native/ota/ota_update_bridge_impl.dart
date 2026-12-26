// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:butterfly_core/core.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// GitHub Releases OTA updater implementation using `MainActivity.kt`'s
/// `com.angyorg.butterfly/updater` FileProvider installer channel.
///
/// Queries the GitHub Releases API first and automatically falls back to
/// `github.com` release tag redirects + `expanded_assets` when `api.github.com`
/// hits the unauthenticated 60/hr IP rate limit (HTTP 403 / 429).
class MobileOtaUpdateService implements OtaUpdateBridge {
  static const _repoOwner = 'angyNeko';
  static const _repoName = 'butterfly';
  static const _defaultApiLatestUrl =
      'https://api.github.com/repos/$_repoOwner/$_repoName/releases/latest';
  static const _defaultWebBaseUrl = 'https://github.com';
  static const _channel = MethodChannel('com.angyorg.butterfly/updater');

  final bool preferAutoFlavor;
  final BackupBridge? backupBridge;
  final HyperIslandBridgeContract? hyperIslandBridge;
  final String apiLatestUrl;
  final String webBaseUrl;
  final bool? requireChecksumOverride;
  final String? currentVersionOverride;
  final bool? isAndroidOverride;
  final Future<bool> Function()? canInstallPackagesOverride;
  final Future<bool> Function(String apkPath)? installApkOverride;
  final Future<Directory> Function()? tempDirOverride;

  const MobileOtaUpdateService({
    this.preferAutoFlavor = true,
    this.backupBridge,
    this.hyperIslandBridge,
    @visibleForTesting this.apiLatestUrl = _defaultApiLatestUrl,
    @visibleForTesting this.webBaseUrl = _defaultWebBaseUrl,
    @visibleForTesting this.requireChecksumOverride,
    @visibleForTesting this.currentVersionOverride,
    @visibleForTesting this.isAndroidOverride,
    @visibleForTesting this.canInstallPackagesOverride,
    @visibleForTesting this.installApkOverride,
    @visibleForTesting this.tempDirOverride,
  });

  @override
  Future<OtaCheckSummary> checkForUpdate() async {
    final currentVersion = currentVersionOverride ??
        (await PackageInfo.fromPlatform()).version;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final apiResult = await _tryGitHubApi(client, currentVersion);
      if (apiResult.summary != null) {
        return apiResult.summary!;
      }

      // If api.github.com is rate-limited (403/429) or transiently failing,
      // fall back to github.com/releases/latest redirect + expanded_assets,
      // which is not subject to the 60 req/hr REST API quota.
      return await _fetchViaWebFallback(
        client,
        currentVersion,
        apiStatusCode: apiResult.statusCode,
      );
    } finally {
      client.close(force: true);
    }
  }

  Future<({OtaCheckSummary? summary, int statusCode})> _tryGitHubApi(
    HttpClient client,
    String currentVersion,
  ) async {
    final req = await client.getUrl(Uri.parse(apiLatestUrl));
    req.headers.set(
      HttpHeaders.userAgentHeader,
      'Butterfly-Android/$currentVersion',
    );
    req.headers.set(
      HttpHeaders.acceptHeader,
      'application/vnd.github+json',
    );
    final resp = await req.close().timeout(const Duration(seconds: 15));
    final body = await resp.transform(utf8.decoder).join();

    if (resp.statusCode != HttpStatus.ok) {
      return (summary: null, statusCode: resp.statusCode);
    }

    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) {
      return (summary: null, statusCode: resp.statusCode);
    }

    final tag = decoded['tag_name']?.toString() ?? '';
    final latestVersion = tag.replaceFirst(RegExp(r'^v'), '');
    final notes = decoded['body']?.toString() ?? '';
    final assets = (decoded['assets'] as List?) ?? const [];
    final flavorMarker = preferAutoFlavor ? '-auto-' : '-standard-';
    Map<String, dynamic>? apkAsset;
    Map<String, dynamic>? fallbackApkAsset;
    String? checksumsUrl;
    for (final a in assets) {
      if (a is! Map<String, dynamic>) continue;
      final name = a['name']?.toString() ?? '';
      final lower = name.toLowerCase();
      if (lower == 'sha256sums.txt') {
        checksumsUrl = a['browser_download_url']?.toString();
        continue;
      }
      if (!lower.endsWith('.apk')) continue;
      fallbackApkAsset ??= a;
      if (lower.contains(flavorMarker)) {
        apkAsset = a;
      }
    }
    apkAsset ??= fallbackApkAsset;

    String? apiSha256;
    final rawDigest = apkAsset?['digest']?.toString().trim() ?? '';
    if (rawDigest.toLowerCase().startsWith('sha256:')) {
      final candidate = rawDigest.substring(7).trim().toLowerCase();
      if (RegExp(r'^[0-9a-f]{64}$').hasMatch(candidate)) {
        apiSha256 = candidate;
      }
    }

    final hasUpdate = latestVersion.isNotEmpty &&
        apkAsset != null &&
        _isNewerVersion(latestVersion, currentVersion);

    return (
      statusCode: resp.statusCode,
      summary: OtaCheckSummary(
        currentVersion: currentVersion,
        latestVersion: latestVersion.isEmpty ? null : latestVersion,
        releaseNotes: notes,
        downloadUrl: apkAsset?['browser_download_url']?.toString(),
        apkName: apkAsset?['name']?.toString(),
        apkSizeBytes: (apkAsset?['size'] as num?)?.toInt(),
        sha256Hex: apiSha256,
        checksumsUrl: checksumsUrl,
        updateAvailable: hasUpdate,
      ),
    );
  }

  Future<OtaCheckSummary> _fetchViaWebFallback(
    HttpClient client,
    String currentVersion, {
    required int apiStatusCode,
  }) async {
    final normalizedWebBase = webBaseUrl.replaceAll(RegExp(r'/+$'), '');
    final latestReq = await client.getUrl(
      Uri.parse('$normalizedWebBase/$_repoOwner/$_repoName/releases/latest'),
    );
    latestReq.followRedirects = false;
    latestReq.headers.set(
      HttpHeaders.userAgentHeader,
      'Butterfly-Android/$currentVersion',
    );
    final latestResp =
        await latestReq.close().timeout(const Duration(seconds: 15));
    await latestResp.drain<void>();

    final location = latestResp.headers.value(HttpHeaders.locationHeader) ?? '';
    final tag = extractTagFromReleaseLocation(location);
    if (tag == null || tag.isEmpty) {
      throw HttpException(
        'GitHub update check failed (API HTTP $apiStatusCode, Web HTTP ${latestResp.statusCode})',
      );
    }

    final assetsReq = await client.getUrl(
      Uri.parse(
        '$normalizedWebBase/$_repoOwner/$_repoName/releases/expanded_assets/$tag',
      ),
    );
    assetsReq.headers.set(
      HttpHeaders.userAgentHeader,
      'Butterfly-Android/$currentVersion',
    );
    final assetsResp =
        await assetsReq.close().timeout(const Duration(seconds: 15));
    final assetsHtml = await assetsResp.transform(utf8.decoder).join();

    if (assetsResp.statusCode != HttpStatus.ok) {
      throw HttpException(
        'GitHub release assets failed (API HTTP $apiStatusCode, Assets HTTP ${assetsResp.statusCode})',
      );
    }

    final selected = selectApkFromExpandedAssetsHtml(
      html: assetsHtml,
      tag: tag,
      webBaseUrl: normalizedWebBase,
      preferAutoFlavor: preferAutoFlavor,
    );

    final latestVersion = tag.replaceFirst(RegExp(r'^v'), '');
    final hasUpdate = latestVersion.isNotEmpty &&
        selected != null &&
        _isNewerVersion(latestVersion, currentVersion);

    var notes = '';
    if (hasUpdate) {
      notes = await _tryFetchReleaseNotesFromRaw(
        client,
        normalizedWebBase: normalizedWebBase,
        tag: tag,
        currentVersion: currentVersion,
      );
    }

    final checksumsUrl =
        '$normalizedWebBase/$_repoOwner/$_repoName/releases/download/$tag/SHA256SUMS.txt';

    return OtaCheckSummary(
      currentVersion: currentVersion,
      latestVersion: latestVersion.isEmpty ? null : latestVersion,
      releaseNotes: notes,
      downloadUrl: selected?.downloadUrl,
      apkName: selected?.apkName,
      checksumsUrl: checksumsUrl,
      updateAvailable: hasUpdate,
    );
  }

  Future<String> _tryFetchReleaseNotesFromRaw(
    HttpClient client, {
    required String normalizedWebBase,
    required String tag,
    required String currentVersion,
  }) async {
    try {
      final req = await client.getUrl(
        Uri.parse(
          '$normalizedWebBase/$_repoOwner/$_repoName/raw/$tag/docs/releases/$tag.md',
        ),
      );
      req.headers.set(
        HttpHeaders.userAgentHeader,
        'Butterfly-Android/$currentVersion',
      );
      final resp = await req.close().timeout(const Duration(seconds: 4));
      final text = await resp.transform(utf8.decoder).join();
      if (resp.statusCode == HttpStatus.ok) {
        return text.trim();
      }
    } catch (_) {}
    return '';
  }

  @visibleForTesting
  static String? extractTagFromReleaseLocation(String location) {
    final trimmed = location.trim();
    if (trimmed.isEmpty) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null) return null;
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    final tagIdx = segments.indexOf('tag');
    if (tagIdx == -1 || tagIdx + 1 >= segments.length) return null;
    return segments[tagIdx + 1];
  }

  @visibleForTesting
  static ({String apkName, String downloadUrl})?
      selectApkFromExpandedAssetsHtml({
    required String html,
    required String tag,
    required String webBaseUrl,
    required bool preferAutoFlavor,
  }) {
    final escapedTag = RegExp.escape(tag);
    final pattern = RegExp(
      '(/$_repoOwner/$_repoName/releases/download/$escapedTag/([^"<>\\s]+\\.apk))',
      caseSensitive: false,
    );
    final flavorMarker = preferAutoFlavor ? '-auto-' : '-standard-';
    ({String apkName, String downloadUrl})? fallback;
    for (final match in pattern.allMatches(html)) {
      final relPath = match.group(1);
      final fileName = match.group(2);
      if (relPath == null || fileName == null) continue;
      final candidate = (
        apkName: Uri.decodeComponent(fileName),
        downloadUrl: '$webBaseUrl$relPath',
      );
      fallback ??= candidate;
      if (candidate.apkName.toLowerCase().contains(flavorMarker)) {
        return candidate;
      }
    }
    return fallback;
  }

  @override
  Future<bool> downloadAndInstall(
    OtaCheckSummary summary, {
    void Function(double progress)? onProgress,
    void Function(String status)? onStatus,
  }) async {
    final isAndroid = isAndroidOverride ?? Platform.isAndroid;
    if (!isAndroid || summary.downloadUrl == null) return false;

    final downloadUri = Uri.tryParse(summary.downloadUrl!.trim());
    if (downloadUri == null || !_isAllowedOtaUri(downloadUri)) {
      throw SecurityException(
        'Blocked OTA download from untrusted URL: ${summary.downloadUrl}',
      );
    }

    final canInstall = canInstallPackagesOverride != null
        ? await canInstallPackagesOverride!()
        : await _channel.invokeMethod<bool>('canInstallPackages') ?? false;
    if (!canInstall) {
      if (canInstallPackagesOverride != null) return false;
      final granted =
          await _channel.invokeMethod<bool>('requestInstallPermission') ??
              false;
      if (!granted) return false;
    }

    final tempDir =
        tempDirOverride != null ? await tempDirOverride!() : await getTemporaryDirectory();
    final updatesDir = Directory(p.join(tempDir.path, 'updates'));
    if (!await updatesDir.exists()) {
      await updatesDir.create(recursive: true);
    }
    final safeName = (summary.apkName ?? 'butterfly_update.apk')
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final target = File(p.join(updatesDir.path, safeName));

    // Remove older cached APKs so only the current update APK remains.
    await for (final entity in updatesDir.list()) {
      if (entity is File &&
          entity.path != target.path &&
          entity.path.toLowerCase().endsWith('.apk')) {
        try {
          await entity.delete();
        } catch (_) {}
      }
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    IOSink? sink;
    final island = hyperIslandBridge;
    final versionLabel = (summary.latestVersion?.isNotEmpty == true)
        ? 'v${summary.latestVersion}'
        : 'update';
    var lastIslandPct = -1;
    var lastIslandMs = 0;

    Future<void> pushIsland({
      required String title,
      required String subtitle,
      int? percent,
      bool isCompleted = false,
      bool isError = false,
    }) async {
      if (island == null || !island.isSupported) return;
      await island.showTaskProgress(
        taskKey: 'ota',
        title: title,
        subtitle: subtitle,
        progressPercent: percent,
        isCompleted: isCompleted,
        isError: isError,
        openAction: 'open_updates',
      );
    }

    try {
      onStatus?.call('Downloading update…');
      await pushIsland(
        title: 'Downloading $versionLabel',
        subtitle: 'Connecting to GitHub Releases…',
        percent: 0,
      );
      final resp = await _getWithValidatedRedirects(client, downloadUri);
      if (resp.statusCode != HttpStatus.ok) {
        await resp.drain<void>();
        await pushIsland(
          title: 'Update Download Failed',
          subtitle: 'HTTP ${resp.statusCode}',
          isError: true,
        );
        return false;
      }

      final total = resp.contentLength > 0
          ? resp.contentLength
          : (summary.apkSizeBytes ?? -1);
      var received = 0;
      sink = target.openWrite();
      await for (final chunk in resp) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) {
          final frac = (received / total).clamp(0.0, 1.0);
          onProgress?.call(frac);
          final pct = (frac * 100).round().clamp(0, 99);
          final nowMs = DateTime.now().millisecondsSinceEpoch;
          if (pct >= lastIslandPct + 3 || nowMs - lastIslandMs >= 300) {
            lastIslandPct = pct;
            lastIslandMs = nowMs;
            final mbRec = (received / (1024 * 1024)).toStringAsFixed(1);
            final mbTot = (total / (1024 * 1024)).toStringAsFixed(1);
            await pushIsland(
              title: 'Downloading $versionLabel',
              subtitle: '$mbRec / $mbTot MB · $pct%',
              percent: pct,
            );
          }
        }
      }
      await sink.flush();
      await sink.close();
      sink = null;

      // Verify SHA-256 integrity of downloaded APK against API digest or
      // published SHA256SUMS.txt BEFORE creating backup or invoking installer.
      onStatus?.call('Verifying APK checksum…');
      final expectedSha256 = await _resolveExpectedSha256(
        client,
        summary: summary,
        downloadUri: downloadUri,
      );
      final requireChecksum =
          requireChecksumOverride ?? (webBaseUrl == _defaultWebBaseUrl);
      if (expectedSha256 == null && requireChecksum) {
        try {
          if (await target.exists()) await target.delete();
        } catch (_) {}
        throw const SecurityException(
          'Missing SHA256SUMS.txt verification manifest for OTA update.',
        );
      }
      if (expectedSha256 != null) {
        final actualDigest = await sha256.bind(target.openRead()).first;
        final actualHex = actualDigest.toString().toLowerCase();
        if (actualHex != expectedSha256.toLowerCase()) {
          try {
            if (await target.exists()) await target.delete();
          } catch (_) {}
          throw SecurityException(
            'OTA APK SHA-256 mismatch (expected $expectedSha256, got $actualHex).',
          );
        }
      }

      // Create or verify the single rolling pre-update backup right before
      // handing the APK to the Android package installer.
      if (backupBridge != null) {
        onStatus?.call('Creating pre-update backup…');
        await pushIsland(
          title: 'Preparing $versionLabel',
          subtitle: 'Creating pre-update backup…',
          percent: 98,
        );
        final backupInfo = await backupBridge!.createPreUpdateAutoBackup(
          currentVersion: summary.currentVersion,
          targetVersion: summary.latestVersion,
        );
        if (backupInfo != null) {
          onStatus?.call(
            backupInfo.skippedAsUnchanged
                ? 'Pre-update backup already up to date.'
                : 'Auto-backup saved (${backupInfo.locationLabel}).',
          );
        }
      }

      onStatus?.call('Opening Android installer…');
      await pushIsland(
        title: '$versionLabel Ready',
        subtitle: 'Opening Android installer…',
        percent: 100,
        isCompleted: true,
      );
      if (installApkOverride != null) {
        return await installApkOverride!(target.path);
      }
      return await _channel.invokeMethod<bool>(
            'installApk',
            {'path': target.path},
          ) ??
          false;
    } catch (e) {
      await pushIsland(
        title: 'Update Failed',
        subtitle: 'Could not finish downloading $versionLabel',
        isError: true,
      );
      rethrow;
    } finally {
      await sink?.close();
      client.close(force: true);
    }
  }

  bool _isAllowedOtaUri(Uri uri) {
    final overrideBase = Uri.tryParse(webBaseUrl);
    if (overrideBase != null &&
        webBaseUrl != _defaultWebBaseUrl &&
        uri.scheme == overrideBase.scheme &&
        uri.host == overrideBase.host &&
        uri.port == overrideBase.port) {
      return true;
    }
    if (uri.scheme != 'https') return false;
    final host = uri.host.toLowerCase();
    return host == 'github.com' ||
        host == 'api.github.com' ||
        host == 'githubusercontent.com' ||
        host.endsWith('.githubusercontent.com');
  }

  Future<HttpClientResponse> _getWithValidatedRedirects(
    HttpClient client,
    Uri initialUri,
  ) async {
    var current = initialUri;
    for (var hop = 0; hop < 6; hop++) {
      if (!_isAllowedOtaUri(current)) {
        throw SecurityException(
          'Blocked OTA redirect to untrusted URL: $current',
        );
      }
      final req = await client.getUrl(current);
      req.followRedirects = false;
      req.headers.set(HttpHeaders.userAgentHeader, 'Butterfly-Android');
      final resp = await req.close().timeout(const Duration(seconds: 20));
      if (resp.isRedirect) {
        final loc = resp.headers.value(HttpHeaders.locationHeader);
        await resp.drain<void>();
        if (loc == null || loc.isEmpty) {
          throw const HttpException('Redirect missing Location header.');
        }
        current = current.resolve(loc);
        continue;
      }
      return resp;
    }
    throw const HttpException('Too many redirects while downloading OTA asset.');
  }

  Future<String?> _resolveExpectedSha256(
    HttpClient client, {
    required OtaCheckSummary summary,
    required Uri downloadUri,
  }) async {
    final inline = summary.sha256Hex?.trim().toLowerCase();
    if (inline != null && RegExp(r'^[0-9a-f]{64}$').hasMatch(inline)) {
      return inline;
    }
    final apkFileName = (summary.apkName?.trim().isNotEmpty == true)
        ? summary.apkName!.trim()
        : (downloadUri.pathSegments.isNotEmpty
            ? downloadUri.pathSegments.last
            : '');
    if (apkFileName.isEmpty) return null;

    final candidateUrl = summary.checksumsUrl ??
        downloadUri.resolve('SHA256SUMS.txt').toString();
    final sumsUri = Uri.tryParse(candidateUrl);
    if (sumsUri == null || !_isAllowedOtaUri(sumsUri)) return null;

    try {
      final resp = await _getWithValidatedRedirects(client, sumsUri);
      if (resp.statusCode != HttpStatus.ok) {
        await resp.drain<void>();
        return null;
      }
      final text = await resp.transform(utf8.decoder).join();
      return parseSha256SumsForAsset(text, apkFileName);
    } catch (_) {
      return null;
    }
  }

  @visibleForTesting
  static String? parseSha256SumsForAsset(String sumsText, String assetName) {
    final targetLower = assetName.trim().toLowerCase();
    for (final rawLine in const LineSplitter().convert(sumsText)) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      final match =
          RegExp(r'^([0-9a-fA-F]{64})\s+\*?(.+)$').firstMatch(line);
      if (match == null) continue;
      final hash = match.group(1)!.toLowerCase();
      final fileCol = p.posix.basename(match.group(2)!.trim()).toLowerCase();
      if (fileCol == targetLower) {
        return hash;
      }
    }
    return null;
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

class SecurityException implements Exception {
  final String message;
  const SecurityException(this.message);

  @override
  String toString() => 'SecurityException: $message';
}
