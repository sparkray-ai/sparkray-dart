# Contributing to `sparkray-dart`

Thank you for your interest in improving the official SparkRay Dart and Flutter SDK.

## Getting Started

```bash
dart pub get
dart format --output=none --set-exit-if-changed .
dart analyze --fatal-infos
dart test
dart pub publish --dry-run
```

## Guidelines

- Keep runtime dependencies minimal (`package:http` only) and avoid `dart:io` inside `lib/` so all six Dart/Flutter platforms remain supported.
- Keep all USD spend-cap math exact using `BigInt` nano-dollars (`SpendGuard`).
- Add offline `MockClient` unit tests in `test/` for every behavioral change.

## Security

Report security issues privately per [SECURITY.md](SECURITY.md).
