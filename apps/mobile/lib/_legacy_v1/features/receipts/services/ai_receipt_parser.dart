// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:uuid/uuid.dart';

import '../../categories/models/category_model.dart';
import '../models/item_model.dart';

class ParsedReceiptData {
  final String? storeName;
  final DateTime? receiptDate;
  final String? currency;
  final String? categoryId;
  final String? receiptNumber;
  final String? modelUsed;
  final List<Item> items;
  ParsedReceiptData({
    this.storeName,
    this.receiptDate,
    this.currency,
    this.categoryId,
    this.receiptNumber,
    this.modelUsed,
    required this.items,
  });
}

class AiReceiptParser {
  /// Progressive 3-attempt model escalation for receipt parsing:
  /// 1. Initial prompt: fast/high-quota Flash-Lite
  /// 2. Retry 1: higher-tier Flash model
  /// 3. Retry 2: Gemini 4 Hydrogen
  static const List<String> receiptModels = [
    'gemini-3.5-flash-lite',
    'gemini-3.8-flash',
    'gemini-4-hydrogen',
  ];

  static String displayNameForModel(String modelId) {
    switch (modelId) {
      case 'gemini-3.5-flash-lite':
        return 'Gemini 3.5 Flash-Lite';
      case 'gemini-3.8-flash':
        return 'Gemini 3.8 Flash';
      case 'gemini-4-hydrogen':
        return 'Gemini 4 Hydrogen';
      default:
        return modelId;
    }
  }

  static bool _isNonRetryableApiKeyError(Object error) {
    final msg = error.toString().toLowerCase();
    return msg.contains('api_key_invalid') ||
        msg.contains('api key not valid') ||
        msg.contains('invalid api key') ||
        msg.contains('gemini api key is empty');
  }

