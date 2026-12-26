// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:butterfly_core/core.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';

/// Result of automatic QR code localization on an image.
class DetectedQrBounds {
  /// Tight square crop rectangle (including a clean white quiet zone) in the
  /// coordinate space of the inspected image.
  final Rect cropRect;

  /// Estimated QR module width in pixels in the inspected image.
  final double moduleSize;

  const DetectedQrBounds({
    required this.cropRect,
    required this.moduleSize,
  });
}

class _FinderCluster {
  double sumX;
  double sumY;
  double sumModule;
  int count;

  _FinderCluster(this.sumX, this.sumY, this.sumModule) : count = 1;

  double get cx => sumX / count;
  double get cy => sumY / count;
  double get moduleSize => sumModule / count;

  void add(double x, double y, double m) {
    sumX += x;
    sumY += y;
    sumModule += m;
    count++;
  }
}

/// Pure-Dart QR finder-pattern detector (ISO/IEC 18004 1:1:3:1:1 ratio).
///
/// Works with black, blue (GCash), green/teal, or other colored QR modules
/// against a light/white quiet zone, returning a clean square [DetectedQrBounds]
/// around the detected QR code (including quiet zone padding), or `null` if no
/// 3-finder QR triangle was confidently localized.
DetectedQrBounds? detectQrBoundsFromRgba(
  Uint8List rgba,
  int width,
  int height,
) {
  if (width < 21 || height < 21 || rgba.length < width * height * 4) {
    return null;
  }

  // Binarize pixels using chroma-aware darkness so both black (Maya/QRPh) and
  // saturated colored QR modules (e.g. GCash blue #007DFE) register as dark
  // while white/pastel card backgrounds register as light.
  final pixelCount = width * height;
  final dark = Uint8List(pixelCount);
  for (var i = 0, p = 0; i < pixelCount; i++, p += 4) {
    final a = rgba[p + 3];
    if (a < 128) continue;
    final r = rgba[p];
    final g = rgba[p + 1];
    final b = rgba[p + 2];
    final luma = (77 * r + 150 * g + 29 * b) >> 8;
    final minC = r < g ? (r < b ? r : b) : (g < b ? g : b);
    if (luma < 170 || (minC < 70 && luma < 205)) {
      dark[i] = 1;
    }
  }

  bool matchesRatio(int s0, int s1, int s2, int s3, int s4) {
    final total = s0 + s1 + s2 + s3 + s4;
    if (total < 7) return false;
    final m = total / 7.0;
    final maxVar = m * 0.55;
    return (s0 - m).abs() < maxVar &&
        (s1 - m).abs() < maxVar &&
        (s2 - 3.0 * m).abs() < 3.0 * maxVar &&
        (s3 - m).abs() < maxVar &&
        (s4 - m).abs() < maxVar;
  }

  ({double cy, double total})? crossCheckVertical(
    int startRow,
    int col,
    int maxCount,
    int originalTotal,
  ) {
    if (col < 0 || col >= width) return null;
    if (dark[startRow * width + col] == 0) return null;

    var s0 = 0, s1 = 0, s2 = 0, s3 = 0, s4 = 0;

    // Walk up from startRow (center dark module s2 -> s1 -> s0)
    var r = startRow;
    while (r >= 0 && dark[r * width + col] == 1) {
      s2++;
      r--;
    }
    if (r < 0) return null;
    while (r >= 0 && dark[r * width + col] == 0 && s1 <= maxCount) {
      s1++;
      r--;
    }
    if (r < 0 || s1 > maxCount) return null;
    while (r >= 0 && dark[r * width + col] == 1 && s0 <= maxCount) {
      s0++;
      r--;
    }
    if (s0 > maxCount || s0 == 0) return null;

    // Walk down from startRow + 1 (remaining s2 -> s3 -> s4)
    r = startRow + 1;
    while (r < height && dark[r * width + col] == 1) {
      s2++;
      r++;
    }
    if (r >= height) return null;
    while (r < height && dark[r * width + col] == 0 && s3 <= maxCount) {
      s3++;
      r++;
    }
    if (r >= height || s3 > maxCount) return null;
    while (r < height && dark[r * width + col] == 1 && s4 <= maxCount) {
      s4++;
      r++;
    }
    if (s4 > maxCount || s4 == 0) return null;

    final vTotal = s0 + s1 + s2 + s3 + s4;
    if ((vTotal - originalTotal).abs() * 5 >= originalTotal * 2) return null;
    if (!matchesRatio(s0, s1, s2, s3, s4)) return null;

    final cy = r - s4 - s3 - s2 / 2.0;
    return (cy: cy, total: vTotal.toDouble());
  }

  ({double cx, double total})? crossCheckHorizontal(
    int row,
    int startCol,
    int maxCount,
    int originalTotal,
  ) {
    if (row < 0 || row >= height) return null;
    final rowOffset = row * width;
    if (dark[rowOffset + startCol] == 0) return null;

    var s0 = 0, s1 = 0, s2 = 0, s3 = 0, s4 = 0;

    var c = startCol;
    while (c >= 0 && dark[rowOffset + c] == 1) {
      s2++;
      c--;
    }
    if (c < 0) return null;
    while (c >= 0 && dark[rowOffset + c] == 0 && s1 <= maxCount) {
      s1++;
      c--;
    }
    if (c < 0 || s1 > maxCount) return null;
    while (c >= 0 && dark[rowOffset + c] == 1 && s0 <= maxCount) {
      s0++;
      c--;
    }
    if (s0 > maxCount || s0 == 0) return null;

    c = startCol + 1;
    while (c < width && dark[rowOffset + c] == 1) {
      s2++;
      c++;
    }
    if (c >= width) return null;
    while (c < width && dark[rowOffset + c] == 0 && s3 <= maxCount) {
      s3++;
      c++;
    }
    if (c >= width || s3 > maxCount) return null;
    while (c < width && dark[rowOffset + c] == 1 && s4 <= maxCount) {
      s4++;
      c++;
    }
    if (s4 > maxCount || s4 == 0) return null;

    final hTotal = s0 + s1 + s2 + s3 + s4;
    if ((hTotal - originalTotal).abs() * 5 >= originalTotal * 2) return null;
    if (!matchesRatio(s0, s1, s2, s3, s4)) return null;

    final cx = c - s4 - s3 - s2 / 2.0;
    return (cx: cx, total: hTotal.toDouble());
  }

  final clusters = <_FinderCluster>[];

  void recordCandidate(double cx, double cy, double moduleSize) {
    for (final cluster in clusters) {
      final dx = cluster.cx - cx;
      final dy = cluster.cy - cy;
      final limit = math.max(moduleSize, cluster.moduleSize) * 2.5;
      if (dx * dx + dy * dy <= limit * limit &&
          (cluster.moduleSize - moduleSize).abs() <=
              math.max(1.5, moduleSize * 0.45)) {
        cluster.add(cx, cy, moduleSize);
        return;
      }
    }
    clusters.add(_FinderCluster(cx, cy, moduleSize));
  }

  // Scan rows for horizontal 1:1:3:1:1 patterns, then cross-check vertically
  // and horizontally to filter out text/icons.
  final rowStep = height > 700 ? 2 : 1;
  final states = List<int>.filled(5, 0);

  for (var y = 0; y < height; y += rowStep) {
    states.fillRange(0, 5, 0);
    var currentState = 0;
    final rowOffset = y * width;

    void handlePossible(int endCol) {
      final hTotal =
          states[0] + states[1] + states[2] + states[3] + states[4];
      if (!matchesRatio(
        states[0],
        states[1],
        states[2],
        states[3],
        states[4],
      )) {
        return;
      }
      final cx = endCol - states[4] - states[3] - states[2] / 2.0;
      final vCheck = crossCheckVertical(
        y,
        cx.round(),
        states[2],
        hTotal,
      );
      if (vCheck == null) return;
      final hCheck = crossCheckHorizontal(
        vCheck.cy.round(),
        cx.round(),
        states[2],
        vCheck.total.round(),
      );
      if (hCheck == null) return;

      final estModule = (vCheck.total + hCheck.total) / 14.0;
      recordCandidate(hCheck.cx, vCheck.cy, estModule);
    }

    for (var x = 0; x < width; x++) {
      final isDark = dark[rowOffset + x] == 1;
      if (isDark) {
        if (currentState.isOdd) currentState++;
        states[currentState]++;
      } else {
        if (currentState.isEven) {
          if (currentState == 4) {
            handlePossible(x);
            // Shift run counts left by 2 (reuse last dark+light runs)
            states[0] = states[2];
            states[1] = states[3];
            states[2] = states[4];
            states[3] = 1;
            states[4] = 0;
            currentState = 3;
          } else {
            currentState++;
            states[currentState]++;
          }
        } else {
          states[currentState]++;
        }
      }
    }
    if (currentState == 4) {
      handlePossible(width);
    }
  }

  final valid = clusters.where((c) => c.count >= 2).toList()
    ..sort((a, b) => b.count.compareTo(a.count));
  if (valid.length < 3) return null;

  final top = valid.length > 12 ? valid.sublist(0, 12) : valid;

  // Find the best 3 finder patterns forming a right isosceles triangle.
  List<_FinderCluster>? bestTriple;
  double bestScore = -1.0;

  for (var i = 0; i < top.length; i++) {
    for (var j = i + 1; j < top.length; j++) {
      for (var k = j + 1; k < top.length; k++) {
        final a = top[i];
        final b = top[j];
        final c = top[k];

        final minM = math.min(a.moduleSize, math.min(b.moduleSize, c.moduleSize));
        final maxM = math.max(a.moduleSize, math.max(b.moduleSize, c.moduleSize));
        if (minM <= 0 || maxM / minM > 1.45) continue;

        final avgM = (a.moduleSize + b.moduleSize + c.moduleSize) / 3.0;

        double distSq(_FinderCluster p1, _FinderCluster p2) {
          final dx = p1.cx - p2.cx;
          final dy = p1.cy - p2.cy;
          return dx * dx + dy * dy;
        }

        final d = [distSq(a, b), distSq(b, c), distSq(c, a)]..sort();
        if (d[0] <= 0) continue;

        final minSpan = math.sqrt(d[0]);
        // Smallest QR (Version 1, 21x21) has finder center spacing of 14 modules.
        if (minSpan < avgM * 11.5) continue;

        final legRatio = d[1] / d[0];
        if (legRatio > 1.25) continue;

        final pythError = ((d[0] + d[1]) / d[2] - 1.0).abs();
        if (pythError > 0.16) continue;

        final votes = (a.count + b.count + c.count).toDouble();
        final geometryBonus =
            1.0 / (0.05 + (legRatio - 1.0).abs() + pythError);
        // Prefer larger real QR triangles over tiny coincidental icons.
        final sizeFactor = math.sqrt(minSpan);
        final score = votes * geometryBonus * sizeFactor;
        if (score > bestScore) {
          bestScore = score;
          bestTriple = [a, b, c];
        }
      }
    }
  }

  if (bestTriple == null) return null;

  final avgModule =
      (bestTriple[0].moduleSize +
          bestTriple[1].moduleSize +
          bestTriple[2].moduleSize) /
      3.0;
  final minX =
      bestTriple.map((p) => p.cx).reduce(math.min) - 3.5 * avgModule;
  final maxX =
      bestTriple.map((p) => p.cx).reduce(math.max) + 3.5 * avgModule;
  final minY =
      bestTriple.map((p) => p.cy).reduce(math.min) - 3.5 * avgModule;
  final maxY =
      bestTriple.map((p) => p.cy).reduce(math.max) + 3.5 * avgModule;

  final qrW = maxX - minX;
  final qrH = maxY - minY;
  final qrSide = math.max(qrW, qrH);
  final centerX = (minX + maxX) / 2.0;
  final centerY = (minY + maxY) / 2.0;

  // Include a clean white quiet zone (~3.5-4 modules) around the outer finder edges.
  final quietPad = math.max(avgModule * 3.5, qrSide * 0.075);
  final totalSide = qrSide + quietPad * 2.0;

  var left = centerX - totalSide / 2.0;
  var topY = centerY - totalSide / 2.0;
  final clampedSide = math.min(totalSide, math.min(width, height).toDouble());
  if (clampedSide < totalSide) {
    left = centerX - clampedSide / 2.0;
    topY = centerY - clampedSide / 2.0;
  }
  left = left.clamp(0.0, math.max(0.0, width - clampedSide));
  topY = topY.clamp(0.0, math.max(0.0, height - clampedSide));

  return DetectedQrBounds(
    cropRect: Rect.fromLTWH(left, topY, clampedSide, clampedSide),
    moduleSize: avgModule,
  );
}

