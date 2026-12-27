# SparkRay Dart & Flutter SDK (`sparkray`)

Official Dart and Flutter SDK for [SparkRay](https://sparkray.ai) — run image, video, audio, and language models behind one API with direct USD pay-as-you-go metering.

- [Website](https://sparkray.ai) · [Documentation](https://sparkray.ai/docs) · [Models](https://sparkray.ai/models) · [Status](https://status.sparkray.ai)
- Minimal dependency surface (`package:http` only) and full 6-platform support (Android, iOS, Linux, macOS, Web, Windows).
- Exact `BigInt` nano-dollar (`10^-9` USD) spend-cap validation before paid task submission.
- Automatic RFC 4122 UUID v4 `Idempotency-Key` headers and `expectedCost` forwarding on `POST /v1/tasks`.

## Installation

Add `sparkray` to your `pubspec.yaml`:

```bash
dart pub add sparkray
```

Or for Flutter projects:

```bash
flutter pub add sparkray
```

## Quick Start

Create an API key in the [SparkRay Console](https://sparkray.ai/console/keys). Keep production keys on trusted server environments or secure runtime storage — never bundle keys inside public client apps.

### 1. List Models (Free)

```dart
import 'package:sparkray/sparkray.dart';

Future<void> main() async {
  final client = SparkRayClient(apiKey: 'sk-sr-...');
  try {
    final models = await client.listModels();
    for (final model in models.data.take(10)) {
      print(model.id);
    }
  } finally {
    client.close();
  }
}
```

### 2. Quote and Run with a `BigInt` Nano-Dollar USD Spend Cap

```dart
final guarded = await client.createGuardedTask(
  model: 'bytedance/seedream-5.5/text-to-image',
  input: const <String, Object?>{
    'prompt': 'a paper boat on a graphite desk',
  },
  maxCostUsd: '0.05',
);

final record = await client.waitForTask(guarded.task.taskId);
print('Settled for ${record.cost} USD');
```

Or quote and submit in separate steps:

```dart
final quote = await client.quoteTask(
  model: 'bytedance/seedream-5.5/text-to-image',
  input: const <String, Object?>{'prompt': 'a paper boat on a graphite desk'},
  maxCostUsd: '0.05',
);

final created = await client.createTask(
  model: 'bytedance/seedream-5.5/text-to-image',
  input: const <String, Object?>{'prompt': 'a paper boat on a graphite desk'},
  expectedCost: quote.amountUsd,
);
```

### 3. OpenAI-Compatible Chat Completions

```dart
final completion = await client.chatCompletions(
  model: 'openai/gpt-5-mini/chat',
  messages: const <ChatMessage>[
    ChatMessage(role: 'user', content: 'Write a haiku about Dart.'),
  ],
);
print(completion.choices.first.message.content);
```

## Development

```bash
dart pub get
dart format --output=none --set-exit-if-changed .
dart analyze --fatal-infos
dart test
dart pub publish --dry-run
```

## License

MIT — see [LICENSE](LICENSE).