  // Pass the image File directly along with the user's API key.
  // Tries up to 3 attempts escalating through [receiptModels].
  static Future<ParsedReceiptData?> parseReceipt(
    File imageFile,
    String apiKey, {
    void Function(int attempt, int totalAttempts, String modelId)? onAttempt,
    Duration retryDelay = const Duration(milliseconds: 800),
    @visibleForTesting
    Future<String?> Function(String modelId, List<Content> contents)?
    generateContentOverride,
  }) async {
    final cleanKey = apiKey.trim();
    if (cleanKey.isEmpty) {
      throw Exception('Gemini API key is empty.');
    }

    final prompt = TextPart('''
You read restaurant and store receipts for a bill-splitting app. Every line you return becomes
something a person can be charged for, so return exactly what was paid for — nothing more, nothing less.

Return the store name, the receipt date, the currency, the total amount paid, and the chargeable items.

ITEMS
1. A chargeable item is a line with its own price.
2. BUNDLES / SET MEALS: lines printed under a priced item without their own price (often indented,
   often prefixed with a quantity like "1 MC PEPSI GL") are components of that item. Do NOT list them
   as items. Put their names, in order, in the parent item's "components" array instead.
   A component that has its own extra price (e.g. "+ Upsize 25.00") IS a separate chargeable item.
3. Never return an item whose price is 0.
4. QUANTITY: every item must have "itemQty": 1. If a line has a quantity above 1 (e.g. "2 Latte 240.00"
   or "Spam + Egg (2) P258.00"), return one entry per unit, each with the unit price
   (line price ÷ quantity), e.g. two entries of {"itemName": "Latte", "itemPrice": 120.00}.
5. FEES the customer paid — service charge, delivery fee, packaging/bag fee, tip, corkage — are
   chargeable items. Return each as its own item with its receipt label, e.g. "Service Charge".
6. DISCOUNTS (senior/PWD, promo, voucher, coupon) are items with a NEGATIVE price, named as printed.
7. TAX: if prices already include VAT (prices marked "V", or a "VATable Sales / VAT Amount" breakdown
   below the total), do NOT add VAT as an item. Only add tax as an item when it is charged on top of
   the item prices (i.e. total = subtotal + tax).
8. Never return subtotals, totals, change, payment lines (cash, card, e-wallet), item counts,
   or VAT breakdown lines as items.
9. Keep item names as printed (fix obvious OCR noise only).

SELF-CHECK
"totalDue" is the final amount the customer paid (TOTAL DUE / Amount Due / Grand Total). The sum of all
itemPrice values must equal totalDue. If it doesn't, re-read the receipt and fix the items before
answering (a missed fee, discount, or quantity is the usual cause).

CURRENCY: the ISO code if identifiable (e.g. "PHP" for ₱/P/PHP, "USD", "EUR"), otherwise the symbol.
DATE: the transaction date as MM/DD/YYYY.
RECEIPT NUMBER: the printed Official Receipt (OR#), Sales Invoice (SI#), Invoice #, Check #, or Transaction # if visible (NOT TIN or MIN). Null if not printed.
CATEGORY: best matching category slug from ["food_dining", "groceries", "coffee_snacks", "transport", "shopping", "bills_utilities", "entertainment", "health", "other"].

Respond ONLY with JSON in exactly this structure:
{
  "storeName": "Store Name",
  "receiptDate": "MM/DD/YYYY",
  "receiptNumber": "SI-0012345",
  "currency": "PHP",
  "category": "food_dining",
  "totalDue": 1425.60,
  "items": [
    {"itemName": "Set Meal A", "itemPrice": 299.00, "itemQty": 1, "components": ["Plain Rice", "Iced Tea"]},
    {"itemName": "Service Charge", "itemPrice": 29.90, "itemQty": 1, "components": []}
  ]
}
''');

    // Convert image to bytes once across retries
    final imageBytes = await imageFile.readAsBytes();
    String mimeType = 'image/jpeg';
    if (imageBytes.length >= 8 &&
        imageBytes[0] == 0x89 &&
        imageBytes[1] == 0x50 &&
        imageBytes[2] == 0x4E &&
        imageBytes[3] == 0x47) {
      mimeType = 'image/png';
    } else if (imageBytes.length >= 12 &&
        imageBytes[0] == 0x52 &&
        imageBytes[1] == 0x49 &&
        imageBytes[2] == 0x46 &&
        imageBytes[3] == 0x46 &&
        imageBytes[8] == 0x57 &&
        imageBytes[9] == 0x45 &&
        imageBytes[10] == 0x42 &&
        imageBytes[11] == 0x50) {
      mimeType = 'image/webp';
    }

    final contents = [
      Content.multi([prompt, DataPart(mimeType, imageBytes)]),
    ];

    Object? lastError;
    for (var i = 0; i < receiptModels.length; i++) {
      final modelId = receiptModels[i];
      onAttempt?.call(i + 1, receiptModels.length, modelId);

      try {
        final String? responseText;
        if (generateContentOverride != null) {
          responseText = await generateContentOverride(modelId, contents);
        } else {
          final model = GenerativeModel(
            model: modelId,
            apiKey: cleanKey,
            generationConfig: GenerationConfig(
              responseMimeType: 'application/json',
            ),
          );
          final response = await model.generateContent(contents);
          responseText = response.text;
        }

        if (responseText == null || responseText.trim().isEmpty) {
          throw Exception('Gemini ($modelId) returned an empty response.');
        }

        if (kDebugMode) {
          debugPrint('Gemini receipt response ($modelId): $responseText');
        }

        return parseJsonResponse(responseText, modelUsed: modelId);
      } catch (e) {
        lastError = e;
        if (kDebugMode) {
          debugPrint(
            'Gemini receipt attempt ${i + 1}/${receiptModels.length} '
            '($modelId) failed: $e',
          );
        }
        if (_isNonRetryableApiKeyError(e)) {
          rethrow;
        }
        if (i < receiptModels.length - 1 && retryDelay > Duration.zero) {
          await Future<void>.delayed(retryDelay);
        }
      }
    }

    final cleanError =
        lastError?.toString().replaceFirst('Exception: ', '') ??
        'Unknown Gemini error';
    throw Exception(
      'Failed after ${receiptModels.length} attempts: $cleanError',
    );
  }

