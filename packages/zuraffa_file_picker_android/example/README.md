# zuraffa_file_picker_android example

Offline Flutter example verifying `ZuraffaFilePickerAndroid.registerWith()`
and mocked Storage Access Framework channel round-trips.

## Setup & Run

```sh
cd packages/zuraffa_file_picker_android/example
flutter pub get
dart format --output=none --set-exit-if-changed .
flutter analyze --fatal-infos
flutter test --concurrency=2 test/example_verification_test.dart
```

## Feature × Public Surface × Assertion

| REQ | Feature Area | Public Surface | Assertions |
| --- | ------------ | -------------- | ---------- |
| REQ-09 | Android adapter registration & channel | `ZuraffaFilePickerAndroid` | `registerWith()` swaps `ZuraffaFilePickerPlatform.instance` and registers `PickerHost.android` port on `filePickerPorts`; `image` routes to `document`; `saveFile`, `pickDirectory`, `unresolved_directory` error mapping |
