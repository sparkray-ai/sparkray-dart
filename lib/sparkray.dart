/// Official Dart and Flutter SDK for [SparkRay](https://sparkray.ai).
///
/// Run image, video, audio, and language models behind one API with direct USD
/// pay-as-you-go metering and exact `BigInt` nano-dollar spend guards.
library;

export 'src/client.dart' show SparkRayClient;
export 'src/errors.dart'
    show
        SparkRayApiException,
        SparkRayBudgetExceededException,
        SparkRayConfigurationException,
        SparkRayException,
        SparkRayInvalidSpendCapException,
        SparkRayQuoteUnusableException,
        SparkRayTaskFailedException,
        SparkRayTimeoutException;
export 'src/models.dart'
    show
        ChatCompletionChoice,
        ChatCompletionResponse,
        ChatCompletionUsage,
        ChatMessage,
        CreatedTask,
        GuardedTaskResult,
        ModelInfo,
        ModelListResponse,
        QuoteEvaluation,
        TaskError,
        TaskQuote,
        TaskRecord;
export 'src/spend_guard.dart' show SpendGuard;
