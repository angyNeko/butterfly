import '../../accounts/models/account_model.dart';
import '../models/captured_notification.dart';

/// Matches a [ParsedNotification] to the user's best-fitting [Account]:
/// 1. Exact `lastFourDigits` match (distinguishes multiple cards inside Google Wallet).
/// 2. Account `matchKeywords` match against raw notification text, card network, or app name.
/// 3. App/package name match against account name (e.g. GCash -> "GCash" wallet).
class AccountMatcher {
  static Account? match({
    required ParsedNotification parsed,
    required List<Account> activeAccounts,
  }) {
    if (activeAccounts.isEmpty) return null;

    // 1. Highest priority: exact last 4 card digits match.
    final last4 = parsed.lastFourDigits?.trim();
    if (last4 != null && last4.isNotEmpty) {
      for (final account in activeAccounts) {
        final accDigits = account.lastFourDigits?.trim();
        if (accDigits != null && accDigits.isNotEmpty && accDigits == last4) {
          return account;
        }
      }
    }

    final app = SupportedFinanceApp.byPackage(parsed.packageName);
    final haystack = [
      parsed.rawText,
      parsed.sourceAccountHint ?? '',
      parsed.cardNetwork ?? '',
      app?.name ?? '',
      ...?app?.matchHints,
    ].join(' ').toLowerCase();

    // 2. Account explicit matchKeywords (longest keyword wins for specificity).
    Account? bestKeywordMatch;
    var bestKeywordLen = 0;
    for (final account in activeAccounts) {
      for (final kw in account.matchKeywords) {
        final cleanKw = kw.trim().toLowerCase();
        if (cleanKw.length < 2) continue;
        if (haystack.contains(cleanKw) && cleanKw.length > bestKeywordLen) {
          bestKeywordMatch = account;
          bestKeywordLen = cleanKw.length;
        }
      }
    }
    if (bestKeywordMatch != null) return bestKeywordMatch;

    // 3. Fallback: match source app name / hints against account name
    // (skip generic "Google Wallet" name matching unless user explicitly named
    // a wallet "Google Wallet").
    if (app != null) {
      final hints = [app.name.toLowerCase(), ...app.matchHints];
      for (final account in activeAccounts) {
        final lowerName = account.name.toLowerCase();
        if (hints.any((h) => lowerName.contains(h))) {
          return account;
        }
      }
    }

    return null;
  }

