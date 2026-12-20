// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:js_interop';
import 'dart:typed_data';

import 'package:butterfly_core/core.dart';
import 'package:web/web.dart' as web;

/// Web implementation of [BackupBridge] supporting browser Blob downloads for
/// binary exports such as Cash Forecast `.xlsx` workbooks.
class WebBackupService extends UnsupportedBackupBridge {
  const WebBackupService();

  @override
  Future<String?> saveBinaryFile({
    required Uint8List bytes,
    required String suggestedName,
    required String mimeType,
  }) async {
    final blob = web.Blob(
      <JSAny>[bytes.toJS].toJS,
      web.BlobPropertyBag(type: mimeType),
    );
    final url = web.URL.createObjectURL(blob);
    final anchor = web.HTMLAnchorElement()
      ..href = url
      ..download = suggestedName
      ..style.display = 'none';
    web.document.body?.append(anchor);
    anchor.click();
    anchor.remove();
    web.URL.revokeObjectURL(url);
    return suggestedName;
  }
}
