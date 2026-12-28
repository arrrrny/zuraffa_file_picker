# zuraffa_file_picker_method_channel example

Offline Flutter example verifying the shared `MethodChannelZuraffaFilePicker`
client with `TestDefaultBinaryMessengerBinding` mock handlers.

## Setup & Run

```sh
cd packages/zuraffa_file_picker_method_channel/example
flutter pub get
dart format --output=none --set-exit-if-changed .
flutter analyze --fatal-infos
flutter test --concurrency=2 test/example_verification_test.dart
```

## Feature × Public Surface × Assertion

| REQ | Feature Area | Public Surface | Assertions |
| --- | ------------ | -------------- | ---------- |
| REQ-08 | Shared MethodChannel client | `MethodChannelZuraffaFilePicker` | Single/multiple/custom/canceled `pickFiles`, `saveFile`, `pickDirectory`, `PlatformException` (`unresolved_directory`, `generic_error` with `null` message), `MissingPluginException` (`unavailable`) |
