// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:butterfly_core/core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:qr/qr.dart';

import 'avatar_colors.dart';

final Map<String, MemoryImage> _qrImageCache = <String, MemoryImage>{};
const int _maxQrImageCacheEntries = 32;

/// Decodes a base64-encoded QR image into a stable, cached [MemoryImage].
///
/// Reusing the same [MemoryImage] (and underlying [Uint8List]) instance across
/// widget rebuilds prevents Flutter's [ImageCache] from treating every rebuild
/// as a cache miss (which would otherwise clear the image and collapse it to
/// 0x0 during [RepaintBoundary] PNG capture).
MemoryImage? decodedQrMemoryImage(String? rawBase64) {
  if (rawBase64 == null || rawBase64.isEmpty) return null;
  final cached = _qrImageCache.remove(rawBase64);
  if (cached != null) {
    _qrImageCache[rawBase64] = cached;
    return cached;
  }
  try {
    final bytes = base64Decode(rawBase64);
    if (bytes.isEmpty) return null;
    final image = MemoryImage(bytes);
    if (_qrImageCache.length >= _maxQrImageCacheEntries) {
      _qrImageCache.remove(_qrImageCache.keys.first);
    }
    _qrImageCache[rawBase64] = image;
    return image;
  } catch (_) {
    return null;
  }
}

/// Resolves the initial receiving wallet for sharing a collection receipt with
/// [person]:
/// 1. [person.defaultCollectionAccountUuid] if still present in [wallets]
/// 2. First wallet with an uploaded QR image
/// 3. First available receiving wallet (or `null` if none exist)
LedgerAccount? resolveInitialCollectionWallet(
  Person person,
  List<LedgerAccount> wallets,
) {
  final preferredId = person.defaultCollectionAccountUuid;
  if (preferredId != null) {
    for (final w in wallets) {
      if (w.uuid == preferredId) return w;
    }
  }
  for (final w in wallets) {
    if (w.hasQrImage) return w;
  }
  return wallets.isEmpty ? null : wallets.first;
}

/// Captures a [RepaintBoundary] identified by [boundaryKey] into crisp PNG
/// bytes suitable for sharing via Android's share sheet or browser download.
Future<Uint8List> captureBoundaryToPng(
  GlobalKey boundaryKey, {
  double pixelRatio = 3.0,
}) async {
  final renderObject = boundaryKey.currentContext?.findRenderObject();
  if (renderObject is! RenderRepaintBoundary) {
    throw StateError('Receipt preview is not ready to capture yet.');
  }
  final image = await renderObject.toImage(pixelRatio: pixelRatio);
  try {
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) {
      throw StateError('Failed to encode receipt image to PNG.');
    }
    return byteData.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}

/// Single line item displayed on a [CollectionReceiptCard].
class CollectionReceiptLine {
  final String title;
  final String? subtitle;
  final String date;

  /// Signed amount in minor units: positive = friend owes you, negative = offset
  /// (you owe friend).
  final int signedAmountMinor;

  const CollectionReceiptLine({
    required this.title,
    this.subtitle,
    required this.date,
    required this.signedAmountMinor,
  });

  factory CollectionReceiptLine.fromOpenPosting(
    OpenReceivablePosting posting,
    CurrencySpec spec,
  ) {
    final merchant = posting.merchantName?.trim();
    final memo = posting.memo?.trim();
    final hasMerchant = merchant != null && merchant.isNotEmpty;
    final hasMemo = memo != null && memo.isNotEmpty;

    final title = hasMerchant
        ? merchant
        : hasMemo
            ? memo
            : (posting.isReceivable ? 'Shared Split' : 'Offset Credit');

    final subParts = <String>[];
    if (hasMerchant && hasMemo && memo.toLowerCase() != merchant.toLowerCase()) {
      subParts.add(memo);
    }
    if (posting.reconciledMinor > 0) {
      final paidStr = Money(posting.reconciledMinor, spec.code).format(spec);
      final origStr = Money(posting.originalMinor, spec.code).format(spec);
      subParts.add('Paid $paidStr of $origStr');
    }
    if (!posting.isReceivable) {
      subParts.add('Offset (I owe)');
    }

    return CollectionReceiptLine(
      title: title,
      subtitle: subParts.isEmpty ? null : subParts.join(' · '),
      date: posting.entryDate,
      signedAmountMinor:
          posting.isReceivable ? posting.remainingMinor : -posting.remainingMinor,
    );
  }
}

