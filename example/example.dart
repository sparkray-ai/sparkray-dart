import 'package:sparkray/sparkray.dart';

/// Demonstrates listing models, running chat completions, quoting with an
/// exact `BigInt` nano-dollar spend cap, and polling a task to settlement.
Future<void> main() async {
  const apiKey = String.fromEnvironment('SPARKRAY_API_KEY');
  if (apiKey.isEmpty) {
    print(
      'Run with: dart run -DSPARKRAY_API_KEY=sk-sr-... example/example.dart',
    );
    return;
  }

  final client = SparkRayClient(apiKey: apiKey);
  try {
    // 1. List models (free, read-only).
    final models = await client.listModels();
    print('Available models: ${models.data.length}');

    // 2. Quote with an exact BigInt nano-dollar USD spend guard (free).
    final quote = await client.quoteTask(
      model: 'bytedance/seedream-5.5/text-to-image',
      input: const <String, Object?>{
        'prompt': 'a paper boat on a graphite desk',
      },
      maxCostUsd: '0.05',
    );
    print('Quoted cost: ${quote.amountUsd} USD');

    // 3. Submit with Idempotency-Key + expectedCost and wait for settlement.
    final created = await client.createTask(
      model: 'bytedance/seedream-5.5/text-to-image',
      input: const <String, Object?>{
        'prompt': 'a paper boat on a graphite desk',
      },
      expectedCost: quote.amountUsd,
    );
    final settled = await client.waitForTask(created.taskId);
    print('Task ${settled.taskId} settled for ${settled.cost} USD');

    // 4. OpenAI-compatible chat completion.
    final completion = await client.chatCompletions(
      model: 'openai/gpt-5-mini/chat',
      messages: const <ChatMessage>[
        ChatMessage(role: 'user', content: 'Write a haiku about Dart.'),
      ],
    );
    print(completion.choices.first.message.content);
  } finally {
    client.close();
  }
}