/// Decodes raw image bytes into a [ui.Image] and automatically detects the QR
/// code bounding box (mapped to the full-resolution image coordinates).
Future<({ui.Image image, DetectedQrBounds? detected})> decodeAndDetectQrImage(
  Uint8List rawBytes,
) async {
  final fullCodec = await ui.instantiateImageCodec(rawBytes);
  final fullFrame = await fullCodec.getNextFrame();
  final fullImage = fullFrame.image;

  // Downscale to <= 960px on the longest side so dense Version 10+ QRPh/InstaPay
  // finder rings keep >= 4px per module while staying fast (< 40ms).
  const maxDetectDim = 960;
  final longest = math.max(fullImage.width, fullImage.height);
  final scale = longest > maxDetectDim ? maxDetectDim / longest : 1.0;
  final detectW = math.max(1, (fullImage.width * scale).round());
  final detectH = math.max(1, (fullImage.height * scale).round());

  ui.Image detectImage = fullImage;
  var shouldDisposeDetect = false;
  if (scale < 1.0) {
    final smallCodec = await ui.instantiateImageCodec(
      rawBytes,
      targetWidth: detectW,
      targetHeight: detectH,
    );
    final smallFrame = await smallCodec.getNextFrame();
    detectImage = smallFrame.image;
    shouldDisposeDetect = true;
  }

  try {
    final byteData =
        await detectImage.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (byteData == null) {
      return (image: fullImage, detected: null);
    }
    final rgbaCopy = Uint8List.fromList(byteData.buffer.asUint8List());
    final rawDetected = await compute(
      _detectQrBoundsIsolate,
      (rgba: rgbaCopy, width: detectImage.width, height: detectImage.height),
    );
    if (rawDetected == null) {
      return (image: fullImage, detected: null);
    }
    final scaleX = fullImage.width / detectImage.width;
    final scaleY = fullImage.height / detectImage.height;
    final mappedRect = Rect.fromLTRB(
      rawDetected.left * scaleX,
      rawDetected.top * scaleY,
      rawDetected.right * scaleX,
      rawDetected.bottom * scaleY,
    );
    return (
      image: fullImage,
      detected: DetectedQrBounds(
        cropRect: mappedRect,
        moduleSize: rawDetected.moduleSize * ((scaleX + scaleY) / 2.0),
      ),
    );
  } finally {
    if (shouldDisposeDetect) {
      detectImage.dispose();
    }
  }
}