/// E-wallet style shareable Collection Receipt card featuring itemized splits,
/// net amount due, and an optional receiving wallet QR code + account details.
///
/// Always uses an explicit high-contrast light receipt surface over a subtle
/// branded gradient frame so the exported PNG (and QR quiet zone) stays crisp
/// and scannable in both light and dark chat apps.
class CollectionReceiptCard extends StatelessWidget {
  final String personName;
  final List<CollectionReceiptLine> lines;
  final int totalDueMinor;
  final CurrencySpec currencySpec;
  final String dateLabel;
  final LedgerAccount? receivingWallet;
  final String? receivingProviderName;

  /// Optional lazily loaded base64 QR image for [receivingWallet] from
  /// `account_qr_images`, rendered when [dynamicQrPayload] is absent.
  final String? qrImageBase64;
  final String? customNote;
  final String appName;

  /// Optional dynamic EMVCo / QR Ph payload (e.g. with Tag 54 pre-filled
  /// amount). When provided, renders a crisp synchronous vector QR instead of
  /// the static uploaded image.
  final String? dynamicQrPayload;

  /// Whether [dynamicQrPayload] includes a pre-filled payment amount.
  final bool amountPrefilledInQr;

  const CollectionReceiptCard({
    super.key,
    required this.personName,
    required this.lines,
    required this.totalDueMinor,
    required this.currencySpec,
    required this.dateLabel,
    this.receivingWallet,
    this.receivingProviderName,
    this.qrImageBase64,
    this.customNote,
    this.appName = 'Red Cracker',
    this.dynamicQrPayload,
    this.amountPrefilledInQr = false,
  });

  String _formatAmount(int minor, {bool showSign = false}) =>
      Money(minor, currencySpec.code).format(currencySpec, showSign: showSign);

