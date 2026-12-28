# zuraffa_file_picker_ios example

Offline Flutter example verifying `ZuraffaFilePickerIOS.registerWith()`,
`PHPickerViewController` photo-library routing, and mocked document picker
channel round-trips.

## Setup & Run

```sh
cd packages/zuraffa_file_picker_ios/example
flutter pub get
dart format --output=none --set-exit-if-changed .
flutter analyze --fatal-infos
flutter test --concurrency=2 test/example_verification_test.dart
```

## Feature × Public Surface × Assertion

| REQ | Feature Area | Public Surface | Assertions |
| --- | ------------ | -------------- | ---------- |
| REQ-09 | iOS adapter registration & routing | `ZuraffaFilePickerIOS` | `registerWith()` swaps `ZuraffaFilePickerPlatform.instance` and registers `PickerHost.ios` port on `filePickerPorts`; `media` routes to `photoLibrary` (HEIC descriptor); `custom` PDF routes to `document`; `saveFile` and `pickDirectory` round-trip |