({double left, double top, double right, double bottom, double moduleSize})?
    _detectQrBoundsIsolate(
  ({Uint8List rgba, int width, int height}) args,
) {
  final found = detectQrBoundsFromRgba(args.rgba, args.width, args.height);
  if (found == null) return null;
  return (
    left: found.cropRect.left,
    top: found.cropRect.top,
    right: found.cropRect.right,
    bottom: found.cropRect.bottom,
    moduleSize: found.moduleSize,
  );
}

/// Renders the [cropRect] region of [source] onto a crisp white square canvas
/// and encodes it as a PNG suitable for decoding or receipt sharing.
Future<Uint8List> renderCroppedQrPng(
  ui.Image source,
  Rect cropRect, {
  int outputSize = 440,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final outDim = outputSize.toDouble();

  // Solid white background preserves crisp QR quiet zones even when zoomed out.
  canvas.drawRect(
    Rect.fromLTWH(0, 0, outDim, outDim),
    Paint()..color = const Color(0xFFFFFFFF),
  );

  final imgBounds = Rect.fromLTWH(
    0,
    0,
    source.width.toDouble(),
    source.height.toDouble(),
  );
  final clippedSrc = cropRect.intersect(imgBounds);

  if (!clippedSrc.isEmpty && cropRect.width > 0 && cropRect.height > 0) {
    final dstLeft = ((clippedSrc.left - cropRect.left) / cropRect.width) * outDim;
    final dstTop = ((clippedSrc.top - cropRect.top) / cropRect.height) * outDim;
    final dstWidth = (clippedSrc.width / cropRect.width) * outDim;
    final dstHeight = (clippedSrc.height / cropRect.height) * outDim;

    canvas.drawImageRect(
      source,
      clippedSrc,
      Rect.fromLTWH(dstLeft, dstTop, dstWidth, dstHeight),
      Paint()..filterQuality = FilterQuality.high,
    );
  }

  final picture = recorder.endRecording();
  final outImage = await picture.toImage(outputSize, outputSize);
  try {
    final pngData = await outImage.toByteData(format: ui.ImageByteFormat.png);
    if (pngData == null) {
      throw StateError('Failed to encode cropped QR PNG.');
    }
    return pngData.buffer.asUint8List();
  } finally {
    outImage.dispose();
    picture.dispose();
  }
}

/// Computes the [InteractiveViewer] 2D transform matrix that frames [rect]
/// (in source-image pixel coordinates) inside a square viewport of size
/// [viewportSize].
Matrix4 viewerMatrixForCropRect(Rect rect, double viewportSize) {
  final side = math.max(rect.width, rect.height);
  if (side <= 0) return Matrix4.identity();
  final scale = viewportSize / side;
  final tx = (viewportSize - rect.width * scale) / 2.0 - rect.left * scale;
  final ty = (viewportSize - rect.height * scale) / 2.0 - rect.top * scale;
  return Matrix4.identity()
    ..translateByDouble(tx, ty, 0.0, 1.0)
    ..scaleByDouble(scale, scale, 1.0, 1.0);
}

/// Maps the visible `[0..viewportSize, 0..viewportSize]` region of an
/// [InteractiveViewer] back into source-image pixel coordinates.
///
/// Uses the actual 2D X/Y scale components from [matrix] rather than
/// `Matrix4.getMaxScaleOnAxis()`, which includes the unused Z axis (`1.0`) and
/// would break whenever the image is scaled down (`scale < 1.0`).
Rect cropRectFromViewerMatrix(Matrix4 matrix, double viewportSize) {
  final s = matrix.storage;
  final scaleX = math.sqrt(s[0] * s[0] + s[1] * s[1]);
  final scaleY = math.sqrt(s[4] * s[4] + s[5] * s[5]);
  final tx = s[12];
  final ty = s[13];
  if (scaleX <= 0 || scaleY <= 0) {
    return Rect.fromLTWH(0, 0, viewportSize, viewportSize);
  }
  return Rect.fromLTRB(
    (0.0 - tx) / scaleX,
    (0.0 - ty) / scaleY,
    (viewportSize - tx) / scaleX,
    (viewportSize - ty) / scaleY,
  );
}

/// Opens a clean interactive QR auto-crop & pinch-to-adjust dialog.
///
/// Automatically snaps to the detected QR square inside full e-wallet cards
/// (such as Maya, GCash, GoTyme, SeaBank, or bank QR exports), lets the user
/// pinch/drag to fine-tune or switch to the full image, downscales to a
/// compact storage resolution, and optionally re-encodes to JPEG via
/// [onCompressQrBytes] when smaller than PNG. Returns `null` if cancelled.
Future<PickedQrImage?> showQrCropDialog(
  BuildContext context, {
  required PickedQrImage rawPicked,
  required String walletName,
  Future<String?> Function(Uint8List pngBytes)? onDecodeQrBytes,
  Future<Uint8List?> Function(Uint8List pngBytes)? onCompressQrBytes,
}) {
  return showDialog<PickedQrImage>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _QrCropDialog(
      rawPicked: rawPicked,
      walletName: walletName,
      onDecodeQrBytes: onDecodeQrBytes,
      onCompressQrBytes: onCompressQrBytes,
    ),
  );
}

