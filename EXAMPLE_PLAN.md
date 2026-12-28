---
schema_version: 1
repo: arrrrny/zuraffa_file_picker
layout: federated-plugin
primary_package: zuraffa_file_picker@8.0.0-dev.66
generated_from_commit: 1a87563
existing_example_status: partial
packages:
  - name: zuraffa_file_picker
    path: packages/zuraffa_file_picker
    kind: flutter
    example_dir: packages/zuraffa_file_picker/example
    entrypoint: packages/zuraffa_file_picker/example/lib/main.dart
  - name: zuraffa_file_picker_platform_interface
    path: packages/zuraffa_file_picker_platform_interface
    kind: dart
    example_dir: packages/zuraffa_file_picker_platform_interface/example
    entrypoint: packages/zuraffa_file_picker_platform_interface/example/bin/zuraffa_file_picker_platform_interface_example.dart
  - name: zuraffa_file_picker_method_channel
    path: packages/zuraffa_file_picker_method_channel
    kind: flutter
    example_dir: packages/zuraffa_file_picker_method_channel/example
    entrypoint: packages/zuraffa_file_picker_method_channel/example/lib/main.dart
  - name: zuraffa_file_picker_android
    path: packages/zuraffa_file_picker_android
    kind: flutter
    example_dir: packages/zuraffa_file_picker_android/example
    entrypoint: packages/zuraffa_file_picker_android/example/lib/main.dart
  - name: zuraffa_file_picker_ios
    path: packages/zuraffa_file_picker_ios
    kind: flutter
    example_dir: packages/zuraffa_file_picker_ios/example
    entrypoint: packages/zuraffa_file_picker_ios/example/lib/main.dart
  - name: zuraffa_file_picker_macos
    path: packages/zuraffa_file_picker_macos
    kind: flutter
    example_dir: packages/zuraffa_file_picker_macos/example
    entrypoint: packages/zuraffa_file_picker_macos/example/lib/main.dart
total_requirements: 10
---

# Example Plan — zuraffa_file_picker

## 1. Package Mission, Ecosystem Role & Repo Rules

- **Mission**: Typed file picking (`pickFiles`, `saveFile`, `pickDirectory`) for the Zuraffa ecosystem behind a pure-Dart `FilePickerPort` with an in-memory default simulator, source routing (`PickerSourceRouter`), shared MethodChannel client, conformance suite (`testing.dart`), and federated Android (SAF), iOS (`UIDocumentPickerViewController` + `PHPickerViewController`), and macOS (`NSOpenPanel` / `NSSavePanel`) adapters.
- **Ecosystem role**: Federated plugin family built on `zuraffa_core` (v8 kernel), `zorphy`, and `zorphy_annotation`. Ships mono-versioned at `8.0.0-dev.66` in a single pub workspace (`resolution: workspace`).
- **Package & barrel inventory**:
  - `zuraffa_file_picker` (`packages/zuraffa_file_picker`) — barrel `zuraffa_file_picker.dart` (24 symbols: 18 primary, 6 Zorphy companions under parent `PickedFile`).
  - `zuraffa_file_picker_platform_interface` (`packages/zuraffa_file_picker_platform_interface`) — barrels `zuraffa_file_picker_platform_interface.dart` (5 primary symbols, also re-exports `testing.dart`) and `testing.dart` (1 primary symbol: `FilePickerPlatformConformanceSubject`).
  - `zuraffa_file_picker_method_channel` (`packages/zuraffa_file_picker_method_channel`) — barrel `zuraffa_file_picker_method_channel.dart` (1 primary symbol: `MethodChannelZuraffaFilePicker`).
  - `zuraffa_file_picker_android` (`packages/zuraffa_file_picker_android`) — barrel `zuraffa_file_picker_android.dart` (1 primary symbol: `ZuraffaFilePickerAndroid`).
  - `zuraffa_file_picker_ios` (`packages/zuraffa_file_picker_ios`) — barrel `zuraffa_file_picker_ios.dart` (1 primary symbol: `ZuraffaFilePickerIOS`).
  - `zuraffa_file_picker_macos` (`packages/zuraffa_file_picker_macos`) — barrel `zuraffa_file_picker_macos.dart` (1 primary symbol: `ZuraffaFilePickerMacOS`).
  - No CLI executables (`bin/` is empty across all packages).
