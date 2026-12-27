/// Metadata for a model returned by `GET /v1/models`.
final class ModelInfo {
  /// Unique model identifier (e.g. `openai/gpt-5-mini/chat`).
  final String id;

  /// Object discriminator, typically `model`.
  final String? object;

  /// Owner or provider slug, if present.
  final String? ownedBy;

  /// Full raw JSON payload returned by the API.
  final Map<String, Object?> raw;

  /// Creates a [ModelInfo].
  const ModelInfo({
    required this.id,
    this.object,
    this.ownedBy,
    required this.raw,
  });

  /// Parses a [ModelInfo] from a JSON object.
  factory ModelInfo.fromJson(Map<String, Object?> json) {
    return ModelInfo(
      id: (json['id'] as String?) ?? '',
      object: json['object'] as String?,
      ownedBy: json['owned_by'] as String?,
      raw: Map<String, Object?>.unmodifiable(json),
    );
  }
}

/// Response returned by `GET /v1/models`.
final class ModelListResponse {
  /// Object discriminator, typically `list`.
  final String object;

  /// Available models.
  final List<ModelInfo> data;

  /// Full raw JSON payload returned by the API.
  final Map<String, Object?> raw;

  /// Creates a [ModelListResponse].
  const ModelListResponse({
    required this.object,
    required this.data,
    required this.raw,
  });

  /// Parses a [ModelListResponse] from a JSON object.
  factory ModelListResponse.fromJson(Map<String, Object?> json) {
    final items = (json['data'] as List<Object?>? ?? const <Object?>[])
        .whereType<Map<String, Object?>>()
        .map(ModelInfo.fromJson)
        .toList(growable: false);
    return ModelListResponse(
      object: (json['object'] as String?) ?? 'list',
      data: List<ModelInfo>.unmodifiable(items),
      raw: Map<String, Object?>.unmodifiable(json),
    );
  }
}

/// Message in an OpenAI-compatible chat completion request or response.
final class ChatMessage {
  /// Role of the message author (`system`, `user`, `assistant`, or `tool`).
  final String role;

  /// Text content of the message.
  final String content;

  /// Creates a [ChatMessage].
  const ChatMessage({required this.role, required this.content});

  /// Parses a [ChatMessage] from a JSON object.
  factory ChatMessage.fromJson(Map<String, Object?> json) {
    return ChatMessage(
      role: (json['role'] as String?) ?? 'assistant',
      content: (json['content'] as String?) ?? '',
    );
  }

  /// Serializes this message to a JSON object.
  Map<String, Object?> toJson() => <String, Object?>{
    'role': role,
    'content': content,
  };
}

/// Single completion choice inside [ChatCompletionResponse].
final class ChatCompletionChoice {
  /// Zero-based choice index.
  final int index;

  /// Assistant message returned for this choice.
  final ChatMessage message;

  /// Reason generation stopped (e.g. `stop`, `length`), if present.
  final String? finishReason;

  /// Creates a [ChatCompletionChoice].
  const ChatCompletionChoice({
    required this.index,
    required this.message,
    this.finishReason,
  });

  /// Parses a [ChatCompletionChoice] from a JSON object.
  factory ChatCompletionChoice.fromJson(Map<String, Object?> json) {
    final msg = json['message'] is Map<String, Object?>
        ? ChatMessage.fromJson(json['message']! as Map<String, Object?>)
        : const ChatMessage(role: 'assistant', content: '');
    return ChatCompletionChoice(
      index: (json['index'] as num?)?.toInt() ?? 0,
      message: msg,
      finishReason: json['finish_reason'] as String?,
    );
  }
}

/// Token usage summary returned with a chat completion.
final class ChatCompletionUsage {
  /// Input prompt tokens.
  final int promptTokens;

  /// Generated completion tokens.
  final int completionTokens;

  /// Total billed tokens.
  final int totalTokens;

  /// Creates a [ChatCompletionUsage].
  const ChatCompletionUsage({
    required this.promptTokens,
    required this.completionTokens,
    required this.totalTokens,
  });

