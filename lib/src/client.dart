import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import 'errors.dart';
import 'models.dart';
import 'spend_guard.dart';

/// Official cross-platform Dart and Flutter client for the SparkRay API.
///
/// Works on all Dart targets (Android, iOS, Linux, macOS, Web, and Windows)
/// using `package:http` with direct USD pay-as-you-go metering and exact
/// `BigInt` nano-dollar spend guards.
///
/// Keep API keys on trusted backends or secure runtime storage; never bundle
/// production keys inside public client applications.
final class SparkRayClient {
  /// Default SparkRay API origin.
  static const String defaultBaseUrl = 'https://api.sparkray.ai';

  /// Current SDK version sent in the `User-Agent` header.
  static const String sdkVersion = '0.1.0';

  final String _apiKey;
  final String _baseUrl;
  final http.Client _httpClient;
  final bool _ownsHttpClient;

  /// Per-request timeout applied to HTTP calls.
  final Duration timeout;

  /// Normalized API base URL without a trailing slash.
  String get baseUrl => _baseUrl;

  /// Creates a new [SparkRayClient].
  ///
  /// Throws [SparkRayConfigurationException] if [apiKey] is blank.
  SparkRayClient({
    required String apiKey,
    Uri? baseUrl,
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 30),
  }) : _apiKey = apiKey.trim(),
       _baseUrl = _normalizeBaseUrl(baseUrl ?? Uri.parse(defaultBaseUrl)),
       _httpClient = httpClient ?? http.Client(),
       _ownsHttpClient = httpClient == null {
    if (_apiKey.isEmpty) {
      throw const SparkRayConfigurationException(
        'Missing SparkRay API key: pass a non-empty apiKey.',
      );
    }
  }

  /// Lists models available to the configured API key (`GET /v1/models`).
  ///
  /// This endpoint is free and read-only.
  Future<ModelListResponse> listModels() async {
    final json = await _requestJson('GET', '/v1/models');
    return ModelListResponse.fromJson(json);
  }

  /// Fetches metadata for a single model (`GET /v1/models/{modelId}`).
  Future<ModelInfo> getModel(String modelId) async {
    final encoded = _pathSegment(modelId);
    final json = await _requestJson('GET', '/v1/models/$encoded');
    return ModelInfo.fromJson(json);
  }

  /// Runs an OpenAI-compatible chat completion (`POST /v1/chat/completions`).
  Future<ChatCompletionResponse> chatCompletions({
    required String model,
    required List<ChatMessage> messages,
    double? temperature,
    int? maxTokens,
    bool? stream,
    Map<String, Object?>? extra,
  }) async {
    final payload = <String, Object?>{
      'model': model,
      'messages': messages.map((m) => m.toJson()).toList(growable: false),
      'temperature': ?temperature,
      'max_tokens': ?maxTokens,
      'stream': ?stream,
      ...?extra,
    };
    final json = await _requestJson(
      'POST',
      '/v1/chat/completions',
      body: payload,
    );
    return ChatCompletionResponse.fromJson(json);
  }

  /// Estimates the USD cost of a task without creating or reserving anything
  /// (`POST /api/v1/jobs/quote`).
  ///
  /// When [maxCostUsd] is supplied, validates [maxCostUsd] eagerly before
  /// making a network call and enforces the cap against the returned quote
  /// using exact `BigInt` nano-dollar math via [SpendGuard.evaluateQuote].
  Future<TaskQuote> quoteTask({
    required String model,
    Map<String, Object?> input = const <String, Object?>{},
    String? maxCostUsd,
  }) async {
    if (maxCostUsd != null) {
      final cap = SpendGuard.parseNanoUsd(maxCostUsd);
      if (cap == null || cap <= BigInt.zero) {
        throw SparkRayInvalidSpendCapException(maxCostUsd);
      }
    }

    final raw = await _requestJson(
      'POST',
      '/api/v1/jobs/quote',
      jobEnvelope: true,
      body: <String, Object?>{'model': model, 'input': input},
    );
    final data = raw['data'];
    final quoteJson = data is Map<String, Object?> ? data : raw;
    final quote = TaskQuote.fromJson(quoteJson);

    if (maxCostUsd != null) {
      SpendGuard.evaluateQuote(quote, maxCostUsd: maxCostUsd);
    }

    return quote;
  }

  /// Submits a paid asynchronous task (`POST /v1/tasks`).
  ///
  /// Automatically attaches a UUID v4 `Idempotency-Key` header when
  /// [idempotencyKey] is omitted, and forwards [expectedCost] when provided.
  Future<CreatedTask> createTask({
    required String model,
    Map<String, Object?> input = const <String, Object?>{},
    String? expectedCost,
    String? idempotencyKey,
  }) async {
    final key = (idempotencyKey != null && idempotencyKey.trim().isNotEmpty)
        ? idempotencyKey.trim()
        : _generateUuidV4();
    final payload = <String, Object?>{
      'model': model,
      'input': input,
      'expectedCost': ?expectedCost,
    };
    final json = await _requestJson(
      'POST',
      '/v1/tasks',
      body: payload,
      extraHeaders: <String, String>{'Idempotency-Key': key},
    );
    return CreatedTask.fromJson(json, fallbackIdempotencyKey: key);
  }

  /// Quotes a task, enforces [maxCostUsd] with exact `BigInt` nano-dollar
  /// math, and submits `POST /v1/tasks` with `expectedCost` set to the quoted
  /// USD amount.
  Future<GuardedTaskResult> createGuardedTask({
    required String model,
    Map<String, Object?> input = const <String, Object?>{},
    required String maxCostUsd,
    String? idempotencyKey,
  }) async {
    final cap = SpendGuard.parseNanoUsd(maxCostUsd);
    if (cap == null || cap <= BigInt.zero) {
      throw SparkRayInvalidSpendCapException(maxCostUsd);
    }

    final quote = await quoteTask(model: model, input: input);
    final evaluation = SpendGuard.evaluateQuote(quote, maxCostUsd: maxCostUsd);
    final task = await createTask(
      model: model,
      input: input,
      expectedCost: evaluation.amountUsd,
      idempotencyKey: idempotencyKey,
    );
    return GuardedTaskResult(quote: quote, evaluation: evaluation, task: task);
  }

  /// Fetches the current status and outputs of a task
  /// (`GET /v1/tasks/{taskId}`).
  Future<TaskRecord> getTask(String taskId) async {
    final encoded = _pathSegment(taskId);
    final json = await _requestJson('GET', '/v1/tasks/$encoded');
    return TaskRecord.fromJson(json);
  }

  /// Polls `GET /v1/tasks/{taskId}` until the task reaches a terminal state
  /// or [timeout] elapses.
  ///
  /// Throws [SparkRayTaskFailedException] if the task enters `failed`, and
  /// [SparkRayTimeoutException] if [timeout] expires first.
  Future<TaskRecord> waitForTask(
    String taskId, {
    Duration pollInterval = const Duration(seconds: 2),
    Duration timeout = const Duration(seconds: 120),
  }) async {
    final stopwatch = Stopwatch()..start();
    while (true) {
      final budget = timeout - stopwatch.elapsed;
      if (budget <= Duration.zero) {
        throw SparkRayTimeoutException(taskId);
      }
      final record = await getTask(taskId).timeout(
        budget,
        onTimeout: () => throw SparkRayTimeoutException(taskId),
      );
      if (record.isTerminal) {
        if (record.state.toLowerCase() == 'failed') {
          throw SparkRayTaskFailedException(
            record.taskId.isEmpty ? taskId : record.taskId,
            _redact(record.error?.message ?? 'Task failed'),
            record: record,
          );
        }
        return record;
      }

      if (stopwatch.elapsed >= timeout) {
        throw SparkRayTimeoutException(taskId);
      }

      final remaining = timeout - stopwatch.elapsed;
      final wait = pollInterval < remaining ? pollInterval : remaining;
      if (wait > Duration.zero) {
        await Future<void>.delayed(wait);
      }
    }
  }

  /// Closes the underlying HTTP client if it was created by this instance.
  void close() {
    if (_ownsHttpClient) {
      _httpClient.close();
    }
  }

  String _redact(String value) => value.replaceAll(_apiKey, '[redacted]');

  Future<Map<String, Object?>> _requestJson(
    String method,
    String path, {
    Map<String, Object?>? body,
    bool jobEnvelope = false,
    Map<String, String> extraHeaders = const <String, String>{},
  }) async {
    final uri = Uri.parse('$_baseUrl$path');
    final request = http.Request(method, uri);
    request.headers['Authorization'] = 'Bearer $_apiKey';
    request.headers['Accept'] = 'application/json';
    request.headers['User-Agent'] = 'sparkray-dart/$sdkVersion';
    request.headers.addAll(extraHeaders);

    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }

    final response = await _httpClient
        .send(request)
        .then(http.Response.fromStream)
        .timeout(timeout);
    late final headers = response.headers.map(
      (key, value) => MapEntry(key.toLowerCase(), value),
    );
    late final requestId =
        headers['x-sparkray-request-id'] ?? headers['x-request-id'];
    final parsed = _parseJsonSafe(response.body);

    final jobFailed =
        jobEnvelope &&
        parsed is Map<String, Object?> &&
        parsed.containsKey('code') &&
        parsed['code'].toString() != '200';
    if (response.statusCode < 200 || response.statusCode >= 300 || jobFailed) {
      final fallback = jobFailed
          ? 'Quote request failed'
          : 'HTTP ${response.statusCode}';
      throw SparkRayApiException(
        _redact(_extractErrorMessage(parsed) ?? fallback),
        statusCode: response.statusCode,
        requestId: requestId,
        body: parsed,
      );
    }

    if (parsed is Map<String, Object?>) {
      return parsed;
    }
    throw SparkRayApiException(
      'Expected JSON object response from SparkRay API.',
      statusCode: response.statusCode,
      requestId: requestId,
      body: parsed,
    );
  }

  static String _pathSegment(String id) {
    if (id.trim().isEmpty || id == '.' || id == '..') {
      throw const SparkRayConfigurationException(
        'Expected a non-empty path segment.',
      );
    }
    return Uri.encodeComponent(id);
  }

  static String _normalizeBaseUrl(Uri uri) {
    var text = uri.toString();
    while (text.endsWith('/')) {
      text = text.substring(0, text.length - 1);
    }
    if (text.isEmpty) {
      throw const SparkRayConfigurationException('baseUrl must not be empty.');
    }
    return text;
  }

  static Object? _parseJsonSafe(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return <String, Object?>{};
    try {
      return jsonDecode(trimmed);
    } on FormatException {
      return raw;
    }
  }

  static String? _extractErrorMessage(Object? parsed) {
    // Never use raw gateway pages as exception text.
    if (parsed is! Map<String, Object?>) return null;
    final error = parsed['error'];
    final detail = error is Map<String, Object?> ? error['message'] : error;
    for (final field in [detail, parsed['message'], parsed['msg']]) {
      if (field is String && field.trim().isNotEmpty) return field.trim();
    }
    return null;
  }

  static String _generateUuidV4() {
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;

    String hex(int start, int end) {
      final buf = StringBuffer();
      for (var i = start; i < end; i++) {
        buf.write(bytes[i].toRadixString(16).padLeft(2, '0'));
      }
      return buf.toString();
    }

    final a = hex(0, 4);
    final b = hex(4, 6);
    final c = hex(6, 8);
    final d = hex(8, 10);
    final e = hex(10, 16);
    return '$a-$b-$c-$d-$e';
  }
}