- **Mandatory repo rules** (from `AGENTS.md` and `~/.agents/AGENTS.md`):
  - Zorphy/zfa CLI generation rule: never hand-write `$Entity` specs or hand-edit `picked_file.zorphy.dart`.
  - Misfire rule: stop immediately on any failure, file an issue (`arrrrny/zuraffa` for framework misfires, `arrrrny/zuraffa_file_picker` for repo misfires), apply a minimal documented workaround linking the issue, and continue.
  - Typed `Result` APIs only; dialog cancellation yields an empty result / `null` path, never an exception.
  - Test concurrency cap: `flutter test --concurrency=2` and `dart test -j 2`.
  - Local CI: `./scripts/local_ci.sh`.
  - Spelling rule: GitHub owner is `arrrrny` (exactly four `r`s).

## 2. Current Example Audit & Pub.dev Compliance Gap

The app-facing package ships a rich 1,158-line Flutter demonstrator (`packages/zuraffa_file_picker/example/`, 11 Dart files including `integration_test/wiring_test.dart` and `test/file_picker_flow_test.dart`). The workspace root and all 5 sibling packages contain only `README.md` stubs with 0 Dart files and no `pubspec.yaml`.

| Check | Current State | Required Target | Gap? |
| ----- | ------------- | --------------- | ---- |
| Example directory location | `packages/zuraffa_file_picker/example/` exists; root `example/` and all 5 sibling `example/` dirs contain only `README.md` | Pub.dev-discoverable runnable `example/` inside each publishable package | Yes |
| `example/pubspec.yaml` | Present in `packages/zuraffa_file_picker/example/` (`name: example`, `publish_to: 'none'`, `resolution: workspace`, stale `zuraffa_core: ^8.0.0-dev.51` vs `8.0.0-dev.66`, hosted caret constraints instead of `path:` deps despite comment); missing in all 5 siblings | `publish_to: none` + aligned `zuraffa_core` + local path resolution documented accurately | Yes |
| `example/README.md` | Rich README in `packages/zuraffa_file_picker/example/` (root `README.md` Adoption status still mentions stale `7.3.0`); sibling READMEs are stubs | Full feature x surface x assertion table covering all uncovered symbols + accurate versions | Yes |
| Entrypoint (`lib/main.dart` or `bin/<pkg>_example.dart`) | 11 Dart files (1,158 lines) in `packages/zuraffa_file_picker/example/`; 0 Dart lines in all 5 siblings | Self-verifying runnable demo exiting non-zero on failure for every package | Yes |
| Headless verification test (Flutter/plugins) | `test/file_picker_flow_test.dart` covers 10/18 primary symbols; missing `example/test/example_verification_test.dart` | `example/test/example_verification_test.dart` passing under `flutter test --concurrency=2` | Yes |
| Primary API coverage | 10 / 27 unique primary symbols covered across all 6 packages (10 / 18 in `zuraffa_file_picker`, 0 / 9 across siblings) | 100% of primary domain, router, module, conformance, method-channel, and platform symbols | Yes |

### Federated Sibling Coverage Status

