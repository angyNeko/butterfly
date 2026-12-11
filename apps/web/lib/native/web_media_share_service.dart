// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:butterfly_core/core.dart';
import 'package:web/web.dart' as web;

/// Web implementation of [MediaShareBridge] using standard DOM file input
/// (`<input type="file" accept="image/*">`) for QR upload and Blob download
/// for saving rendered collection receipt PNGs.
class WebMediaShareService implements MediaShareBridge {
  const WebMediaShareService();

  @override
  Future<PickedQrImage?> pickQrImage({bool fromCamera = false}) async {
    final completer = Completer<PickedQrImage?>();
    final input = web.HTMLInputElement()
      ..type = 'file'
      ..accept = 'image/*';

    void finish(PickedQrImage? value) {
      if (!completer.isCompleted) {
        completer.complete(value);
      }
    }

    input.addEventListener(
      'change',
      (web.Event _) {
        final files = input.files;
        if (files == null || files.length == 0) {
          finish(null);
          return;
        }
        final file = files.item(0);
        if (file == null) {
          finish(null);
          return;
        }
        file.arrayBuffer().toDart.then((jsBuf) {
          final bytes = jsBuf.toDart.asUint8List();
          if (bytes.isEmpty) {
            finish(null);
            return;
          }
          final mime = file.type.isNotEmpty ? file.type : 'image/png';
          finish(
            PickedQrImage(
              base64Data: base64Encode(bytes),
              mimeType: mime,
              byteLength: bytes.length,
            ),
          );
        }).catchError((_) => finish(null));
      }.toJS,
    );

    input.addEventListener(
      'cancel',
      (web.Event _) {
        finish(null);
      }.toJS,
    );

    input.click();
    return completer.future;
  }

  @override
  Future<String?> decodeQrFromImageBytes(Uint8List imageBytes) async => null;

  @override
  Future<Uint8List?> compressQrImageBytes(
    Uint8List imageBytes, {
    int maxDimension = 440,
    int quality = 85,
  }) async =>
      null;

  @override
  Future<void> sharePngImage({
    required Uint8List pngBytes,
    required String fileName,
    String? text,
    String? subject,
  }) async {
    final safeName = fileName.toLowerCase().endsWith('.png')
        ? fileName
        : '$fileName.png';
    final blob = web.Blob(
      <JSAny>[pngBytes.toJS].toJS,
      web.BlobPropertyBag(type: 'image/png'),
    );
    final url = web.URL.createObjectURL(blob);
    final anchor = web.HTMLAnchorElement()
      ..href = url
      ..download = safeName
      ..style.display = 'none';
    web.document.body?.append(anchor);
    anchor.click();
    anchor.remove();
    web.URL.revokeObjectURL(url);
  }
}