  /// Parses a [ChatCompletionUsage] from a JSON object.
  factory ChatCompletionUsage.fromJson(Map<String, Object?> json) {
    return ChatCompletionUsage(
      promptTokens: (json['prompt_tokens'] as num?)?.toInt() ?? 0,
      completionTokens: (json['completion_tokens'] as num?)?.toInt() ?? 0,
      totalTokens: (json['total_tokens'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Response returned by `POST /v1/chat/completions`.
final class ChatCompletionResponse {
  /// Completion identifier.
  final String id;

  /// Model identifier used for generation.
  final String model;

  /// Returned completion choices.
  final List<ChatCompletionChoice> choices;

  /// Token usage summary, if present.
  final ChatCompletionUsage? usage;

  /// Full raw JSON payload returned by the API.
  final Map<String, Object?> raw;

  /// Creates a [ChatCompletionResponse].
  const ChatCompletionResponse({
    required this.id,
    required this.model,
    required this.choices,
    this.usage,
    required this.raw,
  });

  /// Parses a [ChatCompletionResponse] from a JSON object.
  factory ChatCompletionResponse.fromJson(Map<String, Object?> json) {
    final choiceList = (json['choices'] as List<Object?>? ?? const <Object?>[])
        .whereType<Map<String, Object?>>()
        .map(ChatCompletionChoice.fromJson)
        .toList(growable: false);
    final rawUsage = json['usage'];
    return ChatCompletionResponse(
      id: (json['id'] as String?) ?? '',
      model: (json['model'] as String?) ?? '',
      choices: List<ChatCompletionChoice>.unmodifiable(choiceList),
      usage: rawUsage is Map<String, Object?>
          ? ChatCompletionUsage.fromJson(rawUsage)
          : null,
      raw: Map<String, Object?>.unmodifiable(json),
    );
  }
}

/// Cost quote returned by `POST /api/v1/jobs/quote`.
final class TaskQuote {
  /// Quoted USD decimal string (`amountUsd`), if present.
  final String? amountUsd;

  /// Fallback USD decimal string (`amount`), if present.
  final String? amount;

  /// Upper-bound worst-case USD decimal string (`maxAmountUsd`), if present.
  final String? maxAmountUsd;

  /// Currency code, typically `USD`.
  final String? currency;

  /// Full raw JSON payload returned by the API.
  final Map<String, Object?> raw;

  /// Creates a [TaskQuote].
  const TaskQuote({
    this.amountUsd,
    this.amount,
    this.maxAmountUsd,
    this.currency,
    required this.raw,
  });

  /// Parses a [TaskQuote] from a JSON object (unwrapped from `data` if needed).
  factory TaskQuote.fromJson(Map<String, Object?> json) {
    return TaskQuote(
      amountUsd: json['amountUsd'] as String?,
      amount: json['amount'] as String?,
      maxAmountUsd: json['maxAmountUsd'] as String?,
      currency: json['currency'] as String?,
      raw: Map<String, Object?>.unmodifiable(json),
    );
  }
}

/// Result of validating a [TaskQuote] using exact `BigInt` nano-dollar math.
final class QuoteEvaluation {
  /// Quoted USD decimal string forwarded as `expectedCost`.
  final String amountUsd;

  /// Quoted cost in exact nano-dollars (`1 USD = 1_000_000_000`).
  final BigInt amountNanoUsd;

  /// Worst-case USD decimal string (`max(amountUsd, maxAmountUsd)`).
  final String worstCaseUsd;

  /// Worst-case cost in exact nano-dollars.
  final BigInt worstCaseNanoUsd;

  /// Caller-supplied USD spend cap, if any.
  final String? maxCostUsd;

  /// Caller-supplied spend cap in exact nano-dollars, if any.
  final BigInt? maxCostNanoUsd;

  /// Creates a [QuoteEvaluation].
  const QuoteEvaluation({
    required this.amountUsd,
    required this.amountNanoUsd,
    required this.worstCaseUsd,
    required this.worstCaseNanoUsd,
    this.maxCostUsd,
    this.maxCostNanoUsd,
  });
}

/// Response returned by `POST /v1/tasks`.
final class CreatedTask {
  /// Unique task identifier for polling via `GET /v1/tasks/{taskId}`.
  final String taskId;

  /// Initial task state (e.g. `queued`, `running`).
  final String state;

  /// Estimated USD cost string, if returned.
  final String? estimatedCost;

  /// `Idempotency-Key` associated with the task submission.
  final String idempotencyKey;

  /// Full raw JSON payload returned by the API.
  final Map<String, Object?> raw;

  /// Creates a [CreatedTask].
  const CreatedTask({
    required this.taskId,
    required this.state,
    this.estimatedCost,
    required this.idempotencyKey,
    required this.raw,
  });

  /// Parses a [CreatedTask] from a JSON object.
  factory CreatedTask.fromJson(
    Map<String, Object?> json, {
    required String fallbackIdempotencyKey,
  }) {
    return CreatedTask(
      taskId: (json['taskId'] as String?) ?? '',
      state: (json['state'] as String?) ?? '',
      estimatedCost: json['estimatedCost'] as String?,
      idempotencyKey:
          (json['idempotencyKey'] as String?) ?? fallbackIdempotencyKey,
      raw: Map<String, Object?>.unmodifiable(json),
    );
  }
}

/// Combined result of a spend-guarded quote and task submission.
final class GuardedTaskResult {
  /// Quote fetched prior to task submission.
  final TaskQuote quote;

  /// Exact `BigInt` nano-dollar evaluation of [quote].
  final QuoteEvaluation evaluation;

  /// Created task returned by `POST /v1/tasks`.
  final CreatedTask task;

  /// Creates a [GuardedTaskResult].
  const GuardedTaskResult({
    required this.quote,
    required this.evaluation,
    required this.task,
  });
}

/// Error object attached to a failed [TaskRecord].
final class TaskError {
  /// Machine-readable error code, if present.
  final String? code;

  /// Human-readable error message.
  final String message;

  /// Creates a [TaskError].
  const TaskError({this.code, required this.message});

  /// Parses a [TaskError] from a JSON object.
  factory TaskError.fromJson(Map<String, Object?> json) {
    return TaskError(
      code: json['code'] as String?,
      message: (json['message'] as String?) ?? 'Task failed',
    );
  }
}

/// Task status and output record returned by `GET /v1/tasks/{taskId}`.
final class TaskRecord {
  static const Set<String> _terminalStates = <String>{
    'succeeded',
    'completed',
    'failed',
    'canceled',
    'cancelled',
    'expired',
  };

  /// Unique task identifier.
  final String taskId;

  /// Current task state.
  final String state;

  /// Whether billing settlement has completed.
  final bool settled;

  /// Settled USD cost string, if available.
  final String? cost;

  /// Output payload produced by the model, if available.
  final Object? output;

  /// Error details when [state] is `failed`, if present.
  final TaskError? error;

  /// Full raw JSON payload returned by the API.
  final Map<String, Object?> raw;

  /// Creates a [TaskRecord].
  const TaskRecord({
    required this.taskId,
    required this.state,
    required this.settled,
    this.cost,
    this.output,
    this.error,
    required this.raw,
  });

  /// Whether this task has reached a terminal state or has been settled.
  bool get isTerminal =>
      _terminalStates.contains(state.toLowerCase()) || settled;

  /// Parses a [TaskRecord] from a JSON object.
  factory TaskRecord.fromJson(Map<String, Object?> json) {
    final rawError = json['error'];
    return TaskRecord(
      taskId: (json['taskId'] as String?) ?? '',
      state: (json['state'] as String?) ?? '',
      settled: json['settled'] == true,
      cost: json['cost'] as String?,
      output: json['output'],
      error: rawError is Map<String, Object?>
          ? TaskError.fromJson(rawError)
          : null,
      raw: Map<String, Object?>.unmodifiable(json),
    );
  }
}