| Publishable Package | Path | `example_dir` | Current Files | Covered / Primary | Verification Mode |
| ------------------- | ---- | ------------- | ------------- | ----------------- | ----------------- |
| `zuraffa_file_picker` | `packages/zuraffa_file_picker` | `packages/zuraffa_file_picker/example` | `pubspec.yaml`, `README.md`, 11 Dart files (1,158 lines) | 10 / 18 | `flutter test --concurrency=2` |
| `zuraffa_file_picker_platform_interface` | `packages/zuraffa_file_picker_platform_interface` | `packages/zuraffa_file_picker_platform_interface/example` | `README.md` only | 0 / 5 (incl. re-exported `testing.dart`) | Pure-Dart `dart run` |
| `zuraffa_file_picker_method_channel` | `packages/zuraffa_file_picker_method_channel` | `packages/zuraffa_file_picker_method_channel/example` | `README.md` only | 0 / 1 | `flutter test --concurrency=2` with `TestDefaultBinaryMessengerBinding` |
| `zuraffa_file_picker_android` | `packages/zuraffa_file_picker_android` | `packages/zuraffa_file_picker_android/example` | `README.md` only | 0 / 1 | `flutter test --concurrency=2` with `TestDefaultBinaryMessengerBinding` |
| `zuraffa_file_picker_ios` | `packages/zuraffa_file_picker_ios` | `packages/zuraffa_file_picker_ios/example` | `README.md` only | 0 / 1 | `flutter test --concurrency=2` with `TestDefaultBinaryMessengerBinding` |
| `zuraffa_file_picker_macos` | `packages/zuraffa_file_picker_macos` | `packages/zuraffa_file_picker_macos/example` | `README.md` only | 0 / 1 | `flutter test --concurrency=2` with `TestDefaultBinaryMessengerBinding` |

### Already Covered vs Missing in `packages/zuraffa_file_picker/example`

- **Already covered** (10 primary symbols): `InMemoryFilePickerAdapter`, `MethodChannelFilePickerAdapter`, `FileType`, `FilePickOptions`, `FilePickResult`, `FileSaveOptions`, `PickedFile`, `FilePickerPort`, `FilePickerModule`, `FilePickerService`.
- **Missing** (8 primary symbols in `zuraffa_file_picker`): `mapPlatformError`, `PickerHost`, `PickerSource`, `PickerSourceRouter`, `PickFilesUseCase`, `filePickerPorts`, `registerFilePickerPlatformPort`, `defaultFilePickerPort`.
- **Missing** (9 unique primary symbols across siblings): `FilePickerWire`, `ZuraffaFilePickerPlatform`, `DefaultZuraffaFilePickerPlatform`, `FilePickerPlatformFailure`, `FilePickerPlatformConformanceSubject` (`testing.dart`), `MethodChannelZuraffaFilePicker`, `ZuraffaFilePickerAndroid`, `ZuraffaFilePickerIOS`, `ZuraffaFilePickerMacOS`.

## 3. Execution & Verification Harness

```bash
# 1. Resolve workspace dependencies from repo root
flutter pub get

# 2. Code generation (only if modifying PickedFile Zorphy spec)
# (cd packages/zuraffa_file_picker && dart run build_runner build --delete-conflicting-outputs)

# 3. Format, analyze & run app-facing headless verification test
cd packages/zuraffa_file_picker/example
dart format --output=none --set-exit-if-changed .
flutter analyze --fatal-infos
flutter test --concurrency=2 test/example_verification_test.dart

# 4. Run platform interface pure-Dart example offline (incl. testing.dart conformance)
cd ../../zuraffa_file_picker_platform_interface/example && dart pub get && dart run

# 5. Run method-channel & endorsed OS sibling tests offline
cd ../../zuraffa_file_picker_method_channel/example && flutter pub get && flutter test --concurrency=2 test/example_verification_test.dart
cd ../../zuraffa_file_picker_android/example && flutter pub get && flutter test --concurrency=2 test/example_verification_test.dart
cd ../../zuraffa_file_picker_ios/example && flutter pub get && flutter test --concurrency=2 test/example_verification_test.dart
cd ../../zuraffa_file_picker_macos/example && flutter pub get && flutter test --concurrency=2 test/example_verification_test.dart
```

