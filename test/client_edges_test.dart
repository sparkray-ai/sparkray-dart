import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sparkray/sparkray.dart';
import 'package:test/test.dart';

const _marker = 'private-test-marker';

SparkRayClient _client(Future<http.Response> Function(http.Request) handler) {
  final transport = MockClient(handler);
  addTearDown(transport.close);
  return SparkRayClient(
    apiKey: _marker,
    baseUrl: Uri.parse('https://example.test/proxy///'),
    httpClient: transport,
  );
}

void main() {
  test('task IDs remain a single segment under the base path', () async {
    final client = _client((request) async {
      expect(request.url.path, '/proxy/v1/tasks/a%2Fb%20%2B%25%3F%23');
      expect(request.url.hasQuery, isFalse);
      expect(request.url.hasFragment, isFalse);
      return http.Response('{"taskId":"t","state":"running"}', 200);
    });
    expect((await client.getTask('a/b +%?#')).state, 'running');
  });

  test('blank and dot segments are rejected before dispatch', () async {
    final client = _client((_) async => fail('Unexpected HTTP request'));
    for (final id in [' ', '.', '..']) {
      await expectLater(
        client.getTask(id),
        throwsA(isA<SparkRayConfigurationException>()),
      );
      await expectLater(
        client.getModel(id),
        throwsA(isA<SparkRayConfigurationException>()),
      );
    }
  });

  test(
    'a rejected quote cannot authorize a paid task using stale data',
    () async {
      final paths = <String>[];
      final client = _client((request) async {
        paths.add(request.url.path);
        return http.Response(
          jsonEncode({
            'code': 429,
            'msg': 'try later',
            'data': {'amountUsd': '0.01', 'currency': 'USD'},
          }),
          200,
        );
      });
      await expectLater(
        client.createGuardedTask(model: 'm', maxCostUsd: '0.10'),
        throwsA(
          isA<SparkRayApiException>().having(
            (e) => e.message,
            'message',
            'try later',
          ),
        ),
      );
      expect(paths, ['/proxy/api/v1/jobs/quote']);
    },
  );

  test('an ambiguous paid request is sent once with the caller key', () async {
    final keys = <String?>[];
    final client = _client((request) async {
      keys.add(request.headers['Idempotency-Key']);
      return http.Response(
        '<html>private details</html>',
        503,
        headers: {'X-SparkRay-Request-Id': 'r503'},
      );
    });
    await expectLater(
      client.createTask(model: 'm', idempotencyKey: '  replay-7  '),
      throwsA(
        isA<SparkRayApiException>()
            .having((e) => e.statusCode, 'status', 503)
            .having((e) => e.requestId, 'request ID', 'r503')
            .having((e) => e.message, 'message', 'HTTP 503'),
      ),
    );
    expect(keys, ['replay-7']);
  });

  test('a structured HTTP error redacts echoed authorization', () async {
    final client = _client((request) async {
      return http.Response(
        jsonEncode({
          'error': {'message': 'rejected ${request.headers['Authorization']}'},
        }),
        403,
      );
    });
    await expectLater(
      client.listModels(),
      throwsA(
        isA<SparkRayApiException>()
            .having((e) => e.statusCode, 'status', 403)
            .having((e) => e.message, 'context', contains('rejected'))
            .having(
              (e) => e.toString(),
              'diagnostics',
              isNot(contains(_marker)),
            ),
      ),
    );
  });

  test(
    'a non-object success is a protocol error with request context',
    () async {
      final client = _client(
        (_) async =>
            http.Response('[]', 200, headers: {'x-request-id': 'r200'}),
      );
      await expectLater(
        client.listModels(),
        throwsA(
          isA<SparkRayApiException>()
              .having((e) => e.statusCode, 'status', 200)
              .having((e) => e.requestId, 'request ID', 'r200'),
        ),
      );
    },
  );

  test('an expired wait never dispatches another poll', () async {
    var calls = 0;
    final client = _client((_) async {
      calls++;
      return http.Response('{"taskId":"t","state":"running"}', 200);
    });
    await expectLater(
      client.waitForTask('t', timeout: Duration.zero),
      throwsA(
        isA<SparkRayTimeoutException>().having((e) => e.taskId, 'task ID', 't'),
      ),
    );
    expect(calls, 0);
  });

  test('the wait deadline also covers a pending response', () async {
    final pending = Completer<http.Response>();
    final client = _client((_) => pending.future);
    try {
      await expectLater(
        client
            .waitForTask('t', timeout: const Duration(milliseconds: 30))
            .timeout(const Duration(seconds: 2)),
        throwsA(isA<SparkRayTimeoutException>()),
      );
    } finally {
      pending.complete(
        http.Response('{"taskId":"t","state":"succeeded"}', 200),
      );
    }
  });

  test('failed task diagnostics redact the key and keep the task ID', () async {
    final client = _client((_) async {
      return http.Response(
        jsonEncode({
          'taskId': 't',
          'state': 'failed',
          'error': {'message': 'rejected $_marker'},
        }),
        200,
      );
    });
    await expectLater(
      client.waitForTask('t'),
      throwsA(
        isA<SparkRayTaskFailedException>()
            .having((e) => e.taskId, 'task ID', 't')
            .having(
              (e) => e.toString(),
              'diagnostics',
              isNot(contains(_marker)),
            ),
      ),
    );
  });
}
