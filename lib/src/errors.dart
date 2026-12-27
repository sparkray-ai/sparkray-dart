/// Base exception thrown by the SparkRay Dart SDK.
class SparkRayException implements Exception {
  /// Human-readable error description.
  final String message;

  /// Creates a [SparkRayException] with the given [message].
  const SparkRayException(this.message);

  @override
  String toString() => '$runtimeType: $message';
}

/// Thrown when the client configuration (such as the API key) is invalid.
class SparkRayConfigurationException extends SparkRayException {
  /// Creates a [SparkRayConfigurationException].
  const SparkRayConfigurationException(super.message);
}

/// Thrown when the SparkRay API returns a non-2xx HTTP response.
class SparkRayApiException extends SparkRayException {
  /// HTTP status code returned by the API.
  final int statusCode;

  /// Value of the `x-request-id` response header, if present.
  final String? requestId;

  /// Decoded response body (typically a `Map` or raw `String`), if available.
  final Object? body;

  /// Creates a [SparkRayApiException].
  const SparkRayApiException(
    super.message, {
    required this.statusCode,
    this.requestId,
    this.body,
  });
}

/// Thrown when a caller supplies an invalid or non-positive USD spend cap.
class SparkRayInvalidSpendCapException extends SparkRayException {
  /// The rejected spend-cap string.
  final String maxCostUsd;

  /// Creates a [SparkRayInvalidSpendCapException].
  SparkRayInvalidSpendCapException(this.maxCostUsd)
    : super(
        'Invalid maxCostUsd "$maxCostUsd": expected a positive decimal USD '
        'string with up to 9 fractional digits.',
      );
}

/// Thrown when a quote response cannot be safely validated against a spend cap.
class SparkRayQuoteUnusableException extends SparkRayException {
  /// Machine-readable reason code (e.g. `missing_amount`, `malformed_amount`).
  final String reason;

  /// Raw quote payload or model object associated with the failure.
  final Object? quote;

  /// Creates a [SparkRayQuoteUnusableException].
  SparkRayQuoteUnusableException(this.reason, {this.quote})
    : super('Quote is unusable: $reason');
}

/// Thrown when a quote's worst-case USD cost exceeds the configured spend cap.
class SparkRayBudgetExceededException extends SparkRayException {
  /// Worst-case USD amount from the quote (`max(amountUsd, maxAmountUsd)`).
  final String worstCaseUsd;

  /// Caller-configured maximum USD spend cap.
  final String maxCostUsd;

  /// Quote object that exceeded the budget, if available.
  final Object? quote;

  /// Creates a [SparkRayBudgetExceededException].
  SparkRayBudgetExceededException({
    required this.worstCaseUsd,
    required this.maxCostUsd,
    this.quote,
  }) : super(
         'Quote worst-case $worstCaseUsd USD exceeds spend cap '
         '$maxCostUsd USD.',
       );
}

/// Thrown when a polled asynchronous task enters the `failed` state.
class SparkRayTaskFailedException extends SparkRayException {
  /// Identifier of the failed task.
  final String taskId;

  /// Terminal task record, if available.
  final Object? record;

  /// Creates a [SparkRayTaskFailedException].
  SparkRayTaskFailedException(this.taskId, String reason, {this.record})
    : super('Task $taskId failed: $reason');
}

/// Thrown when polling a task exceeds the configured timeout.
class SparkRayTimeoutException extends SparkRayException {
  /// Identifier of the task that timed out.
  final String taskId;

  /// Creates a [SparkRayTimeoutException].
  SparkRayTimeoutException(this.taskId)
    : super('Timed out waiting for task $taskId.');
}