  @override
  Widget build(BuildContext context) {
    final accent = colorFromHex(
      receivingWallet?.colorHex,
      fallback: const Color(0xFF10B981),
    );
    final qrImage = decodedQrMemoryImage(qrImageBase64);
    final dynamicPayload = dynamicQrPayload?.trim();
    final hasDynamicQr = dynamicPayload != null && dynamicPayload.isNotEmpty;
    final hasAnyQr = hasDynamicQr || qrImage != null;
    final walletName = receivingWallet?.name;
    final providerName = receivingProviderName?.trim();
    final showProviderSub = providerName != null &&
        providerName.isNotEmpty &&
        walletName != null &&
        providerName.toLowerCase() != walletName.toLowerCase();
    final acctName = receivingWallet?.qrAccountName?.trim();
    final acctNumber = receivingWallet?.qrAccountNumber?.trim();
    final note = customNote?.trim();

    const inkDark = Color(0xFF0F172A);
    const inkMuted = Color(0xFF64748B);
    const inkSoft = Color(0xFF94A3B8);
    const ticketBg = Color(0xFFFFFFFF);
    const chipBg = Color(0xFFF1F5F9);

    return Container(
      width: 360,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(accent, const Color(0xFF0F172A), 0.15)!,
            Color.lerp(accent, const Color(0xFF1E293B), 0.48)!,
          ],
        ),
        borderRadius: BorderRadius.circular(28),
      ),
      child: Material(
        color: ticketBg,
        borderRadius: BorderRadius.circular(22),
        elevation: 6,
        shadowColor: const Color(0x33000000),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header Band
            Container(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.08),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(22),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          color: accent,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(
                          Icons.receipt_long_rounded,
                          color: Colors.white,
                          size: 15,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'COLLECTION RECEIPT',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.1,
                            color: Color.lerp(accent, inkDark, 0.25),
                          ),
                        ),
                      ),
                      Text(
                        dateLabel,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: inkMuted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: accent.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Text(
                        'For $personName',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: inkDark,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      _formatAmount(totalDueMinor > 0 ? totalDueMinor : 0),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -1.0,
                        color: inkDark,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    lines.length == 1
                        ? 'Total Amount Due · 1 item'
                        : 'Total Amount Due · ${lines.length} items',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: inkMuted,
                    ),
                  ),
                ],
              ),
            ),

            // Perforated divider
            _TicketDivider(
              notchColor: Color.lerp(accent, const Color(0xFF1E293B), 0.30)!,
            ),

            // Itemized Breakdown
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'BREAKDOWN',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.0,
                      color: inkSoft,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (lines.isEmpty)
                    const Text(
                      'Balance summary',
                      style: TextStyle(fontSize: 13, color: inkMuted),
                    )
                  else
                    for (var i = 0; i < lines.length; i++) ...[
                      if (i > 0)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 7),
                          child: Divider(
                            height: 1,
                            color: Color(0xFFF1F5F9),
                          ),
                        ),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  lines[i].title,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: inkDark,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  [
                                    lines[i].date,
                                    if (lines[i].subtitle != null)
                                      lines[i].subtitle!,
                                  ].join(' · '),
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: inkMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            lines[i].signedAmountMinor < 0
                                ? '-${_formatAmount(-lines[i].signedAmountMinor)}'
                                : _formatAmount(lines[i].signedAmountMinor),
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: lines[i].signedAmountMinor < 0
                                  ? const Color(0xFF10B981)
                                  : inkDark,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: chipBg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Total Due',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: inkDark,
                            ),
                          ),
                        ),
                        Text(
                          _formatAmount(totalDueMinor > 0 ? totalDueMinor : 0),
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                            color: Color.lerp(accent, inkDark, 0.15),
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Receiving Wallet & QR Section
            if (receivingWallet != null) ...[
              _TicketDivider(
                notchColor: Color.lerp(accent, const Color(0xFF1E293B), 0.36)!,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(
                            hasAnyQr
                                ? Icons.qr_code_scanner_rounded
                                : Icons.account_balance_wallet_rounded,
                            size: 14,
                            color: accent,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'Send to ${walletName!}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: inkDark,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (showProviderSub) ...[
                      const SizedBox(height: 2),
                      Text(
                        providerName,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: inkMuted,
                        ),
                      ),
                    ],
                    if (hasAnyQr) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: const Color(0xFFE2E8F0),
                            width: 1.5,
                          ),
                        ),
                        child: hasDynamicQr
                            ? EmvQrVectorView(
                                data: dynamicPayload,
                                size: 204,
                              )
                            : ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minWidth: 180,
                                  minHeight: 180,
                                  maxWidth: 220,
                                  maxHeight: 260,
                                ),
                                child: Image(
                                  image: qrImage!,
                                  fit: BoxFit.contain,
                                  gaplessPlayback: true,
                                  filterQuality: FilterQuality.high,
                                ),
                              ),
                      ),
                      const SizedBox(height: 8),
                      if (hasDynamicQr && amountPrefilledInQr) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981)
                                .withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            'Amount pre-filled (${_formatAmount(totalDueMinor > 0 ? totalDueMinor : 0)})',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF047857),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                      ],
                      const Text(
                        'Scan QR with your banking or e-wallet app',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: inkMuted,
                        ),
                      ),
                    ],
                    if ((acctName != null && acctName.isNotEmpty) ||
                        (acctNumber != null && acctNumber.isNotEmpty)) ...[
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: chipBg,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          children: [
                            if (acctName != null && acctName.isNotEmpty)
                              Text(
                                acctName,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: inkDark,
                                ),
                              ),
                            if (acctNumber != null && acctNumber.isNotEmpty)
                              Text(
                                acctNumber,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: inkMuted,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],

            if (note != null && note.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Text(
                    note,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12,
                      fontStyle: FontStyle.italic,
                      color: inkMuted,
                    ),
                  ),
                ),
              ),
            ],

            // Footer
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 2, 20, 16),
              child: Text(
                'Shared via $appName',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: inkSoft,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TicketDivider extends StatelessWidget {
  final Color notchColor;
  const _TicketDivider({required this.notchColor});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 20,
      child: CustomPaint(
        painter: _TicketDividerPainter(notchColor: notchColor),
      ),
    );
  }
}

