import 'errors.dart';
import 'models.dart';

/// Exact `BigInt` nano-dollar USD spend-cap validation.
///
/// One USD equals `1_000_000_000` (`10^9`) nano-dollars, matching the
/// SparkRay API wire decimal format (up to 9 fractional digits) with zero
/// floating-point rounding drift.
abstract final class SpendGuard {
  static final RegExp _wireDecimal = RegExp(r'^(\d+)(?:\.(\d{1,9}))?$');
  static final BigInt _nanoScale = BigInt.from(1000000000);

  /// Parses a non-negative decimal USD string (up to 9 fractional digits) into
  /// an exact `BigInt` nano-dollar count, or returns `null` if malformed.
  static BigInt? parseNanoUsd(String value) {
    final match = _wireDecimal.firstMatch(value);
    if (match == null) return null;

    final whole = BigInt.parse(match.group(1)!);
    final fracRaw = match.group(2) ?? '';
    final frac = BigInt.parse(fracRaw.padRight(9, '0'));
    return whole * _nanoScale + frac;
  }

  /// Evaluates a [TaskQuote] and optionally enforces a maximum USD ceiling
  /// (`maxCostUsd`) using exact `BigInt` nano-dollar comparisons.
  ///
  /// Fails closed when currency is not `USD`, when no positive decimal amount
  /// is present, when `maxAmountUsd` is malformed, or when the worst-case
  /// amount (`max(amountUsd, maxAmountUsd)`) exceeds `maxCostUsd`.
  static QuoteEvaluation evaluateQuote(TaskQuote quote, {String? maxCostUsd}) {
    BigInt? capNano;
    if (maxCostUsd != null) {
      capNano = parseNanoUsd(maxCostUsd);
      if (capNano == null || capNano <= BigInt.zero) {
        throw SparkRayInvalidSpendCapException(maxCostUsd);
      }
    }

    if (quote.currency != null && quote.currency != 'USD') {
      throw SparkRayQuoteUnusableException(
        'unsupported_currency',
        quote: quote,
      );
    }

    final rawAmount = (quote.amountUsd != null && quote.amountUsd!.isNotEmpty)
        ? quote.amountUsd
        : (quote.amount != null && quote.amount!.isNotEmpty
              ? quote.amount
              : null);

    if (rawAmount == null) {
      throw SparkRayQuoteUnusableException('missing_amount', quote: quote);
    }

    final amountNano = parseNanoUsd(rawAmount);
    if (amountNano == null) {
      throw SparkRayQuoteUnusableException('malformed_amount', quote: quote);
    }
    if (amountNano <= BigInt.zero) {
      throw SparkRayQuoteUnusableException('non_positive_amount', quote: quote);
    }

    var worstCaseUsd = rawAmount;
    var worstCaseNano = amountNano;

    final maxAmountUsd = quote.maxAmountUsd;
    if (maxAmountUsd != null && maxAmountUsd.isNotEmpty) {
      final maxNano = parseNanoUsd(maxAmountUsd);
      if (maxNano == null) {
        throw SparkRayQuoteUnusableException(
          'malformed_max_amount',
          quote: quote,
        );
      }
      if (maxNano > worstCaseNano) {
        worstCaseNano = maxNano;
        worstCaseUsd = maxAmountUsd;
      }
    }

    if (capNano != null && worstCaseNano > capNano) {
      throw SparkRayBudgetExceededException(
        worstCaseUsd: worstCaseUsd,
        maxCostUsd: maxCostUsd!,
        quote: quote,
      );
    }

    return QuoteEvaluation(
      amountUsd: rawAmount,
      amountNanoUsd: amountNano,
      worstCaseUsd: worstCaseUsd,
      worstCaseNanoUsd: worstCaseNano,
      maxCostUsd: maxCostUsd,
      maxCostNanoUsd: capNano,
    );
  }
}
