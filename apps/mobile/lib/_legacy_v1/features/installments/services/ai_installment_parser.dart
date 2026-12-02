// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_generative_ai/google_generative_ai.dart';

import '../models/installment_plan_model.dart';

/// A single installment entry extracted from one or more bill/loan screenshots.
class ParsedInstallmentMini {
  final DateTime dueDate;
  final double amount;
  final bool paid;

  const ParsedInstallmentMini({
    required this.dueDate,
    required this.amount,
    this.paid = false,
  });

  InstallmentMini toInstallmentMini(int index) => InstallmentMini(
    index: index,
    amount: double.parse(amount.toStringAsFixed(2)),
    dueDate: DateTime(dueDate.year, dueDate.month, dueDate.day),
    paid: paid,
    paidDate: paid ? DateTime(dueDate.year, dueDate.month, dueDate.day) : null,
  );
}

/// Structured installment schedule extracted by Gemini Vision from one or more
/// BNPL / credit card / loan screenshots (e.g. LazPayLater, BillEase, Atome,
/// Luvit, Maya Loan, SLoan, GLoan).
class ParsedInstallmentData {
  final String? title;
  final InstallmentFrequency frequency;
  final String? currency;
  final double? totalPayable;

  /// Optional principal / "Used credit" shown on a credit-limit summary
  /// screenshot when the provider only deducts principal (not future interest)
  /// from the card's credit limit.
  final double? usedCredit;
  final String? note;
  final List<ParsedInstallmentMini> minis;

  const ParsedInstallmentData({
    this.title,
    this.frequency = InstallmentFrequency.monthly,
    this.currency,
    this.totalPayable,
    this.usedCredit,
    this.note,
    required this.minis,
  });

  double get totalSum => minis.fold<double>(0.0, (s, m) => s + m.amount);

  double get unpaidSum =>
      minis.where((m) => !m.paid).fold<double>(0.0, (s, m) => s + m.amount);

  /// Positive when the screenshot shows a larger Total Payable than the
  /// visible unpaid minis (e.g. remaining months are scrolled off-screen).
  double get missingFromTotalPayable {
    if (totalPayable == null) return 0.0;
    return totalPayable! - unpaidSum;
  }

  bool get hasUnaccountedTotal => missingFromTotalPayable > 1.0;
}

/// Parses one or more BNPL / loan / bill-statement screenshots into a
/// ready-to-save installment schedule using Gemini Vision.
class AiInstallmentParser {
  static Future<ParsedInstallmentData> parseScreenshots(
    List<File> imageFiles,
    String apiKey, {
    String? accountNameHint,
  }) async {
    final cleanKey = apiKey.trim();
    if (cleanKey.isEmpty) {
      throw Exception('Gemini API key is empty.');
    }
    if (imageFiles.isEmpty) {
      throw Exception('No screenshots selected.');
    }

    final model = GenerativeModel(
      model: 'gemini-3.5-flash-lite',
      apiKey: cleanKey,
      generationConfig: GenerationConfig(responseMimeType: 'application/json'),
    );

    final accountContext =
        (accountNameHint != null && accountNameHint.trim().isNotEmpty)
        ? 'The user is adding this plan under the account "${accountNameHint.trim()}".\n'
        : '';

    final prompt = TextPart('''
You read screenshots of BNPL, credit card, and personal loan installment schedules
(such as LazPayLater, BillEase, Atome, Luvit, Maya Personal Loan, SPayLater, SLoan, GLoan)
for a personal finance tracker.
$accountContext
Multiple screenshots may be provided for a long scrollable list. Combine them into ONE
clean chronological schedule and deduplicate any rows repeated across overlapping screenshots.

EXTRACTION RULES
1. DUE DATE: Always use the payment DUE DATE ("Due on May 16, 2027", "Due Dec 10, 2026"),
   NOT the billing cycle month header (e.g. a row labeled "Apr 2027 / Due on May 16, 2027"
   has dueDate "2027-05-16"). Format every dueDate as "YYYY-MM-DD".
2. SKIP ZERO-AMOUNT ROWS: Never include installments whose amount is 0 or 0.00
   (such as months already paid in advance showing "₱0.00"). Mention skipped zero rows briefly in "note".
3. UNEVEN AMOUNTS: Keep each row's exact printed amount (do NOT average or alter them).
4. PAID STATUS: Set "paid": true ONLY for non-zero installments explicitly labeled "Paid" or
   "Settled". Upcoming, billed, overdue, or unpaid rows must have "paid": false.
5. FREQUENCY:
   - "semi_monthly" if due dates happen twice per month (e.g. 15th & 30th, 5th & 20th, 10th & 25th).
   - "biweekly" if due dates are spaced exactly 14 days apart.
   - "monthly" otherwise (including monthly bill statements).
6. TOTAL PAYABLE & USED CREDIT:
   - If the screenshot prints an overall remaining payable total (e.g. "Total payable amount",
     "Remaining balance"), return it as "totalPayable" (INCLUDING interest/fees).
   - If any uploaded screenshot ALSO shows a principal-only "Used credit" / "Principal balance"
     amount that is separate from Total Payable (e.g. LazPayLater Credit History), return that
     as "usedCredit". Otherwise null.
7. SUMMARY-ONLY SCREENSHOTS: If only the next payment and a remaining balance / total payable
   are shown (without listing all future dates), return the visible upcoming payment(s) in "minis",
   set "totalPayable" to the printed remaining payable balance, and explain in "note" what else
   was visible (e.g. "Summary screen only; add remaining months or upload the full schedule").
8. TITLE: A short clean plan title (e.g. "LazPayLater Bills", "BillEase Installment",
   "Maya Personal Loan", or the merchant/order name if shown).
9. CURRENCY: ISO code if identifiable ("PHP" for ₱/P/PHP, "USD", "EUR"), otherwise null.
10. Sort "minis" chronologically by dueDate ascending.

Respond ONLY with JSON in exactly this structure:
{
  "title": "PayLater Bills",
  "frequency": "monthly",
  "currency": "PHP",
  "totalPayable": 12000.00,
  "usedCredit": 9000.00,
  "minis": [
    {"dueDate": "2027-05-16", "amount": 4000.00, "paid": false},
    {"dueDate": "2027-06-16", "amount": 3000.00, "paid": false}
  ],
  "note": "Skipped 2 zero-balance advance-paid months."
}
''');

    final parts = <Part>[prompt];
    for (final file in imageFiles) {
      final bytes = await file.readAsBytes();
      parts.add(DataPart(_detectMimeType(bytes), bytes));
    }

    final response = await model.generateContent([Content.multi(parts)]);
    final responseText = response.text;
    if (responseText == null || responseText.trim().isEmpty) {
      throw Exception('Gemini returned an empty response.');
    }

    if (kDebugMode) {
      debugPrint('Gemini installment response: $responseText');
    }

    return parseJsonResponse(responseText);
  }