  /// Resolves both source (`from`) and destination (`to`) accounts for
  /// real-time transfer notifications (e.g. Maya Wallet ↔ Maya Savings, or
  /// paying a Credit Card from a bank/e-wallet).
  static ({Account? source, Account? destination}) matchTransferAccounts({
    required ParsedNotification parsed,
    required List<Account> activeAccounts,
  }) {
    if (activeAccounts.isEmpty) return (source: null, destination: null);

    Account? destination;
    Account? source;

    // For Credit Card payments, destination is a Credit Card (prefer last4 match).
    if (parsed.isCreditCardPayment) {
      final cards = activeAccounts.where((a) => a.isCreditCard).toList();
      final last4 = parsed.lastFourDigits?.trim();
      if (last4 != null && last4.isNotEmpty) {
        for (final card in cards) {
          if (card.lastFourDigits?.trim() == last4) {
            destination = card;
            break;
          }
        }
      }
      destination ??= _matchByHint(
        parsed.destinationAccountHint ?? parsed.cardNetwork ?? '',
        cards,
      );
      if (destination == null && cards.length == 1) {
        destination = cards.first;
      }

      final nonCards = activeAccounts
          .where((a) => a.accountId != destination?.accountId)
          .toList();
      if (parsed.sourceAccountHint != null &&
          parsed.sourceAccountHint!.trim().isNotEmpty) {
        source = _matchByHint(parsed.sourceAccountHint!, nonCards);
      }
      // Don't guess a source wallet from the BNPL app's own notification
      // (e.g. Atome/Luvit rarely states which wallet paid; GCash/Maya will
      // backfill it via cross-app dedupe).
      if (source == null &&
          !SupportedFinanceApp.isBnplOrCardApp(parsed.packageName)) {
        final app = SupportedFinanceApp.byPackage(parsed.packageName);
        if (app != null) {
          source = _matchByHint(
            [app.name, ...app.matchHints].join(' '),
            nonCards.where((a) => !a.isCreditCard).toList(),
          );
        }
      }
      return (source: source, destination: destination);
    }

    // Standard wallet-to-wallet transfer (e.g. Maya Wallet <-> Maya Savings)
    if (parsed.sourceAccountHint != null &&
        parsed.sourceAccountHint!.trim().isNotEmpty) {
      source = _matchByHint(parsed.sourceAccountHint!, activeAccounts);
    }

    final remainingForDest = activeAccounts
        .where((a) => a.accountId != source?.accountId)
        .toList();
    if (parsed.destinationAccountHint != null &&
        parsed.destinationAccountHint!.trim().isNotEmpty) {
      destination = _matchByHint(
        parsed.destinationAccountHint!,
        remainingForDest,
        preferredLast4: parsed.lastFourDigits,
      );
    }

    // Fallback: if destination matched first and source didn't, retry source
    // from remaining accounts using app hints.
    if (source == null && destination != null) {
      final remainingForSource = activeAccounts
          .where((a) => a.accountId != destination!.accountId)
          .toList();
      final app = SupportedFinanceApp.byPackage(parsed.packageName);
      if (app != null) {
        source = _matchByHint(
          [app.name, ...app.matchHints].join(' '),
          remainingForSource,
        );
      }
    }

    return (source: source, destination: destination);
  }

  static Account? _matchByHint(
    String hint,
    List<Account> candidates, {
    String? preferredLast4,
  }) {
    final cleanHint = hint.trim().toLowerCase();
    if (cleanHint.isEmpty || candidates.isEmpty) return null;
    final cleanLast4 = preferredLast4?.trim();

    Account? best;
    var bestScore = 0;

    for (final acc in candidates) {
      var score = 0;
      final lowerName = acc.name.toLowerCase();

      if (lowerName == cleanHint) {
        score = 1000;
      } else if (cleanHint.contains(lowerName) && lowerName.length >= 3) {
        score = 500 + lowerName.length;
      } else if (lowerName.contains(cleanHint) && cleanHint.length >= 3) {
        score = 400 + cleanHint.length;
      }

      for (final kw in acc.matchKeywords) {
        final lowerKw = kw.trim().toLowerCase();
        if (lowerKw.length < 2) continue;
        if (lowerKw == cleanHint) {
          score = score < 900 ? 900 : score;
        } else if (cleanHint.contains(lowerKw)) {
          final kwScore = 300 + lowerKw.length;
          if (kwScore > score) score = kwScore;
        }
      }

      // Token overlap fallback (e.g. "bpi visa credit card" vs "BPI Visa")
      if (score == 0) {
        final hintTokens = cleanHint
            .split(RegExp(r'[^a-z0-9]+'))
            .where((t) => t.length >= 3)
            .toSet();
        final nameTokens = lowerName
            .split(RegExp(r'[^a-z0-9]+'))
            .where((t) => t.length >= 3)
            .toSet();
        final overlap = hintTokens.intersection(nameTokens);
        if (overlap.isNotEmpty) {
          score = 100 + overlap.fold<int>(0, (s, t) => s + t.length);
        }
      }

      if (score > 0 &&
          cleanLast4 != null &&
          cleanLast4.isNotEmpty &&
          acc.lastFourDigits?.trim() == cleanLast4) {
        score += 200;
      }

      if (score > bestScore) {
        bestScore = score;
        best = acc;
      }
    }

    return best;
  }
}