- **Exit-code & output contract**: Prints `[PASS] REQ-XX: <title>` for each requirement, `[WORKAROUND arrrrny/zuraffa_file_picker#N]` or `[BLOCKED arrrrny/zuraffa_file_picker#N]` if an issue was filed, and ends with `ALL CHECKS PASSED` (exit 0). Any unexpected assertion failure exits non-zero.
- **Offline determinism strategy**: Use `InMemoryFilePickerAdapter` for staged single/multi/save/directory/cancel flows; use fake `TestDefaultBinaryMessengerBinding` mock handlers for `MethodChannelFilePickerAdapter`, `MethodChannelZuraffaFilePicker`, `ZuraffaFilePickerAndroid`, `ZuraffaFilePickerIOS`, and `ZuraffaFilePickerMacOS` so no native SAF / `UIDocumentPickerViewController` / `PHPickerViewController` / `NSOpenPanel` dialog ever opens.

## 4. Exhaustive Requirements Matrix

| ID | Package / Barrel | Feature Area | Public Surface | Core Assertions | Status |
| -- | ---------------- | ------------ | -------------- | --------------- | ------ |
| REQ-01 | `zuraffa_file_picker` / `zuraffa_file_picker.dart` | Domain Types & `PickedFile` Archetype | `FileType`, `FilePickOptions`, `FilePickResult`, `FileSaveOptions`, `PickedFile` | Wire round-trip, `copyWith`, equality, all `FileType` values | PASS |
| REQ-02 | `zuraffa_file_picker` / `zuraffa_file_picker.dart` | Picker Source Routing | `PickerHost`, `PickerSource`, `PickerSourceRouter` | Host x file-type matrix routes correctly to document vs photo library | PASS |
| REQ-03 | `zuraffa_file_picker` / `zuraffa_file_picker.dart` | Port, Use Case, Registry & Service | `FilePickerPort`, `PickFilesUseCase`, `FilePickerService`, `filePickerPorts`, `registerFilePickerPlatformPort`, `defaultFilePickerPort` | Pick/save/directory/cancel flows, registry override & reset | PASS |
| REQ-04 | `zuraffa_file_picker` / `zuraffa_file_picker.dart` | Module Composition & Lifecycle | `FilePickerModule` | Start/stop lifecycle, constructor-injected port override | PASS |
| REQ-05 | `zuraffa_file_picker` / `zuraffa_file_picker.dart` | Data Adapters & Error Mapping | `InMemoryFilePickerAdapter`, `MethodChannelFilePickerAdapter`, `mapPlatformError` | Staged outcomes, `missing_allowed_extensions`, `mapPlatformError` code mapping | WORKAROUND(#40) |
| REQ-06 | `zuraffa_file_picker_platform_interface` / `zuraffa_file_picker_platform_interface.dart` | Platform Contract & Wire Codec | `FilePickerWire`, `ZuraffaFilePickerPlatform`, `DefaultZuraffaFilePickerPlatform`, `FilePickerPlatformFailure` | Default-safe behavior, wire encode/decode, failure mapping | PASS |
| REQ-07 | `zuraffa_file_picker_platform_interface` / `testing.dart` | Platform Conformance Suite | `FilePickerPlatformConformanceSubject` | Exported from both `testing.dart` and main barrel; validates fake subject | PASS |
| REQ-08 | `zuraffa_file_picker_method_channel` / `zuraffa_file_picker_method_channel.dart` | Shared MethodChannel Client Offline | `MethodChannelZuraffaFilePicker` | Pick/save/directory/cancel & `PlatformException` mapping via fake messenger | PASS |
| REQ-09 | `zuraffa_file_picker_android`, `_ios`, `_macos` | Endorsed Platform Siblings Offline | `ZuraffaFilePickerAndroid`, `ZuraffaFilePickerIOS`, `ZuraffaFilePickerMacOS` | `registerWith()` registration + fake channel round-trip | PASS |
| REQ-10 | `zuraffa_file_picker` / `example/` | Pub.dev Hygiene & Full-Flow Verification | `packages/zuraffa_file_picker/example` | Aligned `zuraffa_core`, updated README/version drift, `flutter test --concurrency=2` | PASS |

### REQ-01: Domain Types & `PickedFile` Zorphy Archetype

- **Package & Barrel(s)**: `zuraffa_file_picker` — `package:zuraffa_file_picker/zuraffa_file_picker.dart`
- **Target Example File(s)**: `packages/zuraffa_file_picker/example/test/example_verification_test.dart`
- **Public Surface Covered**: `FileType`, `FilePickOptions`, `FilePickResult`, `FileSaveOptions`, `PickedFile` (plus 6 generated Zorphy companions under `PickedFile`)
- **Scenario to Implement**: Construct `PickedFile` with populated and null optional fields, round-trip `toWire()`/`fromWire()`, exercise `copyWith` clearing nullable fields, construct `FilePickOptions` for every `FileType` value (including `FileType.custom` with and without extensions), construct `FilePickResult` (canceled vs non-canceled) and `FileSaveOptions`.
- **Assertions Required**:
  - `PickedFile` round-trips losslessly through `toWire()`/`fromWire()`.
  - `copyWith` clears nullable fields cleanly.
  - All `FileType.values` are covered; empty `FilePickResult` reports `isCanceled == true`.
- **Battle-Test Probes (Likely Real Gaps)**:
  - Check whether `PickedFile` corrupt wire maps produce typed boundary errors instead of throwing `TypeError`.
  - Verify `FileType.custom` with empty `allowedExtensions` triggers typed `missing_allowed_extensions` failure.

### REQ-02: Picker Source Routing (`PickerHost`, `PickerSource`, `PickerSourceRouter`)

- **Package & Barrel(s)**: `zuraffa_file_picker` — `package:zuraffa_file_picker/zuraffa_file_picker.dart`
- **Target Example File(s)**: `packages/zuraffa_file_picker/example/test/example_verification_test.dart`
- **Public Surface Covered**: `PickerHost`, `PickerSource`, `PickerSourceRouter`
- **Scenario to Implement**: Evaluate `PickerSourceRouter` across every combination of `PickerHost` (Android/iOS/macOS/etc.) and `FileType` (`any`, `media`, `image`, `video`, `audio`, `custom`), asserting the resulting `PickerSource`.
- **Assertions Required**:
  - iOS photo-library types (`media`, `image`, `video`) route to the photo-library `PickerSource`.
  - Non-photo types (`any`, `audio`, `custom`) and non-iOS hosts route to the document `PickerSource`.
- **Battle-Test Probes (Likely Real Gaps)**:
  - Check for unhandled enum combinations when new `PickerHost` or `FileType` entries are added.

### REQ-03: `FilePickerPort`, `PickFilesUseCase`, Registry & `FilePickerService`

- **Package & Barrel(s)**: `zuraffa_file_picker` — `package:zuraffa_file_picker/zuraffa_file_picker.dart`
- **Target Example File(s)**: `packages/zuraffa_file_picker/example/lib/src/picker_controller.dart`, `packages/zuraffa_file_picker/example/test/example_verification_test.dart`
- **Public Surface Covered**: `FilePickerPort`, `PickFilesUseCase`, `FilePickerService`, `filePickerPorts`, `registerFilePickerPlatformPort`, `defaultFilePickerPort`
- **Scenario to Implement**: Inspect `defaultFilePickerPort`, register a custom port via `registerFilePickerPlatformPort` and `filePickerPorts`, execute `PickFilesUseCase` directly and via `FilePickerService` for `pickFiles`, `saveFile`, and `pickDirectory`, test cancellation, and reset the registry back to default.
- **Assertions Required**:
  - `registerFilePickerPlatformPort` updates the active port resolved by default `FilePickerService()`.
  - `defaultFilePickerPort` returns a working pure-Dart in-memory fallback when no platform adapter is registered.
  - `PickFilesUseCase` rejects `FileType.custom` with empty extensions as `Err(AppFailure)`.
- **Battle-Test Probes (Likely Real Gaps)**:
  - Verify resetting `filePickerPorts` restores `defaultFilePickerPort` cleanly with no cross-test leak.
  - Confirm cancelled `ZfaContext` yields typed cancellation failure.

### REQ-04: `FilePickerModule` Composition & Lifecycle

- **Package & Barrel(s)**: `zuraffa_file_picker` — `package:zuraffa_file_picker/zuraffa_file_picker.dart`
- **Target Example File(s)**: `packages/zuraffa_file_picker/example/test/example_verification_test.dart`
- **Public Surface Covered**: `FilePickerModule`
- **Scenario to Implement**: Construct `FilePickerModule` with an injected `InMemoryFilePickerAdapter`, call `start(context)`, obtain and invoke the composed service, and call `stop()`.
- **Assertions Required**:
  - `start(context)` returns `Ok` and wires the injected port without a global locator.
  - `stop()` completes cleanly and is idempotent.
- **Battle-Test Probes (Likely Real Gaps)**:
  - Check whether `FilePickerModule` respects constructor-injected ports even when a different port is registered globally on `filePickerPorts`.

### REQ-05: Data Adapters & `mapPlatformError`

- **Package & Barrel(s)**: `zuraffa_file_picker` — `package:zuraffa_file_picker/zuraffa_file_picker.dart`
- **Target Example File(s)**: `packages/zuraffa_file_picker/example/test/example_verification_test.dart`
- **Public Surface Covered**: `InMemoryFilePickerAdapter`, `MethodChannelFilePickerAdapter`, `mapPlatformError`
- **Scenario to Implement**: Stage single file, multi-file, save path, directory path, and cancellation outcomes on `InMemoryFilePickerAdapter`; invoke `MethodChannelFilePickerAdapter` against a mocked `MethodChannel`; pass known and unknown error codes (including `unresolved_directory` and `missing_allowed_extensions`) through `mapPlatformError`.
- **Assertions Required**:
  - `InMemoryFilePickerAdapter` serves every staged outcome accurately and resets cleanly.
  - `MethodChannelFilePickerAdapter` returns `Ok` for valid responses and `Err(AppFailure)` for channel errors.
  - `mapPlatformError` preserves error codes and produces typed `AppFailure` instances.
- **Battle-Test Probes (Likely Real Gaps)**:
  - Verify `mapPlatformError` handles `null` message and unknown error codes without throwing.

### REQ-06: `zuraffa_file_picker_platform_interface` Contract & Wire Protocol

- **Package & Barrel(s)**: `zuraffa_file_picker_platform_interface` — `package:zuraffa_file_picker_platform_interface/zuraffa_file_picker_platform_interface.dart`
- **Target Example File(s)**: `packages/zuraffa_file_picker_platform_interface/example/bin/zuraffa_file_picker_platform_interface_example.dart`
- **Public Surface Covered**: `FilePickerWire`, `ZuraffaFilePickerPlatform`, `DefaultZuraffaFilePickerPlatform`, `FilePickerPlatformFailure`
- **Scenario to Implement**: Exercise `DefaultZuraffaFilePickerPlatform`, validate `ZuraffaFilePickerPlatform.instance` token checks and reset, round-trip payloads through `FilePickerWire`, and construct `FilePickerPlatformFailure`.
- **Assertions Required**:
  - `FilePickerWire` encodes and decodes pick/save/directory payloads accurately.
  - `DefaultZuraffaFilePickerPlatform` behaves safely without a native plugin.
  - `FilePickerPlatformFailure` maps cleanly into typed `AppFailure`.
- **Battle-Test Probes (Likely Real Gaps)**:
  - Probe `FilePickerWire` decoding on malformed/missing fields (must not throw `TypeError`).

### REQ-07: Platform Conformance Suite (`testing.dart`)

- **Package & Barrel(s)**: `zuraffa_file_picker_platform_interface` — `package:zuraffa_file_picker_platform_interface/testing.dart` (also re-exported by `zuraffa_file_picker_platform_interface.dart`)
- **Target Example File(s)**: `packages/zuraffa_file_picker_platform_interface/example/bin/zuraffa_file_picker_platform_interface_example.dart`
- **Public Surface Covered**: `FilePickerPlatformConformanceSubject`
- **Scenario to Implement**: Import `FilePickerPlatformConformanceSubject` from `package:zuraffa_file_picker_platform_interface/testing.dart`, verify identity with the main barrel re-export, and execute the conformance subject contract against a fake platform implementation.
- **Assertions Required**:
  - `FilePickerPlatformConformanceSubject` is identical whether imported from `testing.dart` or `zuraffa_file_picker_platform_interface.dart`.
  - Valid fake platform passes conformance checks; non-conforming return shapes fail predictably.
- **Battle-Test Probes (Likely Real Gaps)**:
  - Confirm `testing.dart` has zero `flutter` imports so pure-Dart consumers can run it directly with `dart run`.

### REQ-08: `zuraffa_file_picker_method_channel` Offline Client Verification

- **Package & Barrel(s)**: `zuraffa_file_picker_method_channel` — `package:zuraffa_file_picker_method_channel/zuraffa_file_picker_method_channel.dart`
- **Target Example File(s)**: `packages/zuraffa_file_picker_method_channel/example/lib/main.dart`, `packages/zuraffa_file_picker_method_channel/example/test/example_verification_test.dart`
- **Public Surface Covered**: `MethodChannelZuraffaFilePicker`
- **Scenario to Implement**: Under `TestWidgetsFlutterBinding.ensureInitialized()`, mock the `MethodChannel` with `TestDefaultBinaryMessengerBinding`, drive `MethodChannelZuraffaFilePicker` for `pickFiles` (single, multiple, custom, canceled), `saveFile`, `pickDirectory`, and `PlatformException` (`unresolved_directory`, generic error).
- **Assertions Required**:
  - Outgoing method names and argument maps match `FilePickerWire`.
  - Canceled calls return empty result / `null` path, never throwing.
  - `PlatformException` translates into `FilePickerPlatformFailure` / `AppFailure`.
- **Battle-Test Probes (Likely Real Gaps)**:
  - Verify `MissingPluginException` is caught and mapped rather than leaking raw.

### REQ-09: Endorsed Platform Siblings Offline Verification

- **Package & Barrel(s)**: `zuraffa_file_picker_android`, `zuraffa_file_picker_ios`, `zuraffa_file_picker_macos` — `zuraffa_file_picker_android.dart`, `zuraffa_file_picker_ios.dart`, `zuraffa_file_picker_macos.dart`
- **Target Example File(s)**:
  - `packages/zuraffa_file_picker_android/example/lib/main.dart`, `packages/zuraffa_file_picker_android/example/test/example_verification_test.dart`
  - `packages/zuraffa_file_picker_ios/example/lib/main.dart`, `packages/zuraffa_file_picker_ios/example/test/example_verification_test.dart`
  - `packages/zuraffa_file_picker_macos/example/lib/main.dart`, `packages/zuraffa_file_picker_macos/example/test/example_verification_test.dart`
- **Public Surface Covered**: `ZuraffaFilePickerAndroid`, `ZuraffaFilePickerIOS`, `ZuraffaFilePickerMacOS`
- **Scenario to Implement**: Mock the platform `MethodChannel` via `TestDefaultBinaryMessengerBinding`, invoke `registerWith()` on each OS class, confirm registration on both `ZuraffaFilePickerPlatform.instance` and `filePickerPorts` (if performed), execute pick/save/directory round-trips offline, and clean up handlers.
- **Assertions Required**:
  - Each `registerWith()` registers its concrete implementation with `ZuraffaFilePickerPlatform.instance`.
  - Mocked channel round-trips succeed without opening any OS picker dialog.
- **Battle-Test Probes (Likely Real Gaps)**:
  - Check whether `registerWith()` registers the `filePickerPorts` factory as documented in `README.md` or only swaps `ZuraffaFilePickerPlatform.instance`.

### REQ-10: Example App Pub.dev Hygiene & Full-Flow Verification

- **Package & Barrel(s)**: `zuraffa_file_picker` — `packages/zuraffa_file_picker/example` (plus `pubspec.yaml` and `README.md` across all 6 packages)
- **Target Example File(s)**: `packages/zuraffa_file_picker/example/pubspec.yaml`, `packages/zuraffa_file_picker/example/README.md`, `packages/zuraffa_file_picker/example/test/example_verification_test.dart`
- **Public Surface Covered**: Complete `FilePickerApp` UI flow and pub.dev metadata across all 6 packages
- **Scenario to Implement**: Align stale `zuraffa_core: ^8.0.0-dev.51` in `packages/zuraffa_file_picker/example/pubspec.yaml` and note `7.3.0` version drift in root `README.md`; ensure all 5 sibling `example/` dirs have runnable `pubspec.yaml` (`publish_to: none`) and `README.md`; run `flutter test --concurrency=2`.
- **Assertions Required**:
  - Existing `test/file_picker_flow_test.dart` and new `test/example_verification_test.dart` both pass at `--concurrency=2`.
  - Example runner prints `[PASS] REQ-01` through `[PASS] REQ-10` and ends with `ALL CHECKS PASSED`.
- **Battle-Test Probes (Likely Real Gaps)**:
  - Verify `packages/zuraffa_file_picker/example/pubspec.yaml` comment accurately reflects `resolution: workspace` vs explicit `path:` dependencies.

## 5. Public API Coverage Accounting

| Package | Barrel | Total Symbols | Primary Symbols | Zorphy Companions (Parents) | Covered by REQs | Unaccounted |
| ------- | ------ | ------------- | --------------- | --------------------------- | --------------- | ----------- |
| `zuraffa_file_picker` | `zuraffa_file_picker.dart` | 24 | 18 | 6 (1: `PickedFile`) | `REQ-01..REQ-05`, `REQ-10` | `0` |
| `zuraffa_file_picker_platform_interface` | `zuraffa_file_picker_platform_interface.dart` | 5 | 5 | 0 (0) | `REQ-06..REQ-07` | `0` |
| `zuraffa_file_picker_platform_interface` | `testing.dart` | 1 (re-exported by main barrel) | 1 | 0 (0) | `REQ-07` | `0` |
| `zuraffa_file_picker_method_channel` | `zuraffa_file_picker_method_channel.dart` | 1 | 1 | 0 (0) | `REQ-08` | `0` |
| `zuraffa_file_picker_android` | `zuraffa_file_picker_android.dart` | 1 | 1 | 0 (0) | `REQ-09` | `0` |
| `zuraffa_file_picker_ios` | `zuraffa_file_picker_ios.dart` | 1 | 1 | 0 (0) | `REQ-09` | `0` |
| `zuraffa_file_picker_macos` | `zuraffa_file_picker_macos.dart` | 1 | 1 | 0 (0) | `REQ-09` | `0` |

## 6. Gap & Workaround Log

Appended in real time by `package-example-build` whenever a real package or ecosystem misfire is discovered and filed via `/oracle-create-issue`.

| Req ID | Owning Repo | Misfire Summary | Issue (`/oracle-create-issue`) | Workaround / Status |
| ------ | ----------- | --------------- | ------------------------------ | ------------------- |
| REQ-05 | `arrrrny/zuraffa_file_picker` | `mapPlatformError()` matches `normalized.contains('missing')` too broadly, rewriting `missing_allowed_extensions` to `code: 'unavailable'` instead of preserving the vendor code. | https://github.com/arrrrny/zuraffa_file_picker/issues/40 | `WORKAROUND(#40)` — `.workarounds/map-platform-error-missing-substring/workaround.md` |