  /// Parses the JSON payload returned by Gemini into [ParsedInstallmentData].
  @visibleForTesting
  static ParsedInstallmentData parseJsonResponse(String responseText) {
    final firstBrace = responseText.indexOf('{');
    final lastBrace = responseText.lastIndexOf('}');
    if (firstBrace == -1 || lastBrace == -1) {
      throw Exception('Could not parse JSON from Gemini response.');
    }

    final jsonString = responseText.substring(firstBrace, lastBrace + 1);
    final decoded = jsonDecode(jsonString) as Map<String, dynamic>;

    final rawTitle = decoded['title']?.toString().trim();
    final title =
        (rawTitle != null &&
            rawTitle.isNotEmpty &&
            rawTitle.toLowerCase() != 'null')
        ? rawTitle
        : null;

    final frequency = InstallmentFrequency.fromKey(
      decoded['frequency']?.toString().trim().toLowerCase(),
    );

    String? currency = decoded['currency']?.toString().trim();
    if (currency != null && currency.isNotEmpty) {
      switch (currency.toUpperCase()) {
        case 'P':
        case 'PHP':
          currency = '₱';
        case 'USD':
          currency = '\$';
        case 'EUR':
          currency = '€';
      }
    } else {
      currency = null;
    }

    final totalPayable = _parseAmount(decoded['totalPayable']);
    final usedCredit = _parseAmount(decoded['usedCredit']);
    final rawNote = decoded['note']?.toString().trim();
    final note =
        (rawNote != null &&
            rawNote.isNotEmpty &&
            rawNote.toLowerCase() != 'null')
        ? rawNote
        : null;

    final rawMinis = <ParsedInstallmentMini>[];
    if (decoded['minis'] is List) {
      for (final item in (decoded['minis'] as List)) {
        if (item is! Map) continue;
        final amount = _parseAmount(item['amount']);
        final dueDate = parseDate(item['dueDate']?.toString());
        if (amount == null || amount <= 0.005 || dueDate == null) continue;
        final paid = item['paid'] == true;
        rawMinis.add(
          ParsedInstallmentMini(
            dueDate: dueDate,
            amount: double.parse(amount.toStringAsFixed(2)),
            paid: paid,
          ),
        );
      }
    }

    final deduped = dedupeAndSort(rawMinis);
    final effectiveFreq = _inferFrequencyIfNeeded(frequency, deduped);

    return ParsedInstallmentData(
      title: title,
      frequency: effectiveFreq,
      currency: currency,
      totalPayable: (totalPayable != null && totalPayable > 0.005)
          ? double.parse(totalPayable.toStringAsFixed(2))
          : null,
      usedCredit: (usedCredit != null && usedCredit > 0.005)
          ? double.parse(usedCredit.toStringAsFixed(2))
          : null,
      note: note,
      minis: deduped,
    );
  }

