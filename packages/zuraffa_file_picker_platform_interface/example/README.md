# zuraffa_file_picker_platform_interface example

Pure-Dart runnable example verifying `zuraffa_file_picker_platform_interface`
and its `testing.dart` conformance surface with zero Flutter dependencies.

## Setup & Run

```sh
cd packages/zuraffa_file_picker_platform_interface/example
dart pub get
dart format --output=none --set-exit-if-changed .
dart analyze --fatal-infos
dart run
```

## Feature × Public Surface × Assertion

| REQ | Feature Area | Public Surface | Assertions |
| --- | ------------ | -------------- | ---------- |
| REQ-06 | Platform contract & wire vocabulary | `FilePickerWire`, `ZuraffaFilePickerPlatform`, `DefaultZuraffaFilePickerPlatform`, `FilePickerPlatformFailure` | All 14 wire constants, default dismissed fallback, `verifyToken` accepts subclass and rejects lookalike, instance swap/round-trip, typed failure metadata |
| REQ-07 | Conformance subject (pure Dart) | `FilePickerPlatformConformanceSubject` (`testing.dart` + main barrel) | Identical export from both barrels, `registerWith()`, `liveContext()`, `cancelledContext()`, `invoke()`, `liveResourceCount`, non-conforming `null` port check |

## Notes

`FilePickerWire` exposes string constants only (no encode/decode methods); wire
map decoding and malformed-field tolerance live in `MethodChannelFilePickerAdapter`
in `zuraffa_file_picker`.
