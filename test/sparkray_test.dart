import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sparkray/sparkray.dart';
import 'package:test/test.dart';

void main() {
  group('SparkRayClient configuration', () {
    test('rejects blank API key', () {
      expect(
        () => SparkRayClient(apiKey: '   '),
        throwsA(isA<SparkRayConfigurationException>()),
      );
    });

    test('normalizes trailing slashes on baseUrl', () {
      final client = SparkRayClient(
        apiKey: 'sk-sr-test',
        baseUrl: Uri.parse('https://api.sparkray.ai///'),
        httpClient: MockClient((_) async => http.Response('{}', 200)),
      );
      expect(client.baseUrl, 'https://api.sparkray.ai');
    });
  });

  group('SpendGuard BigInt nano-dollar math', () {
    test('parses exact wire decimal strings into nano-dollars', () {
      expect(SpendGuard.parseNanoUsd('0'), BigInt.zero);
      expect(SpendGuard.parseNanoUsd('1'), BigInt.from(1000000000));
      expect(SpendGuard.parseNanoUsd('0.05'), BigInt.from(50000000));
      expect(SpendGuard.parseNanoUsd('0.000000001'), BigInt.one);
      expect(
        SpendGuard.parseNanoUsd('12345.678901234'),
        BigInt.parse('12345678901234'),
      );
      expect(SpendGuard.parseNanoUsd('-0.01'), isNull);
      expect(SpendGuard.parseNanoUsd('0.1234567890'), isNull);
      expect(SpendGuard.parseNanoUsd('1e-5'), isNull);
      expect(SpendGuard.parseNanoUsd(''), isNull);
    });

    test('enforces nano-dollar boundary without floating-point drift', () {
      const quote = TaskQuote(
        amountUsd: '0.000000002',
        currency: 'USD',
        raw: <String, Object?>{'amountUsd': '0.000000002', 'currency': 'USD'},
      );
      final ok = SpendGuard.evaluateQuote(quote, maxCostUsd: '0.000000002');
      expect(ok.amountNanoUsd, BigInt.two);
      expect(ok.worstCaseNanoUsd, BigInt.two);

      expect(
        () => SpendGuard.evaluateQuote(quote, maxCostUsd: '0.000000001'),
        throwsA(isA<SparkRayBudgetExceededException>()),
      );
    });

    test('uses maxAmountUsd when higher than amountUsd', () {
      const quote = TaskQuote(
        amountUsd: '0.03',
        maxAmountUsd: '0.08',
        currency: 'USD',
        raw: <String, Object?>{
          'amountUsd': '0.03',
          'maxAmountUsd': '0.08',
          'currency': 'USD',
        },
      );
      expect(
        () => SpendGuard.evaluateQuote(quote, maxCostUsd: '0.05'),
        throwsA(
          isA<SparkRayBudgetExceededException>().having(
            (e) => e.worstCaseUsd,
            'worstCaseUsd',
            '0.08',
          ),
        ),
      );
    });

    test('fails closed on non-USD, missing, malformed, or zero quotes', () {
      const eurQuote = TaskQuote(
        amountUsd: '0.01',
        currency: 'EUR',
        raw: <String, Object?>{'amountUsd': '0.01', 'currency': 'EUR'},
      );
      expect(
        () => SpendGuard.evaluateQuote(eurQuote, maxCostUsd: '1'),
        throwsA(
          isA<SparkRayQuoteUnusableException>().having(
            (e) => e.reason,
            'reason',
            'unsupported_currency',
          ),
        ),
      );

      const missingQuote = TaskQuote(
        currency: 'USD',
        raw: <String, Object?>{'currency': 'USD'},
      );
      expect(
        () => SpendGuard.evaluateQuote(missingQuote, maxCostUsd: '1'),
        throwsA(
          isA<SparkRayQuoteUnusableException>().having(
            (e) => e.reason,
            'reason',
            'missing_amount',
          ),
        ),
      );

      const zeroQuote = TaskQuote(
        amountUsd: '0.00',
        currency: 'USD',
        raw: <String, Object?>{'amountUsd': '0.00', 'currency': 'USD'},
      );
      expect(
        () => SpendGuard.evaluateQuote(zeroQuote, maxCostUsd: '1'),
        throwsA(
          isA<SparkRayQuoteUnusableException>().having(
            (e) => e.reason,
            'reason',
            'non_positive_amount',
          ),
        ),
      );

      const malformedMax = TaskQuote(
        amountUsd: '0.01',
        maxAmountUsd: 'bad',
        currency: 'USD',
        raw: <String, Object?>{
          'amountUsd': '0.01',
          'maxAmountUsd': 'bad',
          'currency': 'USD',
        },
      );
      expect(
        () => SpendGuard.evaluateQuote(malformedMax, maxCostUsd: '1'),
        throwsA(
          isA<SparkRayQuoteUnusableException>().having(
            (e) => e.reason,
            'reason',
            'malformed_max_amount',
          ),
        ),
      );
    });
  });

  group('SparkRayClient endpoints', () {
    test('listModels and getModel send Bearer auth and parse data', () async {
      final seenPaths = <String>[];
      final mock = MockClient((request) async {
        expect(request.headers['Authorization'], 'Bearer sk-sr-test');
        expect(request.headers['Accept'], 'application/json');
        expect(
          request.headers['User-Agent'],
          'sparkray-dart/${SparkRayClient.sdkVersion}',
        );
        seenPaths.add(request.url.path);

        if (request.url.path == '/v1/models') {
          return http.Response(
            jsonEncode(<String, Object?>{
              'object': 'list',
              'data': <Map<String, Object?>>[
                <String, Object?>{
                  'id': 'openai/gpt-5-mini/chat',
                  'object': 'model',
                  'owned_by': 'openai',
                },
              ],
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode(<String, Object?>{
            'id': 'openai/gpt-5-mini/chat',
            'object': 'model',
          }),
          200,
        );
      });

      final client = SparkRayClient(apiKey: 'sk-sr-test', httpClient: mock);
      final list = await client.listModels();
      expect(list.object, 'list');
      expect(list.data.single.id, 'openai/gpt-5-mini/chat');

      final model = await client.getModel('openai/gpt-5-mini/chat');
      expect(model.id, 'openai/gpt-5-mini/chat');
      expect(seenPaths, <String>[
        '/v1/models',
        '/v1/models/openai%2Fgpt-5-mini%2Fchat',
      ]);
    });

    test('chatCompletions sends payload and parses choices and usage', () async {
      final mock = MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/v1/chat/completions');
        final body = jsonDecode(request.body) as Map<String, Object?>;
        expect(body['model'], 'openai/gpt-5-mini/chat');
        expect(body['temperature'], 0.2);
        expect(body['max_tokens'], 64);

        return http.Response(
          jsonEncode(<String, Object?>{
            'id': 'chatcmpl_123',
            'model': 'openai/gpt-5-mini/chat',
            'choices': <Map<String, Object?>>[
              <String, Object?>{
                'index': 0,
                'message': <String, Object?>{
                  'role': 'assistant',
                  'content': 'Hello from SparkRay.',
                },
                'finish_reason': 'stop',
              },
            ],
            'usage': <String, Object?>{
              'prompt_tokens': 8,
              'completion_tokens': 5,
              'total_tokens': 13,
            },
          }),
          200,
        );
      });

      final client = SparkRayClient(apiKey: 'sk-sr-test', httpClient: mock);
      final res = await client.chatCompletions(
        model: 'openai/gpt-5-mini/chat',
        messages: const <ChatMessage>[
          ChatMessage(role: 'user', content: 'Say hi'),
        ],
        temperature: 0.2,
        maxTokens: 64,
      );
      expect(res.id, 'chatcmpl_123');
      expect(res.choices.single.message.content, 'Hello from SparkRay.');
      expect(res.usage?.totalTokens, 13);
    });

    test('quoteTask unwraps data envelope and enforces maxCostUsd', () async {
      var calls = 0;
      final mock = MockClient((request) async {
        calls++;
        expect(request.url.path, '/api/v1/jobs/quote');
        return http.Response(
          jsonEncode(<String, Object?>{
            'data': <String, Object?>{
              'amountUsd': '0.04',
              'currency': 'USD',
            },
          }),
          200,
        );
      });

      final client = SparkRayClient(apiKey: 'sk-sr-test', httpClient: mock);

      // Invalid spend cap fails eagerly before making any HTTP call.
      await expectLater(
        () => client.quoteTask(model: 'm', maxCostUsd: '0'),
        throwsA(isA<SparkRayInvalidSpendCapException>()),
      );
      expect(calls, 0);

      final quote = await client.quoteTask(
        model: 'bytedance/seedream-5.5/text-to-image',
        input: const <String, Object?>{'prompt': 'graphite desk'},
        maxCostUsd: '0.05',
      );
      expect(quote.amountUsd, '0.04');
      expect(calls, 1);

      await expectLater(
        () => client.quoteTask(
          model: 'bytedance/seedream-5.5/text-to-image',
          maxCostUsd: '0.03',
        ),
        throwsA(isA<SparkRayBudgetExceededException>()),
      );
    });

    test('createTask sets UUID Idempotency-Key and expectedCost', () async {
      final uuidRegex = RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      );
      String? capturedKey;

      final mock = MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/v1/tasks');
        capturedKey = request.headers['Idempotency-Key'];
        final body = jsonDecode(request.body) as Map<String, Object?>;
        expect(body['expectedCost'], '0.04');

        return http.Response(
          jsonEncode(<String, Object?>{
            'taskId': 'tsk_abc',
            'state': 'queued',
            'estimatedCost': '0.04',
          }),
          200,
        );
      });

      final client = SparkRayClient(apiKey: 'sk-sr-test', httpClient: mock);
      final task = await client.createTask(
        model: 'bytedance/seedream-5.5/text-to-image',
        input: const <String, Object?>{'prompt': 'paper boat'},
        expectedCost: '0.04',
      );
      expect(capturedKey, isNotNull);
      expect(uuidRegex.hasMatch(capturedKey!), isTrue);
      expect(task.taskId, 'tsk_abc');
      expect(task.idempotencyKey, capturedKey);
    });

    test('createGuardedTask aborts before POST /v1/tasks over budget', () async {
      var taskCalls = 0;
      final mock = MockClient((request) async {
        if (request.url.path == '/api/v1/jobs/quote') {
          return http.Response(
            jsonEncode(<String, Object?>{
              'amountUsd': '0.12',
              'currency': 'USD',
            }),
            200,
          );
        }
        taskCalls++;
        return http.Response('{}', 200);
      });

      final client = SparkRayClient(apiKey: 'sk-sr-test', httpClient: mock);
      await expectLater(
        () => client.createGuardedTask(
          model: 'bytedance/seedream-5.5/text-to-image',
          maxCostUsd: '0.05',
        ),
        throwsA(isA<SparkRayBudgetExceededException>()),
      );
      expect(taskCalls, 0);
    });

    test('createGuardedTask submits with quoted expectedCost', () async {
      final mock = MockClient((request) async {
        if (request.url.path == '/api/v1/jobs/quote') {
          return http.Response(
            jsonEncode(<String, Object?>{
              'amountUsd': '0.03',
              'currency': 'USD',
            }),
            200,
          );
        }
        expect(request.url.path, '/v1/tasks');
        expect(request.headers['Idempotency-Key'], 'custom-key-1');
        final body = jsonDecode(request.body) as Map<String, Object?>;
        expect(body['expectedCost'], '0.03');
        return http.Response(
          jsonEncode(<String, Object?>{
            'taskId': 'tsk_guarded',
            'state': 'queued',
            'estimatedCost': '0.03',
          }),
          200,
        );
      });

      final client = SparkRayClient(apiKey: 'sk-sr-test', httpClient: mock);
      final result = await client.createGuardedTask(
        model: 'bytedance/seedream-5.5/text-to-image',
        input: const <String, Object?>{'prompt': 'solar line'},
        maxCostUsd: '0.05',
        idempotencyKey: 'custom-key-1',
      );
      expect(result.evaluation.amountUsd, '0.03');
      expect(result.task.taskId, 'tsk_guarded');
      expect(result.task.idempotencyKey, 'custom-key-1');
    });

    test('waitForTask polls until succeeded, handles failure & timeout', () async {
      var pollCount = 0;
      final successClient = SparkRayClient(
        apiKey: 'sk-sr-test',
        httpClient: MockClient((request) async {
          expect(request.url.path, '/v1/tasks/tsk_1');
          pollCount++;
          if (pollCount < 3) {
            return http.Response(
              jsonEncode(<String, Object?>{
                'taskId': 'tsk_1',
                'state': 'running',
                'settled': false,
              }),
              200,
            );
          }
          return http.Response(
            jsonEncode(<String, Object?>{
              'taskId': 'tsk_1',
              'state': 'succeeded',
              'settled': true,
              'cost': '0.03',
              'output': <String, Object?>{
                'url': 'https://cdn.sparkray.ai/out.png',
              },
            }),
            200,
          );
        }),
      );

      final done = await successClient.waitForTask(
        'tsk_1',
        pollInterval: const Duration(milliseconds: 5),
        timeout: const Duration(seconds: 2),
      );
      expect(pollCount, 3);
      expect(done.state, 'succeeded');
      expect(done.cost, '0.03');

      final failedClient = SparkRayClient(
        apiKey: 'sk-sr-test',
        httpClient: MockClient((_) async {
          return http.Response(
            jsonEncode(<String, Object?>{
              'taskId': 'tsk_fail',
              'state': 'failed',
              'settled': true,
              'error': <String, Object?>{'message': 'Invalid aspect ratio'},
            }),
            200,
          );
        }),
      );
      await expectLater(
        () => failedClient.waitForTask(
          'tsk_fail',
          pollInterval: const Duration(milliseconds: 5),
        ),
        throwsA(
          isA<SparkRayTaskFailedException>().having(
            (e) => e.message,
            'message',
            contains('Invalid aspect ratio'),
          ),
        ),
      );

      final slowClient = SparkRayClient(
        apiKey: 'sk-sr-test',
        httpClient: MockClient((_) async {
          return http.Response(
            jsonEncode(<String, Object?>{
              'taskId': 'tsk_slow',
              'state': 'running',
              'settled': false,
            }),
            200,
          );
        }),
      );
      await expectLater(
        () => slowClient.waitForTask(
          'tsk_slow',
          pollInterval: const Duration(milliseconds: 10),
          timeout: const Duration(milliseconds: 25),
        ),
        throwsA(isA<SparkRayTimeoutException>()),
      );
    });

    test('surfaces structured API errors with status and requestId', () async {
      final client = SparkRayClient(
        apiKey: 'sk-sr-test',
        httpClient: MockClient((_) async {
          return http.Response(
            jsonEncode(<String, Object?>{
              'error': <String, Object?>{'message': 'Invalid API key'},
            }),
            401,
            headers: const <String, String>{'x-request-id': 'req_401'},
          );
        }),
      );

      await expectLater(
        client.listModels,
        throwsA(
          isA<SparkRayApiException>()
              .having((e) => e.statusCode, 'statusCode', 401)
              .having((e) => e.requestId, 'requestId', 'req_401')
              .having((e) => e.message, 'message', 'Invalid API key'),
        ),
      );
    });
  });
}
