// Copyright (C) 2026 angyNeko
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:butterfly_core/core.dart';

/// Fetches live mid-market FX rates from public no-key endpoints
/// (`open.er-api.com` with `frankfurter.app` fallback) and persists them into
/// [AppPreferencesRepository] for offline-first conversion.
class MobileFxRateService implements FxRateBridgeContract {
  final AppPreferencesRepository preferencesRepo;

  const MobileFxRateService({required this.preferencesRepo});

  @override
  Future<FxRatesFetchResult> fetchLatestRates({
    required String baseCurrency,
  }) async {
    final base = baseCurrency.trim().toUpperCase();
    if (base.isEmpty) {
      return const FxRatesFetchResult(
        success: false,
        baseCurrency: 'PHP',
        error: 'Invalid base currency.',
      );
    }

    final attempts = <({String source, Uri uri})>[
      (
        source: 'open.er-api.com',
        uri: Uri.parse('https://open.er-api.com/v6/latest/$base'),
      ),
      (
        source: 'frankfurter.app',
        uri: Uri.parse('https://api.frankfurter.app/latest?from=$base'),
      ),
    ];

    String? lastError;
    for (final attempt in attempts) {
      try {
        final rates = await _fetchFromEndpoint(attempt.uri, base);
        if (rates.isNotEmpty) {
          final nowMs = DateTime.now().millisecondsSinceEpoch;
          await preferencesRepo.update(
            (current) => current.copyWith(
              fxRates: {
                ...current.fxRates,
                ...rates,
              },
              fxRatesUpdatedEpochMs: nowMs,
            ),
          );
          return FxRatesFetchResult(
            success: true,
            baseCurrency: base,
            rates: rates,
            fetchedAtEpochMs: nowMs,
            source: attempt.source,
          );
        }
      } catch (e) {
        lastError = e.toString();
      }
    }

    return FxRatesFetchResult(
      success: false,
      baseCurrency: base,
      error: lastError ?? 'Could not reach exchange rate service.',
    );
  }

  Future<Map<String, double>> _fetchFromEndpoint(
    Uri uri,
    String baseCurrency,
  ) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await client.getUrl(uri);
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      req.headers.set(HttpHeaders.userAgentHeader, 'Butterfly-Android/fx');
      final resp = await req.close().timeout(const Duration(seconds: 10));
      final body = await resp.transform(utf8.decoder).join();
      if (resp.statusCode != HttpStatus.ok) {
        throw HttpException('HTTP ${resp.statusCode}', uri: uri);
      }

      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Unexpected FX payload');
      }
      final rawRates = decoded['rates'];
      if (rawRates is! Map) {
        throw const FormatException('Missing rates object');
      }

      final result = <String, double>{};
      for (final code in CurrencyConverter.knownSpecs.keys) {
        if (code == baseCurrency) continue;
        final rawVal = rawRates[code];
        if (rawVal is num && rawVal > 0) {
          // API returns units of FOREIGN per 1 BASE (e.g. 1 PHP = 0.01709 USD).
          // Invert to store FOREIGN -> BASE (e.g. 1 USD = 58.51 PHP).
          final perForeign = 1.0 / rawVal.toDouble();
          if (perForeign.isFinite && perForeign > 0) {
            result[CurrencyConverter.pairKey(code, baseCurrency)] =
                double.parse(perForeign.toStringAsFixed(6));
          }
        }
      }
      return result;
    } finally {
      client.close(force: true);
    }
  }
}
