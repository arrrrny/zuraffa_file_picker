This page maps how the `zuraffa_file_picker` fleet verifies itself without a consuming app: a layered suite of pure-Dart and Flutter tests, one CI job per federated member, scripted test doubles that keep every flow platform-free, and a fleet-consistency contract that guards mono-versioning. It is written for developers who need to add a test, understand what a given suite protects, or reproduce the CI gate locally. The scope is the *test architecture and its orchestration* — the runtime behavior each suite pins lives on the pages for [PickFilesUseCase and Cancellation Tokens](17-pickfilesusecase-and-cancellation-tokens), [Bridging Native Descriptor Maps onto Typed Entities](19-bridging-native-descriptor-maps-onto-typed-entities), and [PickerSourceRouter: The Single Routing Authority](20-pickersourcerouter-the-single-routing-authority).

## Why the Test Suite Is the Product's Safety Net
This repository has no consuming application, so there is no downstream app whose build would break first when a member regresses. The project treats CI as the bar that keeps the fleet healthy between releases: for every federated member the pipeline runs `analyze`, `test`, and a `publish --dry-run`, and a failure names the offending member in the job list. That design decision — codified as Spec 1205 — is what shapes every choice on this page, from the one-job-per-member matrix to the fleet-consistency test that fails if any member drifts off the shared version.