class _QrCropDialog extends StatefulWidget {
  final PickedQrImage rawPicked;
  final String walletName;
  final Future<String?> Function(Uint8List pngBytes)? onDecodeQrBytes;
  final Future<Uint8List?> Function(Uint8List pngBytes)? onCompressQrBytes;

  const _QrCropDialog({
    required this.rawPicked,
    required this.walletName,
    this.onDecodeQrBytes,
    this.onCompressQrBytes,
  });

  @override
  State<_QrCropDialog> createState() => _QrCropDialogState();
}

class _QrCropDialogState extends State<_QrCropDialog> {
  static const double _viewportSize = 276.0;

  final TransformationController _transformCtrl = TransformationController();
  ui.Image? _image;
  DetectedQrBounds? _detected;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadAndDetect();
  }

  @override
  void dispose() {
    _transformCtrl.dispose();
    _image?.dispose();
    super.dispose();
  }

  Future<void> _loadAndDetect() async {
    try {
      final rawBytes = base64Decode(widget.rawPicked.base64Data);
      final result = await decodeAndDetectQrImage(rawBytes);
      if (!mounted) {
        result.image.dispose();
        return;
      }
      setState(() {
        _image = result.image;
        _detected = result.detected;
        _loading = false;
      });
      if (result.detected != null) {
        _applyCropRect(result.detected!.cropRect);
      } else {
        _applyFullImage();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not decode image: $e';
      });
    }
  }

  void _applyCropRect(Rect rect) {
    _transformCtrl.value = viewerMatrixForCropRect(rect, _viewportSize);
  }

  void _applyFullImage() {
    final img = _image;
    if (img == null) return;
    final maxDim = math.max(img.width, img.height).toDouble();
    final left = (img.width - maxDim) / 2.0;
    final top = (img.height - maxDim) / 2.0;
    _applyCropRect(Rect.fromLTWH(left, top, maxDim, maxDim));
  }

  Rect _currentCropRect() {
    return cropRectFromViewerMatrix(_transformCtrl.value, _viewportSize);
  }

  Future<void> _saveCropped() async {
    final img = _image;
    if (img == null) return;
    setState(() => _saving = true);
    try {
      final cropRect = _currentCropRect();
      final cropSide = math.max(cropRect.width, cropRect.height);
      final storageSize = (cropSide.isFinite && cropSide > 0)
          ? cropSide.round().clamp(240, 440)
          : 440;

      String? decodedPayload = widget.rawPicked.decodedPayload;
      final needsDecode = (decodedPayload == null ||
              EmvQrPayload.tryParse(decodedPayload) == null) &&
          widget.onDecodeQrBytes != null;

      Uint8List? storagePngBytes;
      if (needsDecode) {
        final decodeSize = (cropSide.isFinite && cropSide > 0)
            ? cropSide.round().clamp(320, 560)
            : 560;
        final decodePngBytes = await renderCroppedQrPng(
          img,
          cropRect,
          outputSize: decodeSize,
        );
        final fromCropped = await widget.onDecodeQrBytes!(decodePngBytes);
        if (fromCropped != null && fromCropped.trim().isNotEmpty) {
          decodedPayload = fromCropped.trim();
        }
        if (decodeSize <= storageSize) {
          storagePngBytes = decodePngBytes;
        }
      }

      storagePngBytes ??= await renderCroppedQrPng(
        img,
        cropRect,
        outputSize: storageSize,
      );

      Uint8List finalBytes = storagePngBytes;
      String finalMimeType = 'image/png';
      if (widget.onCompressQrBytes != null) {
        try {
          final compressed = await widget.onCompressQrBytes!(storagePngBytes);
          if (compressed != null &&
              compressed.isNotEmpty &&
              compressed.length < storagePngBytes.length) {
            finalBytes = compressed;
            finalMimeType = 'image/jpeg';
          }
        } catch (_) {
          // Keep the downscaled PNG if native re-encoding is unavailable.
        }
      }

      if (!mounted) return;
      Navigator.of(context).pop(
        PickedQrImage(
          base64Data: base64Encode(finalBytes),
          mimeType: finalMimeType,
          byteLength: finalBytes.length,
          decodedPayload: decodedPayload,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Could not crop QR: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final img = _image;
    final imgMax =
        img == null ? 1000.0 : math.max(img.width, img.height).toDouble();
    final minScale = (_viewportSize / imgMax) * 0.45;
    final maxScale = math.max(3.5, _viewportSize / 72.0);

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Crop QR Code',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          widget.walletName,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: _saving ? null : () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (_error != null) ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _error!,
                    style: TextStyle(
                      color: theme.colorScheme.onErrorContainer,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (_loading)
                const SizedBox(
                  height: _viewportSize,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 12),
                        Text('Detecting QR code...'),
                      ],
                    ),
                  ),
                )
              else if (img != null) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: (_detected != null
                            ? const Color(0xFF10B981)
                            : const Color(0xFFF59E0B))
                        .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _detected != null
                            ? Icons.auto_awesome_rounded
                            : Icons.crop_free_rounded,
                        size: 16,
                        color: _detected != null
                            ? const Color(0xFF059669)
                            : const Color(0xFFD97706),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          () {
                            final hasEmv = EmvQrPayload.tryParse(
                                  widget.rawPicked.decodedPayload,
                                ) !=
                                null;
                            if (_detected != null && hasEmv) {
                              return 'QR Ph auto-cropped · Supports pre-filled amount!';
                            }
                            if (_detected != null) {
                              return 'QR auto-cropped! Pinch or drag to fine-tune.';
                            }
                            if (hasEmv) {
                              return 'QR Ph detected · Pinch & drag to frame.';
                            }
                            return 'Pinch & drag to frame the QR code.';
                          }(),
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: _detected != null
                                ? const Color(0xFF059669)
                                : const Color(0xFFD97706),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Center(
                  child: Container(
                    width: _viewportSize,
                    height: _viewportSize,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: theme.colorScheme.primary.withValues(alpha: 0.5),
                        width: 2,
                      ),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x1F000000),
                          blurRadius: 14,
                          offset: Offset(0, 6),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          InteractiveViewer(
                            transformationController: _transformCtrl,
                            constrained: false,
                            minScale: minScale,
                            maxScale: maxScale,
                            boundaryMargin: EdgeInsets.all(imgMax),
                            child: SizedBox(
                              width: img.width.toDouble(),
                              height: img.height.toDouble(),
                              child: RawImage(
                                image: img,
                                fit: BoxFit.fill,
                                filterQuality: FilterQuality.medium,
                              ),
                            ),
                          ),
                          IgnorePointer(
                            child: CustomPaint(
                              painter: _CropCornerPainter(
                                color: theme.colorScheme.primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    if (_detected != null)
                      ActionChip(
                        avatar: const Icon(
                          Icons.qr_code_scanner_rounded,
                          size: 16,
                        ),
                        label: const Text('Auto-Fit QR'),
                        onPressed: _saving
                            ? null
                            : () => _applyCropRect(_detected!.cropRect),
                      ),
                    ActionChip(
                      avatar: const Icon(Icons.fit_screen_rounded, size: 16),
                      label: const Text('Full Image'),
                      onPressed: _saving ? null : _applyFullImage,
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _saving ? null : () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      onPressed: (_loading || _saving || img == null)
                          ? null
                          : _saveCropped,
                      icon: _saving
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.check_rounded, size: 18),
                      label: Text(_saving ? 'Saving...' : 'Use This QR'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CropCornerPainter extends CustomPainter {
  final Color color;
  const _CropCornerPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: 0.72)
      ..strokeWidth = 3.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    const inset = 12.0;
    const len = 22.0;

    // Top-left
    canvas.drawPath(
      Path()
        ..moveTo(inset, inset + len)
        ..lineTo(inset, inset)
        ..lineTo(inset + len, inset),
      paint,
    );
    // Top-right
    canvas.drawPath(
      Path()
        ..moveTo(size.width - inset - len, inset)
        ..lineTo(size.width - inset, inset)
        ..lineTo(size.width - inset, inset + len),
      paint,
    );
    // Bottom-left
    canvas.drawPath(
      Path()
        ..moveTo(inset, size.height - inset - len)
        ..lineTo(inset, size.height - inset)
        ..lineTo(inset + len, size.height - inset),
      paint,
    );
    // Bottom-right
    canvas.drawPath(
      Path()
        ..moveTo(size.width - inset - len, size.height - inset)
        ..lineTo(size.width - inset, size.height - inset)
        ..lineTo(size.width - inset, size.height - inset - len),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _CropCornerPainter oldDelegate) =>
      oldDelegate.color != color;
}
