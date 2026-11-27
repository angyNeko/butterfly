import 'dart:io';
import 'package:flutter/material.dart';

class ReceiptImagePreview extends StatefulWidget {
  final String imagePath;
  final String storeName;

  const ReceiptImagePreview({
    super.key,
    required this.imagePath,
    required this.storeName,
  });

  @override
  State<ReceiptImagePreview> createState() => _ReceiptImagePreviewState();
}

class _ReceiptImagePreviewState extends State<ReceiptImagePreview> {
  bool _showImage = true;

  void _openFullscreen() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
            title: Text(widget.storeName),
          ),
          body: InteractiveViewer(
            minScale: 0.5,
            maxScale: 4.0,
            child: Center(
              child: Image.file(
                File(widget.imagePath),
                fit: BoxFit.contain,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedCrossFade(
      firstChild: Card(
        clipBehavior: Clip.antiAlias,
        margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: InkWell(
          onTap: _openFullscreen,
          child: Stack(
            children: [
              Container(
                height: 160,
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
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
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
                      const Text(
                        'Tap to view receipt image',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        icon: const Icon(Icons.expand_less, color: Colors.white, size: 20),
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Hide preview',
                        onPressed: () => setState(() => _showImage = false),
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
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: OutlinedButton.icon(
          onPressed: () => setState(() => _showImage = true),
          icon: const Icon(Icons.receipt_outlined, size: 18),
          label: const Text('Show Receipt Image'),
        ),
      ),
      crossFadeState: _showImage ? CrossFadeState.showFirst : CrossFadeState.showSecond,
      duration: const Duration(milliseconds: 200),
    );
  }
}