Sources: [test.yml](.github/workflows/test.yml#L1-L12)

Because the members are a *federated* plugin family rather than a monolith, the suite is deliberately layered so each package is verified at the boundary it actually owns. The app-facing package proves domain logic in pure Dart; the platform interface proves the wire protocol and the descriptor bridge; each OS sibling proves only its registration seam; and the demonstrator app proves the end-to-end flow through a scripted simulator. The following diagram shows the layers and the test framework each one runs under.

```mermaid
graph TD
    subgraph App["zuraffa_file_picker (pure Dart · package:test)"]
        A1["file_picker_test.dart<br/>port · entities · service · use case · DI"]
        A2["media_source_test.dart<br/>PickerSourceRouter · invoice parity"]
        A3["fleet_consistency_test.dart<br/>mono version · README · CI coverage"]
    end
    subgraph PI["platform_interface (flutter_test)"]
        P1["method_channel_port_test.dart<br/>wire vocab · client · bridge"]
        P2["media_source_routing_test.dart<br/>source resolution · descriptors"]
    end
    subgraph Members["android / ios / macos (flutter_test)"]
        M1["registration_test.dart<br/>registerWith binds platform + port"]
    end
    subgraph Example["example app"]
        E1["file_picker_flow_test.dart<br/>widget test as executable docs"]
        E2["wiring_test.dart<br/>real-device registration (non-blocking)"]
    end
    A1 --> P1
    A2 --> P2
    P1 --> M1
    M1 --> E2
    A1 --> E1
```

Sources: [file_picker_test.dart](packages/zuraffa_file_picker/test/file_picker_test.dart#L1-L7), [media_source_test.dart](packages/zuraffa_file_picker/test/media_source_test.dart#L1-L8), [fleet_consistency_test.dart](packages/zuraffa_file_picker/test/fleet_consistency_test.dart#L1-L9), [method_channel_port_test.dart](packages/zuraffa_file_picker_platform_interface/test/method_channel_port_test.dart#L1-L8), [media_source_routing_test.dart](packages/zuraffa_file_picker_platform_interface/test/media_source_routing_test.dart#L1-L7), [registration_test.dart](packages/zuraffa_file_picker_ios/test/registration_test.dart#L1-L15), [file_picker_flow_test.dart](packages/zuraffa_file_picker/example/test/file_picker_flow_test.dart#L1-L15), [wiring_test.dart](packages/zuraffa_file_picker/example/integration_test/wiring_test.dart#L1-L19)

## The Two Test Runtimes and Where Each Applies
The fleet splits cleanly along a single axis: the app-facing package is **pure Dart** and runs on `package:test`, while every other member is a **Flutter plugin** and runs on `flutter_test`. This is not cosmetic — it determines the CI command (`dart test` vs `flutter test`), the analyze mode, and whether a member needs a `TestWidgetsFlutterBinding`. The table below summarizes the split and the concrete suites each package carries.

| Package | Runtime | Test framework | Suites | What it pins |
|---|---|---|---|---|
| `zuraffa_file_picker` | pure Dart | `package:test` (+ `mutation_test`) | `file_picker_test`, `media_source_test`, `fleet_consistency_test` | domain, routing, fleet invariants |
| `zuraffa_file_picker_platform_interface` | Flutter | `flutter_test` | `method_channel_port_test`, `media_source_routing_test` | wire protocol, descriptor bridge |
| `zuraffa_file_picker_android` | Flutter | `flutter_test` | `registration_test` | `registerWith` seam |
| `zuraffa_file_picker_ios` | Flutter | `flutter_test` | `registration_test` (+ routing group) | `registerWith` + iOS host pinning |
| `zuraffa_file_picker_macos` | Flutter | `flutter_test` | `registration_test` | `registerWith` seam |
| `example` (app) | Flutter | `flutter_test` + `integration_test` | `file_picker_flow_test`, `wiring_test` | end-to-end flow, device wiring |

Sources: [test.yml](.github/workflows/test.yml#L62-L71), [file_picker_test.dart](packages/zuraffa_file_picker/test/file_picker_test.dart#L5-L7), [method_channel_port_test.dart](packages/zuraffa_file_picker_platform_interface/test/method_channel_port_test.dart#L5-L8), [registration_test.dart](packages/zuraffa_file_picker_android/test/registration_test.dart#L4-L8), [registration_test.dart](packages/zuraffa_file_picker_macos/test/registration_test.dart#L4-L8), [file_picker_flow_test.dart](packages/zuraffa_file_picker/example/test/file_picker_flow_test.dart#L7-L14)

The pure-Dart app package is the only member that carries `mutation_test` as a dev dependency, and its `build.yaml` runs the `zorphy` and `json_serializable` generators over `test/**` as well as `lib/src/**`, so generated fixtures and serialization helpers are available inside the suite. The Flutter members declare only `flutter_test`, which is why their suites are narrow and focused on the Dart-side registration behavior rather than domain logic.

Sources: [pubspec.yaml](packages/zuraffa_file_picker/pubspec.yaml#L17-L22), [build.yaml](packages/zuraffa_file_picker/build.yaml#L1-L19), [pubspec.yaml](packages/zuraffa_file_picker_platform_interface/pubspec.yaml#L26-L29)

## The App Package: Domain Behavior in Pure Dart
The `zuraffa_file_picker` suite is the behavioral backbone of Spec 001, and every test is annotated with the functional requirement it protects (FR-001 through FR-007). `file_picker_test.dart` walks the domain from the outside in: the six built-in `FileType` values, the `PickedFile` entity's field/equality/JSON behavior, the cancellation contract where a dismissed picker is an empty result rather than an exception, the scriptable `InMemoryFilePickerAdapter`, the `FilePickerService` facade, `PickFilesUseCase` including its `Result` wrapper and cancelled-token path, and finally the GetIt dependency-injection wiring. The suite's own header comment doubles as a traceability index back to the requirements.

Sources: [file_picker_test.dart](packages/zuraffa_file_picker/test/file_picker_test.dart#L1-L14), [file_picker_test.dart](packages/zuraffa_file_picker/test/file_picker_test.dart#L73-L82), [file_picker_test.dart](packages/zuraffa_file_picker/test/file_picker_test.dart#L214-L253)

`media_source_test.dart` is the behavioral suite for Spec 002 and is organized around the invoice flow that motivated media-source routing. It exercises `PickerSourceRouter.resolve` across every `FileType` and host, verifies photo-library extension coverage (including case-insensitive `HEIC`), checks that `FilePickOptions.source` defaults to `auto`, and then proves **invoice-flow parity** by driving both the PDF shape (`custom` + `['pdf']`) and the photo shape (`media` + `['jpg','jpeg','png','heic']`) through the in-memory adapter — asserting real byte sizes and that a dismissal is a cancellation, never an exception.

Sources: [media_source_test.dart](packages/zuraffa_file_picker/test/media_source_test.dart#L1-L20), [media_source_test.dart](packages/zuraffa_file_picker/test/media_source_test.dart#L155-L185), [media_source_test.dart](packages/zuraffa_file_picker/test/media_source_test.dart#L215-L236)

## Test Doubles: The Seams That Keep Flows Platform-Free
The entire strategy rests on two scriptable doubles that let every layer above the native boundary run without a device. The first is `InMemoryFilePickerAdapter`, the pure-Dart default that scripts one-shot outcomes (`setNextPickResult`, `setNextSavePath`, `setNextDirectory`), records the options each call received (`lastPickOptions`, `lastSaveOptions`), and resets cleanly — its own suite verifies the state machine exhaustively. The second is `_ScriptedFilePickerPlatform`, a test-local subclass of the platform interface that records every request and replies from maps the test prepares, used throughout the platform-interface suites.

Sources: [file_picker_test.dart](packages/zuraffa_file_picker/test/file_picker_test.dart#L84-L145), [method_channel_port_test.dart](packages/zuraffa_file_picker_platform_interface/test/method_channel_port_test.dart#L10-L42)

For the wire layer, the tests swap the real `MethodChannel` handler for a mock via `TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler`, capturing the outgoing `MethodCall` and returning scripted descriptor maps. For host-dependent routing, they use `debugDefaultTargetPlatformOverride` to simulate iOS or Android, and for dependency injection they use `GetIt.asNewInstance()` and `getIt.reset()` so each test starts from a clean container. Every suite resets global state in `tearDown`, restoring `DefaultZuraffaFilePickerPlatform` and clearing the mock handler so tests never leak into one another.

Sources: [method_channel_port_test.dart](packages/zuraffa_file_picker_platform_interface/test/method_channel_port_test.dart#L56-L63), [method_channel_port_test.dart](packages/zuraffa_file_picker_platform_interface/test/method_channel_port_test.dart#L116-L137), [media_source_routing_test.dart](packages/zuraffa_file_picker_platform_interface/test/media_source_routing_test.dart#L42-L75), [registration_test.dart](packages/zuraffa_file_picker_ios/test/registration_test.dart#L47-L64)

## The Platform Interface: Wire Contract and the Descriptor Bridge
The platform-interface package owns the MethodChannel protocol, so its two suites verify exactly that surface and nothing above it. `method_channel_port_test.dart` asserts the wire vocabulary (the three method names, every request key, every descriptor key), the canceled-by-default fallback in `DefaultZuraffaFilePickerPlatform`, the `MethodChannelZuraffaFilePicker` client's single-call serialization, and the `MethodChannelFilePickerAdapter` bridge that turns descriptor maps into `PickedFile` entities. Crucially, it pins the **safe-degradation contract**: malformed fields (a string size, a non-numeric size, a missing mime) degrade to safe defaults rather than throwing.

Sources: [method_channel_port_test.dart](packages/zuraffa_file_picker_platform_interface/test/method_channel_port_test.dart#L65-L87), [method_channel_port_test.dart](packages/zuraffa_file_picker_platform_interface/test/method_channel_port_test.dart#L208-L237)

`media_source_routing_test.dart` proves the Spec 002 wire layer: the resolved `PickerSource` travels as the `source` key, the adapter resolves `media` to `photoLibrary` on an iOS host but to `document` on Android, an explicit request overrides auto-routing, and an explicit `host` passed to the adapter wins over the ambient platform. It closes by confirming descriptor field population for a large PDF and a HEIC photo, and that a null channel reply surfaces as `null` rather than an exception.

Sources: [media_source_routing_test.dart](packages/zuraffa_file_picker_platform_interface/test/media_source_routing_test.dart#L52-L138), [media_source_routing_test.dart](packages/zuraffa_file_picker_platform_interface/test/media_source_routing_test.dart#L141-L226)

## The OS Siblings: One Narrow Registration Seam
The `_android`, `_ios`, and `_macos` members carry the smallest suites in the fleet, and intentionally so — their native Swift/Kotlin internals are not unit-tested from Dart. Each `registration_test.dart` proves exactly two things: that `registerWith()` binds `MethodChannelZuraffaFilePicker` as the platform instance, and that after `registerFilePickerDependencies(getIt)` the GetIt-registered `FilePickerPort` is a `MethodChannelFilePickerAdapter`. This is the Dart-side consequence of Spec 1205 FR-7 — CI runs analyze plus test for every member, so each adapter must carry at least its own registration behavior.

Sources: [registration_test.dart](packages/zuraffa_file_picker_android/test/registration_test.dart#L1-L35), [registration_test.dart](packages/zuraffa_file_picker_macos/test/registration_test.dart#L17-L35)

The iOS member is the one exception that carries more, because media-source routing is an iOS-only capability. Its `registration_test.dart` adds a routing group that pins the registered adapter's `host` to `PickerHost.ios`, drives both invoice shapes over a mocked channel to confirm `source` is `photoLibrary` for the photo shape and `document` for the PDF shape, and verifies a HEIC descriptor becomes a fully populated `PickedFile`. This makes the iOS suite the bridge between the platform-interface routing tests and the real Swift `PHPicker`/`UIDocumentPicker` behavior documented on [iOS Document Picker, Export, and Directory Flows](24-ios-document-picker-export-and-directory-flows).

Sources: [registration_test.dart](packages/zuraffa_file_picker_ios/test/registration_test.dart#L57-L148)

## The Demonstrator App: Widget Tests as Executable Documentation
The example app carries the fleet's only widget tests, and they are written explicitly as executable documentation that drives the complete picker flow. `file_picker_flow_test.dart` pumps the real `FilePickerApp` with an injected `InMemoryFilePickerAdapter`, switches the UI into simulator mode, and then stages files, save paths, and directories to assert rendered metadata, the canceled placeholder, the verbatim `missing_allowed_extensions` typed error (in both the banner and the flow log), extension-chip pass-through, and the running flow log. A final test proves the controller routes live mode to the injected `FilePickerService`. The live OS dialog is deliberately never invoked here.

Sources: [file_picker_flow_test.dart](packages/zuraffa_file_picker/example/test/file_picker_flow_test.dart#L1-L14), [file_picker_flow_test.dart](packages/zuraffa_file_picker/example/test/file_picker_flow_test.dart#L108-L155), [file_picker_flow_test.dart](packages/zuraffa_file_picker/example/test/file_picker_flow_test.dart#L211-L227)

Complementing the widget tests, `integration_test/wiring_test.dart` is a real-device characterization that runs on a physical OS. Because every port operation would open a real dialog no automated run can dismiss, this suite stays non-blocking and proves only the part that can fail silently: that the federated platform package registered, the platform instance was swapped away from the pure-Dart default, and the GetIt stack resolves the real `MethodChannelFilePickerAdapter`. The native `RunnerTests.swift` files under the example's `ios`/`macos` folders are stock XCTest placeholders and carry no assertions.

Sources: [wiring_test.dart](packages/zuraffa_file_picker/example/integration_test/wiring_test.dart#L8-L44), [RunnerTests.swift](packages/zuraffa_file_picker/example/ios/RunnerTests/RunnerTests.swift#L1-L12)

## The Fleet-Consistency Contract
`fleet_consistency_test.dart` is the meta-test that guards the mono-repo itself, encoding Spec 1205 FR-7/FR-9/FR-11 as executable checks. It reads the repository from disk (resolving the root as `Directory.current.parent.parent`) and asserts that all five members share one mono version, that the `zuraffa` constraint and the README install snippet pin that same version, that the README reads cold with its platform matrix and adoption note, that the CI workflow names every member, that every member CHANGELOG mentions the current version, and that no pubspec uses a `path:` dependency resolving outside the repo (which would fail to resolve on CI or a fresh clone).

Sources: [fleet_consistency_test.dart](packages/zuraffa_file_picker/test/fleet_consistency_test.dart#L1-L37), [fleet_consistency_test.dart](packages/zuraffa_file_picker/test/fleet_consistency_test.dart#L39-L111), [fleet_consistency_test.dart](packages/zuraffa_file_picker/test/fleet_consistency_test.dart#L113-L137)

This suite is why the test strategy scales with the fleet: a version bump or a stray sibling-path override fails a Dart test in the app package rather than surfacing later as a broken `pub publish`. The release mechanics it guards are detailed on [Fleet Mono-Versioning and the Publish Pipeline](27-fleet-mono-versioning-and-the-publish-pipeline).

Sources: [fleet_consistency_test.dart](packages/zuraffa_file_picker/test/fleet_consistency_test.dart#L96-L111)

## CI Orchestration: One Job Per Member
The GitHub Actions workflow translates the layered suite into a matrix with one job per member plus the example app, and sets `fail-fast: false` so a single member's failure never masks the others — the failing member is named directly in the job list. The lane is deliberately single (`ubuntu-latest`) because nothing in the fleet's Dart code or tests is platform-conditional: there are no `Platform.is*` or `TargetPlatform` branches, so a macOS lane would run identical assertions. Each step is chosen by the `flutter` matrix flag — `dart pub get`/`flutter pub get`, `dart analyze`/`flutter analyze --fatal-infos`, and `dart test -j 2`/`flutter test --concurrency=2` — and a `publish --dry-run` runs for every member except the example, which is `publish_to: 'none'`.

Sources: [test.yml](.github/workflows/test.yml#L13-L75)

The concurrency cap of 2 is a fleet-wide guard, not a local preference: an un-capped `flutter test` fan once starved the shared host's services, and because `flutter test` ignores `dart_test.yaml` entirely, the flag is the only lever and must be passed every time. CI carries the same flags, and the rule is documented in the repository's agent working rules that also govern the [Local CI Runner and Fleet Agent Working Rules](29-local-ci-runner-and-fleet-agent-working-rules).

Sources: [AGENTS.md](AGENTS.md#L217-L237)

## Reproducing the Gate Locally
Because the private repositories have no GitHub Actions budget, `scripts/local_ci.sh` runs the identical gate on the local host. It does not duplicate the workflow — it parses `.github/workflows/*` at run time, selects the workflow for the simulated event (default `pull_request`), and executes its jobs and steps in order, so editing the workflow changes the local run with no second copy to drift. It is explicit about what it cannot reproduce (Linux, GitHub context, `uses:` actions) and skips such steps with a printed reason rather than guessing, while still expanding the matrix as a cross product exactly as GitHub does.

Sources: [local_ci.sh](scripts/local_ci.sh#L1-L57), [local_ci.sh](scripts/local_ci.sh#L70-L76)

## Adding a Test: A Quick Map
When you extend the fleet, place the test at the layer that owns the behavior and pick the runtime that matches the package. The table below is the decision guide; the surrounding pages carry the API detail each suite asserts against.

| If you are changing… | Add/extend the test in… | Runtime | Reference page |
|---|---|---|---|
| Domain, entities, use case, DI | `zuraffa_file_picker/test/*_test.dart` | `package:test` | [PickFilesUseCase and Cancellation Tokens](17-pickfilesusecase-and-cancellation-tokens) |
| Source routing, invoice parity | `zuraffa_file_picker/test/media_source_test.dart` | `package:test` | [PickerSourceRouter: The Single Routing Authority](20-pickersourcerouter-the-single-routing-authority) |
| Wire protocol, descriptor bridge | `platform_interface/test/*_test.dart` | `flutter_test` | [Bridging Native Descriptor Maps onto Typed Entities](19-bridging-native-descriptor-maps-onto-typed-entities) |
| A member's `registerWith` | that member's `test/registration_test.dart` | `flutter_test` | [Federated Plugin Architecture and Package Responsibilities](11-federated-plugin-architecture-and-package-responsibilities) |
| Version, README, CI coverage | `zuraffa_file_picker/test/fleet_consistency_test.dart` | `package:test` | [Fleet Mono-Versioning and the Publish Pipeline](27-fleet-mono-versioning-and-the-publish-pipeline) |
| The demonstrator UI flow | `example/test/file_picker_flow_test.dart` | `flutter_test` | [Running the Demonstrator App in Live and Simulator Modes](9-running-the-demonstrator-app-in-live-and-simulator-modes) |