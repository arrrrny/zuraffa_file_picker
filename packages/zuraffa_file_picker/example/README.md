# example

The `zuraffa_file_picker` demonstrator: a Flutter host app that exercises
every `FilePickerPort` operation through the package's public
`FilePickerService` API.

- **Live OS mode** (default) — the platform-registered stack, i.e. the real
  method-channel platform adapters on Android, iOS, and macOS. Every
  button opens the actual system picker.
- **Simulator mode** — the same UI over the package's pure-Dart
  `InMemoryFilePickerAdapter`, with producer-side seam buttons to stage
  outcomes (1 file, 3 files, a save path, a directory, or a plain
  cancellation) no real dialog would ever hand you.

Every panel feeds the flow log at the bottom; errors surface verbatim in
a banner (the typed `missing_allowed_extensions` failure comes straight
from the service — a `channel-error` here would prove a missing native
half).

## Setup & Run

```sh
# From repository root (resolves workspace siblings automatically)
flutter pub get

# Run interactive app
cd packages/zuraffa_file_picker/example
flutter run -d macos   # or an Android emulator / iOS simulator
```

## Headless Verification

```sh
cd packages/zuraffa_file_picker/example
dart format --output=none --set-exit-if-changed .
flutter analyze --fatal-infos
flutter test --concurrency=2
```

Integration test on a real OS (proves federated plugin registration without
opening any dialog):

```sh
flutter test integration_test/wiring_test.dart -d macos
```

## Feature × Public Surface × Assertion

| REQ | Feature Area | Public Surface | Assertions |
| --- | ------------ | -------------- | ---------- |
| REQ-01 | Domain types & `PickedFile` archetype | `FileType`, `FilePickOptions`, `FilePickResult`, `FileSaveOptions`, `PickedFile`, `PickedFileCopyWith`, `PickedFileLenses`, `PickedFileFields`, `PickedFilePatch`, `PickedFileMockData`, `PickedFileWireFixtures` | Wire/JSON round-trip, `copyWith` clearing `mimeType`, equality/hashCode, all 6 `FileType` values, corrupt wire maps yield `BoundaryErr` |
| REQ-02 | Picker source routing | `PickerHost`, `PickerSource`, `PickerSourceRouter` | Full `PickerHost` × `FileType` × `PickerSource` matrix; photo-library extension helpers |
| REQ-03 | Port, use case, registry & service | `FilePickerPort`, `PickFilesUseCase`, `FilePickerService`, `filePickerPorts`, `registerFilePickerPlatformPort`, `defaultFilePickerPort` | Default fallback, registry registration & reset, `missing_allowed_extensions` failure, cancelled `ZfaContext` |
| REQ-04 | Module composition & lifecycle | `FilePickerModule` | `id`, `dependsOn`, `registerDescriptors`, `start`, idempotent `stop`, constructor-injected port precedence |
| REQ-05 | Data adapters & error mapping | `InMemoryFilePickerAdapter`, `MethodChannelFilePickerAdapter`, `mapPlatformError` | Staged outcomes, malformed descriptor tolerance, `mapPlatformError` branches (incl. `io_error` vs `ios_error` guard) |
| REQ-06 | Platform interface contract | `FilePickerWire`, `ZuraffaFilePickerPlatform`, `DefaultZuraffaFilePickerPlatform`, `FilePickerPlatformFailure` | Default fallback, token check rejecting lookalike (also verified standalone in `zuraffa_file_picker_platform_interface/example`) |
| REQ-07 | Conformance suite | `FilePickerPlatformConformanceSubject` (`testing.dart` + main barrel) | Barrel identity, live/cancelled context invocation |
| REQ-08 | Shared MethodChannel client | `MethodChannelZuraffaFilePicker` | Offline `pickFiles`, `PlatformException` & `MissingPluginException` mapping (also verified standalone in `zuraffa_file_picker_method_channel/example`) |
| REQ-09 | Endorsed platform siblings | `ZuraffaFilePickerAndroid`, `ZuraffaFilePickerIOS`, `ZuraffaFilePickerMacOS` | `registerWith()` host pinning and offline round-trip (also verified standalone in each sibling's `example/`) |
| REQ-10 | Pub.dev hygiene & full-flow UI | `FilePickerApp`, `example/pubspec.yaml`, sibling `example/` suites | Aligned `zuraffa_core: ^8.0.0-dev.58`, all 3 panels render and execute simulator flow |

## Known Gaps & Workarounds

- **[arrrrny/zuraffa_file_picker#40](https://github.com/arrrrny/zuraffa_file_picker/issues/40)** (`REQ-05`): `mapPlatformError()` matches `normalized.contains('missing')` too broadly, rewriting `missing_allowed_extensions` to `code: 'unavailable'` instead of preserving the vendor code. Tracked in [`.workarounds/map-platform-error-missing-substring/workaround.md`](../../../.workarounds/map-platform-error-missing-substring/workaround.md).

## Platform notes

- **Android** — the Storage Access Framework needs no permissions; the
  example's `android/app/build.gradle.kts` raises `minSdk` to 23 (the
  plugin's floor).
- **iOS 14+** — no permission strings needed; the system document picker
  grants access to the files the user selects.
- **macOS 11+** — sandboxed apps work out of the box for user-selected
  files: `macos/Runner/*.entitlements` carries
  `com.apple.security.files.user-selected.read-only` and `.read-write`
  (the latter for save flows).
- On Android, `pickDirectory` resolves only primary-storage trees to a
  filesystem path; other providers fail with `unresolved_directory`.