class _TicketDividerPainter extends CustomPainter {
  final Color notchColor;
  const _TicketDividerPainter({required this.notchColor});

  @override
  void paint(Canvas canvas, Size size) {
    final midY = size.height / 2;
    const notchRadius = 9.0;

    final notchPaint = Paint()..color = notchColor;
    canvas.drawCircle(Offset(0, midY), notchRadius, notchPaint);
    canvas.drawCircle(Offset(size.width, midY), notchRadius, notchPaint);

    final dashPaint = Paint()
      ..color = const Color(0xFFCBD5E1)
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;

    const dashWidth = 6.0;
    const dashSpace = 5.0;
    var x = notchRadius + 8;
    final endX = size.width - notchRadius - 8;
    while (x < endX) {
      final nextX = (x + dashWidth).clamp(x, endX);
      canvas.drawLine(Offset(x, midY), Offset(nextX, midY), dashPaint);
      x += dashWidth + dashSpace;
    }
  }

  @override
  bool shouldRepaint(covariant _TicketDividerPainter oldDelegate) =>
      oldDelegate.notchColor != notchColor;
}

/// Crisp, synchronous vector QR renderer for dynamic EMVCo / QR Ph payloads
/// (e.g. with pre-filled Tag 54 payment amount). Paints directly onto Canvas
/// so 3x PNG receipt captures are razor-sharp with zero image-cache delay.
class EmvQrVectorView extends StatelessWidget {
  final String data;
  final double size;

  const EmvQrVectorView({
    super.key,
    required this.data,
    this.size = 204,
  });

  @override
  Widget build(BuildContext context) {
    final qrCode = QrCode.fromData(
      data: data,
      errorCorrectLevel: QrErrorCorrectLevel.M,
    );
    final qrImage = QrImage(qrCode);

    return Semantics(
      label: 'Payment QR code',
      image: true,
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _EmvQrVectorPainter(qrImage, data),
        ),
      ),
    );
  }
}

class _EmvQrVectorPainter extends CustomPainter {
  final QrImage qrImage;
  final String data;
  const _EmvQrVectorPainter(this.qrImage, this.data);

  @override
  void paint(Canvas canvas, Size size) {
    final count = qrImage.moduleCount;
    if (count <= 0) return;

    // Include a 2-module inner white quiet zone on top of the outer card
    // padding so every banking & e-wallet scanner locks on immediately.
    const quietModules = 2;
    final totalModules = count + quietModules * 2;
    final moduleSize = size.width / totalModules;
    final offset = quietModules * moduleSize;

    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, size.height),
      Paint()..color = const Color(0xFFFFFFFF),
    );

    final darkPaint = Paint()
      ..color = const Color(0xFF0F172A)
      ..style = PaintingStyle.fill;

    for (var y = 0; y < count; y++) {
      for (var x = 0; x < count; x++) {
        if (qrImage.isDark(y, x)) {
          canvas.drawRect(
            Rect.fromLTWH(
              offset + x * moduleSize,
              offset + y * moduleSize,
              moduleSize + 0.25,
              moduleSize + 0.25,
            ),
            darkPaint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _EmvQrVectorPainter oldDelegate) =>
      oldDelegate.data != data;
}

