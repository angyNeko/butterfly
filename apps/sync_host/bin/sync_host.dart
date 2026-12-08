// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:butterfly_core/core.dart';
import 'package:butterfly_sync_host/sync_host_server.dart';
import 'package:butterfly_sync_host/sync_store.dart';
import 'package:path/path.dart' as p;

Directory? _detectWebRoot(String? explicitArg) {
  if (explicitArg != null && explicitArg.trim().isNotEmpty) {
    final dir = Directory(explicitArg.trim());
    if (File(p.join(dir.path, 'index.html')).existsSync()) {
      return dir;
    }
    stderr.writeln(
      '[sync-host] Warning: --web-dir "${dir.path}" does not contain index.html',
    );
    return null;
  }

  final exeDir = p.dirname(Platform.resolvedExecutable);
  final candidates = [
    Directory(p.join(exeDir, 'web')),
    Directory(p.join(Directory.current.path, 'web')),
  ];
  for (final dir in candidates) {
    if (File(p.join(dir.path, 'index.html')).existsSync()) {
      return dir;
    }
  }
  return null;
}

Future<void> _openBrowser(String url) async {
  try {
    if (Platform.isWindows) {
      await Process.start(
        'cmd',
        ['/c', 'start', '', url],
        mode: ProcessStartMode.detached,
      );
    } else if (Platform.isMacOS) {
      await Process.start('open', [url], mode: ProcessStartMode.detached);
    } else if (Platform.isLinux) {
      await Process.start('xdg-open', [url], mode: ProcessStartMode.detached);
    }
  } catch (e) {
    stdout.writeln('[sync-host] Could not open browser automatically: $e');
    stdout.writeln('[sync-host] Open manually: $url');
  }
}

Future<void> main(List<String> args) async {
  var isDev = false;
  int? lanPortArg;
  int? webPortArg;
  int? discoveryPortArg;
  String? dataDirArg;
  String? hostNameArg;
  String? webDirArg;
  bool? openBrowserArg;

  for (var i = 0; i < args.length; i++) {
    final arg = args[i];
    if (arg == '--dev') {
      isDev = true;
    } else if (arg == '--lan-port' && i + 1 < args.length) {
      lanPortArg = int.tryParse(args[++i]);
    } else if (arg == '--web-port' && i + 1 < args.length) {
      webPortArg = int.tryParse(args[++i]);
    } else if (arg == '--discovery-port' && i + 1 < args.length) {
      discoveryPortArg = int.tryParse(args[++i]);
    } else if (arg == '--data-dir' && i + 1 < args.length) {
      dataDirArg = args[++i];
    } else if (arg == '--host-name' && i + 1 < args.length) {
      hostNameArg = args[++i];
    } else if (arg == '--web-dir' && i + 1 < args.length) {
      webDirArg = args[++i];
    } else if (arg == '--open') {
      openBrowserArg = true;
    } else if (arg == '--no-open') {
      openBrowserArg = false;
    }
  }

  final environment = isDev ? kLanSyncEnvDev : kLanSyncEnvRelease;
  final defaults = lanSyncPortsForEnv(environment);
  final lanPort = lanPortArg ?? defaults.lanPort;
  final webPort = webPortArg ?? defaults.webPort;
  final discoveryPort = discoveryPortArg ?? defaults.discoveryPort;

  final home = Platform.environment['USERPROFILE'] ??
      Platform.environment['HOME'] ??
      Directory.current.path;
  final defaultFolder =
      isDev ? '.butterfly_sync_host_dev' : '.butterfly_sync_host';
  final dataDir = Directory(
    dataDirArg ?? p.join(home, defaultFolder),
  );
  final webRootDir = _detectWebRoot(webDirArg);
  final shouldAutoOpen = openBrowserArg ?? (webRootDir != null);

  final effectiveHostName = hostNameArg ??
      (isDev ? '${Platform.localHostname.trim()} (Dev)' : null);

  final store = SyncHostStore(dataDir);
  await store.initialize(hostNameOverride: effectiveHostName);

  final server = LanSyncHostServer(
    store: store,
    environment: environment,
    lanPort: lanPort,
    webPort: webPort,
    discoveryPort: discoveryPort,
    webRootDir: webRootDir,
    logger: (line) => stdout.writeln('[sync-host] $line'),
  );

  try {
    await server.start();
  } on SocketException catch (e) {
    stderr.writeln('');
    stderr.writeln(
      'Could not bind port ($e). Another Red Cracker Web / Sync Host '
      '($environment) instance may already be running on http://127.0.0.1:$webPort.',
    );
    if (shouldAutoOpen) {
      final url = 'http://127.0.0.1:$webPort';
      stderr.writeln('Opening existing instance at $url ...');
      await _openBrowser(url);
    }
    exitCode = 1;
    return;
  }

  final webUrl = 'http://127.0.0.1:${server.boundWebPort}';
  stdout.writeln('');
  stdout.writeln(
    'Red Cracker Web & LAN Sync Host [$environment] is running (Ctrl+C to stop).',
  );
  if (webRootDir != null) {
    stdout.writeln('  Web App URL    : $webUrl');
  } else {
    stdout.writeln('  Web API URL    : $webUrl (dev mode — no bundled web/ folder)');
  }
  stdout.writeln('  Data directory : ${dataDir.path}');
  stdout.writeln('  Paired devices : ${store.pairedDevices.length}');
  stdout.writeln('  Synced rows    : ${store.totalRowCount} (seq=${store.serverSeq})');
  stdout.writeln('');

  if (shouldAutoOpen) {
    await _openBrowser(webUrl);
  }

  final done = Completer<void>();
  ProcessSignal.sigint.watch().listen((_) async {
    stdout.writeln('\nShutting down Red Cracker Web & LAN Sync Host...');
    await server.stop();
    if (!done.isCompleted) done.complete();
  });

  await done.future;
}