  /// Merges [incoming] minis into [existing] minis (e.g. when scanning an
  /// additional scrolling screenshot), deduplicating identical `(dueDate, amount)`
  /// entries and sorting chronologically.
  static List<InstallmentMini> mergeMinis(
    List<InstallmentMini> existing,
    List<ParsedInstallmentMini> incoming,
  ) {
    final combined = <ParsedInstallmentMini>[
      for (final m in existing)
        ParsedInstallmentMini(
          dueDate: DateTime(m.dueDate.year, m.dueDate.month, m.dueDate.day),
          amount: m.amount,
          paid: m.paid,
        ),
      ...incoming,
    ];
    final cleaned = dedupeAndSort(combined);
    return List<InstallmentMini>.generate(
      cleaned.length,
      (i) => cleaned[i].toInstallmentMini(i + 1),
    );
  }

  /// Deduplicates entries with the same calendar dueDate and amount (±0.01)
  /// and returns them sorted chronologically by dueDate.
  @visibleForTesting
  static List<ParsedInstallmentMini> dedupeAndSort(
    List<ParsedInstallmentMini> input,
  ) {
    final sorted = List<ParsedInstallmentMini>.from(input)
      ..sort((a, b) {
        final cmp = a.dueDate.compareTo(b.dueDate);
        if (cmp != 0) return cmp;
        return a.amount.compareTo(b.amount);
      });

    final result = <ParsedInstallmentMini>[];
    for (final item in sorted) {
      final dupIndex = result.indexWhere(
        (existing) =>
            existing.dueDate.year == item.dueDate.year &&
            existing.dueDate.month == item.dueDate.month &&
            existing.dueDate.day == item.dueDate.day &&
            (existing.amount - item.amount).abs() <= 0.01,
      );
      if (dupIndex == -1) {
        result.add(item);
      } else if (item.paid && !result[dupIndex].paid) {
        result[dupIndex] = item;
      }
    }
    return result;
  }

  static InstallmentFrequency _inferFrequencyIfNeeded(
    InstallmentFrequency parsed,
    List<ParsedInstallmentMini> minis,
  ) {
    if (parsed != InstallmentFrequency.monthly || minis.length < 2) {
      return parsed;
    }
    // Check if consecutive due dates are 14 days apart (biweekly) or 13–17
    // days apart (semi-monthly) when Gemini fell back to default "monthly".
    final gaps = <int>[];
    for (var i = 1; i < minis.length; i++) {
      gaps.add(minis[i].dueDate.difference(minis[i - 1].dueDate).inDays);
    }
    if (gaps.every((d) => d == 14)) {
      return InstallmentFrequency.biweekly;
    }
    if (gaps.every((d) => d >= 12 && d <= 18)) {
      return InstallmentFrequency.semiMonthly;
    }
    return parsed;
  }

  static double? _parseAmount(dynamic raw) {
    if (raw == null) return null;
    if (raw is num) return raw.toDouble();
    final cleaned = raw.toString().replaceAll(RegExp(r'[^0-9.-]'), '').trim();
    if (cleaned.isEmpty) return null;
    return double.tryParse(cleaned);
  }

  /// Parses `YYYY-MM-DD`, `MM/DD/YYYY`, or ISO timestamps into a local date-only
  /// [DateTime].
  @visibleForTesting
  static DateTime? parseDate(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    final isoMatch = RegExp(r'^(\d{4})[/-](\d{1,2})[/-](\d{1,2})')
        .firstMatch(trimmed);
    if (isoMatch != null) {
      return _validatedDate(
        int.tryParse(isoMatch.group(1)!),
        int.tryParse(isoMatch.group(2)!),
        int.tryParse(isoMatch.group(3)!),
      );
    }

    final slashMatch = RegExp(r'^(\d{1,2})[/-](\d{1,2})[/-](\d{4})$')
        .firstMatch(trimmed);
    if (slashMatch != null) {
      return _validatedDate(
        int.tryParse(slashMatch.group(3)!),
        int.tryParse(slashMatch.group(1)!),
        int.tryParse(slashMatch.group(2)!),
      );
    }

    final parsed = DateTime.tryParse(trimmed);
    if (parsed != null) {
      return DateTime(parsed.year, parsed.month, parsed.day);
    }
    return null;
  }

  static DateTime? _validatedDate(int? year, int? month, int? day) {
    if (year == null || month == null || day == null) return null;
    if (year < 2000 || year > 2100 || month < 1 || month > 12 || day < 1) {
      return null;
    }
    final date = DateTime(year, month, day);
    if (date.year != year || date.month != month || date.day != day) {
      return null;
    }
    return date;
  }

  static String _detectMimeType(Uint8List bytes) {
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return 'image/png';
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return 'image/webp';
    }
    return 'image/jpeg';
  }
}