  /// Parses the JSON payload returned by Gemini into [ParsedReceiptData].
  @visibleForTesting
  static ParsedReceiptData parseJsonResponse(
    String responseText, {
    String? modelUsed,
  }) {
    final firstBrace = responseText.indexOf('{');
    final lastBrace = responseText.lastIndexOf('}');
    if (firstBrace == -1 || lastBrace == -1) {
      throw Exception('Could not parse JSON from Gemini response.');
    }

    final jsonString = responseText.substring(firstBrace, lastBrace + 1);
    final decoded = jsonDecode(jsonString) as Map<String, dynamic>;

    String? detectedCurrency = decoded['currency']?.toString().trim();
    if (detectedCurrency != null && detectedCurrency.isNotEmpty) {
      if (detectedCurrency.toUpperCase() == 'P' ||
          detectedCurrency.toUpperCase() == 'PHP') {
        detectedCurrency = '₱';
      } else if (detectedCurrency.toUpperCase() == 'USD') {
        detectedCurrency = '\$';
      } else if (detectedCurrency.toUpperCase() == 'EUR') {
        detectedCurrency = '€';
      }
    } else {
      detectedCurrency = null;
    }

    final parsedDate = parseReceiptDate(decoded['receiptDate']?.toString());

    final List<Item> parsedItems = [];
    if (decoded['items'] is List) {
      for (var i in (decoded['items'] as List)) {
        if (i is Map) {
          final baseName = i['itemName']?.toString().trim() ?? 'Unknown Item';
          final rawPrice =
              double.tryParse(i['itemPrice']?.toString() ?? '') ?? 0.0;

          // Bundle components belong to the parent item (shown as a second line so
          // two similar set meals can be told apart); they are never separate items.
          final components = (i['components'] is List)
              ? (i['components'] as List)
                    .map(
                      (c) => c
                          .toString()
                          .trim()
                          // Receipts print "1 MC PEPSI GL"; drop "1 ", show others as "2× ...".
                          .replaceFirst(RegExp(r'^1\s+(?=\D)'), '')
                          .replaceFirstMapped(
                            RegExp(r'^(\d+)\s*[xX]?\s+(?=\D)'),
                            (m) => '${m[1]}× ',
                          ),
                    )
                    .where((c) => c.isNotEmpty)
                    .toList()
              : <String>[];
          final itemName = baseName;

          // Free lines have nothing to split; skip any the model still returns.
          if (rawPrice == 0) continue;
          int qty = int.tryParse(i['itemQty']?.toString() ?? '') ?? 1;
          if (qty < 1) qty = 1;

          // If AI still returned qty > 1, expand into multiple single-qty items
          final unitPrice = qty > 1 ? (rawPrice / qty) : rawPrice;
          final roundedPrice = double.parse(unitPrice.toStringAsFixed(2));

          for (int q = 0; q < qty; q++) {
            parsedItems.add(
              Item(
                itemId: const Uuid().v4(),
                receiptId: '', // Assigned by caller
                itemName: itemName,
                itemPrice: roundedPrice,
                itemQty: 1,
                splitType: "equal",
                assignedPersonIds: [],
                components: components,
              ),
            );
          }
        }
      }
    }

    // Sanity check against the receipt's own total; a mismatch usually means a
    // missed fee, discount or quantity.
    final totalDue = double.tryParse(decoded['totalDue']?.toString() ?? '');
    final itemsSum = parsedItems.fold<double>(
      0.0,
      (sum, item) => sum + item.itemPrice * item.itemQty,
    );
    if (totalDue != null && (itemsSum - totalDue).abs() > 0.05) {
      if (kDebugMode) {
        debugPrint('Receipt items sum to $itemsSum but totalDue is $totalDue');
      }
    }

    final storeName = decoded['storeName']?.toString().trim();
    final rawReceiptNumber = decoded['receiptNumber']?.toString().trim();
    final receiptNumber =
        (rawReceiptNumber != null &&
            rawReceiptNumber.isNotEmpty &&
            rawReceiptNumber.toLowerCase() != 'null')
        ? rawReceiptNumber
        : null;
    final categoryId = FinanceCategory.normalizeCategorySlug(
      decoded['category']?.toString(),
    );
    return ParsedReceiptData(
      storeName: storeName != null && storeName.isNotEmpty ? storeName : null,
      receiptDate: parsedDate,
      currency: detectedCurrency,
      categoryId: categoryId,
      receiptNumber: receiptNumber,
      modelUsed: modelUsed,
      items: parsedItems,
    );
  }

  /// Parses `MM/DD/YYYY` (prompt format) or `YYYY-MM-DD` dates from receipt JSON.
  @visibleForTesting
  static DateTime? parseReceiptDate(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    final slashMatch = RegExp(r'^(\d{1,2})[/-](\d{1,2})[/-](\d{4})$')
        .firstMatch(trimmed);
    if (slashMatch != null) {
      final month = int.tryParse(slashMatch.group(1)!);
      final day = int.tryParse(slashMatch.group(2)!);
      final year = int.tryParse(slashMatch.group(3)!);
      return _validatedDate(year, month, day);
    }

    final isoMatch = RegExp(r'^(\d{4})[/-](\d{1,2})[/-](\d{1,2})')
        .firstMatch(trimmed);
    if (isoMatch != null) {
      final year = int.tryParse(isoMatch.group(1)!);
      final month = int.tryParse(isoMatch.group(2)!);
      final day = int.tryParse(isoMatch.group(3)!);
      return _validatedDate(year, month, day);
    }

    return null;
  }

  static DateTime? _validatedDate(int? year, int? month, int? day) {
    if (year == null || month == null || day == null) return null;
    if (year < 1900 || month < 1 || month > 12 || day < 1 || day > 31) {
      return null;
    }
    final date = DateTime(year, month, day);
    if (date.year != year || date.month != month || date.day != day) {
      return null;
    }
    return date;
  }
}
