# zuraffa_file_picker_macos example

Offline Flutter example verifying `ZuraffaFilePickerMacOS.registerWith()` and
mocked `NSOpenPanel` / `NSSavePanel` channel round-trips.

## Setup & Run

```sh
cd packages/zuraffa_file_picker_macos/example
flutter pub get
dart format --output=none --set-exit-if-changed .
flutter analyze --fatal-infos
flutter test --concurrency=2 test/example_verification_test.dart
```

## Feature × Public Surface × Assertion

| REQ | Feature Area | Public Surface | Assertions |
| --- | ------------ | -------------- | ---------- |
| REQ-09 | macOS adapter registration & channel | `ZuraffaFilePickerMacOS` | `registerWith()` swaps `ZuraffaFilePickerPlatform.instance` and registers `PickerHost.macos` port on `filePickerPorts`; `video` routes to `document`; `saveFile` and `pickDirectory` round-trip |
