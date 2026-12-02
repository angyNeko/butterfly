// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter/material.dart';

class ReceiptImagePreview extends StatefulWidget {
  final String imagePath;
  final String storeName;

  /// Optional controlled expansion state so parent views (e.g. inside a
  /// `CustomScrollView` sliver or across data reloads) preserve the user's
  /// hide/show choice.
  final bool? isExpanded;
  final ValueChanged<bool>? onExpandedChanged;

  const ReceiptImagePreview({
    super.key,
    required this.imagePath,
    required this.storeName,
    this.isExpanded,
    this.onExpandedChanged,
  });

  static void openFullscreen(
    BuildContext context, {
    required String imagePath,
    required String storeName,
  }) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
            title: Text(storeName),
          ),
          body: InteractiveViewer(
            minScale: 0.5,
            maxScale: 4.0,
            child: Center(
              child: Image.file(File(imagePath), fit: BoxFit.contain),
            ),
          ),
        ),
      ),
    );
  }

  @override
  State<ReceiptImagePreview> createState() => _ReceiptImagePreviewState();
}

class _ReceiptImagePreviewState extends State<ReceiptImagePreview> {
  bool _internalShowImage = true;

  bool get _showImage => widget.isExpanded ?? _internalShowImage;

  void _setShowImage(bool value) {
    if (widget.onExpandedChanged != null) {
      widget.onExpandedChanged!(value);
    } else {
      setState(() => _internalShowImage = value);
    }
  }

  void _openFullscreen() {
    ReceiptImagePreview.openFullscreen(
      context,
      imagePath: widget.imagePath,
      storeName: widget.storeName,
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedCrossFade(
      firstChild: Card(
        clipBehavior: Clip.antiAlias,
        margin: const EdgeInsets.fromLTRB(16, 8, 16, 6),
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: InkWell(
          onTap: _openFullscreen,
          child: Stack(
            children: [
              Container(
                height: 152,
                width: double.infinity,
                color: Colors.black12,
                child: Image.file(
                  File(widget.imagePath),
                  fit: BoxFit.cover,
                  alignment: Alignment.topCenter,
                  errorBuilder: (context, error, stackTrace) => const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.broken_image, size: 36),
                        SizedBox(height: 6),
                        Text('Image not available'),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [
                        Colors.black.withValues(alpha: 0.8),
                        Colors.transparent,
                      ],
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.zoom_in, color: Colors.white, size: 18),
                      const SizedBox(width: 6),
                      const Expanded(
                        child: Text(
                          'Tap to view receipt image',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.expand_less,
                          color: Colors.white,
                          size: 20,
                        ),
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Hide preview',
                        onPressed: () => _setShowImage(false),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      secondChild: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
        child: Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
              ),
              onPressed: () => _setShowImage(true),
              icon: const Icon(Icons.receipt_outlined, size: 16),
              label: const Text('Show Receipt Image'),
            ),
            TextButton.icon(
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              onPressed: _openFullscreen,
              icon: const Icon(Icons.zoom_in, size: 16),
              label: const Text('Full Screen'),
            ),
          ],
        ),
      ),
      crossFadeState: _showImage
          ? CrossFadeState.showFirst
          : CrossFadeState.showSecond,
      duration: const Duration(milliseconds: 200),
    );
  }
}
