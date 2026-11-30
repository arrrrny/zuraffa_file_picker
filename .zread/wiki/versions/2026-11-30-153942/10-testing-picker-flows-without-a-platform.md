The `zuraffa_file_picker` fleet is engineered so that the **entire picker flow — options, routing, cancellation, and result mapping — runs and asserts on a laptop with no Android device, iOS simulator, or macOS window server**. This page is the hands-on companion to the release-grade strategy in [Test Strategy Across the Federated Members](26-test-strategy-across-the-federated-members): it shows you *which* harness to reach for, *how* to script a fake picker, and *what* still genuinely needs real hardware. By the end you will be able to drive a complete pick/save/browse flow in a unit or widget test and assert on the exact options your code sent.

## Why Platform-Free Testing Works Here

The enabling decision is architectural, not a testing trick: the app-facing package `zuraffa_file_picker` is **pure Dart**. Its `pubspec.yaml` declares no `flutter` SDK dependency — only `test`, `build_runner`, and the `zuraffa` family — so it compiles and runs under the standalone Dart VM. The federated platform packages (`_android`, `_ios`, `_macos`) are the only members that touch native code, and they attach themselves *after* the fact through a factory seam. Until one registers, the core defaults to a scripted in-memory adapter, which is why CI can run the core with `dart test` while the plugin members use `flutter test`.

Sources: [pubspec.yaml](packages/zuraffa_file_picker/pubspec.yaml#L9-L22), [test.yml](.github/workflows/test.yml#L27-L48)

The seam that makes substitution possible is a single optional constructor argument plus a global factory. `FilePickerService({FilePickerPort? port})` uses the injected port, or falls back to `InMemoryFilePickerAdapter`; `setPlatformFilePickerPortFactory(...)` lets a platform package install the real OS adapter at registration time, and `registerFilePickerDependencies(getIt, {port})` lets a test inject a fake through the same dependency-injection path the app uses. The following diagram shows the one contract with two interchangeable backends — the left branch is what you exercise without a platform, the right branch is what a device exercises.

```mermaid
flowchart LR
    App["Your app / test"] --> Svc["FilePickerService"]
    Svc --> Port{"FilePickerPort"}
    Port --> Mem["InMemoryFilePickerAdapter<br/>pure Dart, scripted"]
    Port --> MC["MethodChannelFilePickerAdapter"]
    MC --> Plat["ZuraffaFilePickerPlatform"]
    Plat --> Real["Native Android / iOS / macOS"]
    Plat --> Mock["Mock handler /<br/>Scripted platform"]
```

Sources: [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L19-L24), [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L57-L98)

## Choosing the Right Harness

There is no single "test the picker" command — the correct harness depends on the layer you are validating. Use this decision chart to pick the lightest one that answers your question, then confirm the concrete tooling in the comparison table that follows.

```mermaid
flowchart TD
    A["I want to test a picker flow"] --> B{"What am I validating?"}
    B -->|"My options, cancellation, result handling"| C["Inject InMemoryFilePickerAdapter"]
    B -->|"Wire serialization + source routing"| D["Mock the MethodChannel"]
    B -->|"The demonstrator UI end to end"| E["Widget test over simulator mode"]
    B -->|"That the real plugin registered"| F["integration_test on a device"]
    C --> C1["dart test / flutter test"]
    D --> D1["flutter test + setMockMethodCallHandler"]
    E --> E1["flutter test (WidgetTester)"]
    F --> F1["flutter test integration_test"]
```

| Harness | Layer it proves | Runtime | Tool | Needs a device? |
| --- | --- | --- | --- | --- |
| `InMemoryFilePickerAdapter` | Domain + service + use case + your flow logic | Pure Dart VM | `dart test` | No |
| Mocked `MethodChannel` | Wire vocabulary, serialization, source routing, descriptor mapping | Flutter test binding | `flutter test` | No |
| Widget test (simulator mode) | The demonstrator UI driving the real service | Flutter test binding | `flutter test` | No |
| `integration_test` | That the federated native package registered the real port | On-device runner | `flutter test integration_test` | Yes |

Sources: [file_picker_test.dart](packages/zuraffa_file_picker/test/file_picker_test.dart#L1-L16), [method_channel_port_test.dart](packages/zuraffa_file_picker_platform_interface/test/method_channel_port_test.dart#L1-L8), [file_picker_flow_test.dart](packages/zuraffa_file_picker/example/test/file_picker_flow_test.dart#L1-L16), [wiring_test.dart](packages/zuraffa_file_picker/example/integration_test/wiring_test.dart#L1-L19)

## Scripting a Fake Picker with the In-Memory Adapter

`InMemoryFilePickerAdapter` is the workhorse test double: a pure-Dart `FilePickerPort` that returns whatever you script for the *next* call and records the options it received. With no script staged, every operation reports "the user canceled" — so production code paths run headless and cancellation is exercised by default rather than as a special case. Each `setNext*` call is **one-shot**: it is consumed on the next matching call, after which the adapter reverts to the canceled default. This makes it trivial to assert both a populated result and the subsequent cancellation in a single test.

```mermaid
sequenceDiagram
    participant T as Test
    participant A as InMemoryFilePickerAdapter
    participant S as FilePickerService
    T->>A: setNextPickResult(FilePickResult(files: [...]))
    T->>S: pickFiles(options)
    S->>A: pickFiles(options)
    A-->>S: scripted result (consumed)
    S-->>T: FilePickResult
    T->>A: read lastPickOptions
    Note over T,A: assert lastPickOptions == options
```

| Member | Purpose | Signature |
| --- | --- | --- |
| `setNextPickResult` | Script the next `pickFiles` outcome (one-shot) | `void setNextPickResult(FilePickResult result)` |
| `setNextSavePath` | Script the next `saveFile` path, or `null` (one-shot) | `void setNextSavePath(String? path)` |
| `setNextDirectory` | Script the next `pickDirectory` path, or `null` (one-shot) | `void setNextDirectory(String? path)` |
| `lastPickOptions` | The options the last `pickFiles` received | `FilePickOptions?` |
| `lastSaveOptions` | The options the last `saveFile` received | `FileSaveOptions?` |
| `lastDirectoryInitial` | The initial directory the last `pickDirectory` received | `String?` |
| `reset` | Clear every script and recorded call | `void reset()` |

Sources: [in_memory_file_picker_adapter.dart](packages/zuraffa_file_picker/lib/src/data/file_picker/in_memory_file_picker_adapter.dart#L18-L83)

A minimal flow test scripts a result, runs the service, and asserts both the returned entity and the options the caller sent — all in pure Dart, with `package:test` and no Flutter binding. The core suite does exactly this: it verifies that a scripted one-shot pick returns the file once and cancels on the next call, and that `lastPickOptions` captures the exact `FilePickOptions` instance the caller passed.

```dart
final adapter = InMemoryFilePickerAdapter()
  ..setNextPickResult(FilePickResult(files: [_file('a.png')]));
final picker = FilePickerService(port: adapter);

final result = await picker.pickFiles(const FilePickOptions(type: FileType.image));
expect(result.files.single.name, 'a.png');
expect(adapter.lastPickOptions!.type, FileType.image); // options reached the port verbatim
```

Sources: [file_picker_test.dart](packages/zuraffa_file_picker/test/file_picker_test.dart#L84-L131), [file_picker_test.dart](packages/zuraffa_file_picker/test/file_picker_test.dart#L147-L159)

## Injecting the Fake: Before and After

The switch from a live picker to a scripted one is a one-line change at the wiring boundary — the service, use case, and your flow logic stay identical. The table below contrasts the production wiring with the test wiring for the same `FilePickerService`.

| Concern | Live wiring (production) | Test wiring (no platform) |
| --- | --- | --- |
| Port source | `registerFilePickerDependencies(getIt)` after a platform package registered its factory | `FilePickerService(port: InMemoryFilePickerAdapter())` |
| Backing adapter | `MethodChannelFilePickerAdapter` over the real OS picker | `InMemoryFilePickerAdapter` (scripted) |
| `pickFiles` result | Whatever the OS dialog returns | Whatever you `setNextPickResult(...)` |
| Cancellation | User dismisses the dialog | Default when no script is staged |
| Options assertion | Not observable | `adapter.lastPickOptions` |

```dart
// Production: the platform package installed the real port factory.
registerFilePickerDependencies(GetIt.instance);

// Test: inject the scripted adapter directly (or via the DI seam).
final picker = FilePickerService(port: InMemoryFilePickerAdapter());
// Or through DI: registerFilePickerDependencies(getIt, port: adapter);
```

Sources: [main.dart](packages/zuraffa_file_picker/example/lib/main.dart#L17-L20), [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L80-L98), [file_picker_test.dart](packages/zuraffa_file_picker/test/file_picker_test.dart#L224-L253)

The DI path is worth exercising too, because it proves the same registration the app uses resolves your fake. The core suite registers into a throwaway `GetIt.asNewInstance()`, asserts the injected port wins over every default, and restores the pure-Dart factory in `tearDown` so tests do not leak global state.

Sources: [file_picker_test.dart](packages/zuraffa_file_picker/test/file_picker_test.dart#L224-L253)

## Testing the Wire Layer Without a Device

One layer down, the platform-interface package must prove that typed options serialize onto the `MethodChannel` and that native descriptor maps bridge back into `PickedFile` entities — still with no device. Two techniques combine here. First, a hand-written `_ScriptedFilePickerPlatform` records every request and replies from maps the test prepares, so the adapter's wire-to-domain translation is exercised in isolation. Second, `setMockMethodCallHandler` intercepts the real channel, letting a test assert the exact method name and arguments that would cross the platform boundary.

```mermaid
flowchart LR
    A["MethodChannelFilePickerAdapter"] -->|"options map"| S["_ScriptedFilePickerPlatform"]
    S -->|"descriptor maps"| A
    A2["MethodChannelZuraffaFilePicker"] -->|"setMockMethodCallHandler"| C["Mock MethodChannel"]
    C -->|"captured MethodCall"| A2
```

Sources: [method_channel_port_test.dart](packages/zuraffa_file_picker_platform_interface/test/method_channel_port_test.dart#L12-L42), [method_channel_port_test.dart](packages/zuraffa_file_picker_platform_interface/test/method_channel_port_test.dart#L116-L166)

Source routing is host-dependent, but you do not need to *be* on iOS to test the iOS path. The adapter accepts an explicit `host`, and the routing suite drives the ambient platform with `debugDefaultTargetPlatformOverride` — so a single `flutter test` run on any OS asserts that `media` resolves to `photoLibrary` on iOS and to `document` on Android. Always reset the override and the mock handler in `tearDown` to avoid cross-test contamination.

```dart
debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
final scripted = _ScriptedFilePickerPlatform();
final adapter = MethodChannelFilePickerAdapter(platform: scripted);
await adapter.pickFiles(const FilePickOptions(type: FileType.media, ...));
expect((scripted.receivedArgs.single as Map)[FilePickerWire.source], 'photoLibrary');
```

Sources: [media_source_routing_test.dart](packages/zuraffa_file_picker_platform_interface/test/media_source_routing_test.dart#L58-L139), [method_channel_file_picker_adapter.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_file_picker_adapter.dart#L26-L33)

The native members carry a thin registration suite that follows the same pattern: call `registerWith()`, then assert the platform instance was swapped to `MethodChannelZuraffaFilePicker` and that `registerFilePickerDependencies` now resolves a `MethodChannelFilePickerAdapter`. The iOS member additionally pins its host so the photo-library routing is provable off-device, while the Android member's suite is the minimal two-assertion form.

Sources: [registration_test.dart](packages/zuraffa_file_picker_ios/test/registration_test.dart#L38-L99), [registration_test.dart](packages/zuraffa_file_picker_android/test/registration_test.dart#L17-L34)

## Driving the Demonstrator UI Without a Platform

The demonstrator app is built for this: `FilePickerApp` accepts a `simulatorAdapter`, and its `PickerController` keeps two `FilePickerService` instances — a `live` one bound to the GetIt-registered real stack and a `simulator` one bound to the scripted adapter — sharing one public API. A widget test constructs the app with a fresh `InMemoryFilePickerAdapter`, switches to **Simulator** mode, taps through the panels, and asserts the rendered outcome. Crucially, the live mode is never invoked (it would open a real OS dialog); the widget test proves the flow, and the integration test proves the live wiring separately.

```mermaid
flowchart TD
    T["Widget test"] -->|"FilePickerApp(simulatorAdapter: adapter)"| App["FilePickerApp"]
    App --> Ctrl["PickerController"]
    Ctrl -->|"mode = simulator"| Sim["FilePickerService(port: InMemoryFilePickerAdapter)"]
    T -->|"tap 'Simulator', stage file, run"| Sim
    Sim -->|"scripted result"| Ctrl
    Ctrl -->|"notifyListeners"| UI["Rendered flow log + tiles"]
    T -->|"expect(...)"| UI
```

Sources: [main.dart](packages/zuraffa_file_picker/example/lib/main.dart#L27-L48), [picker_controller.dart](packages/zuraffa_file_picker/example/lib/src/picker_controller.dart#L16-L36), [file_picker_flow_test.dart](packages/zuraffa_file_picker/example/test/file_picker_flow_test.dart#L16-L69)

The widget suite is effectively executable documentation: it stages a file and asserts the metadata tile renders, runs with no script and asserts the canceled placeholder, and even drives the typed-error path — selecting `custom` with no extensions and asserting `missing_allowed_extensions` surfaces verbatim in both the banner and the flow log. Because the adapter records what the UI sent, the test also asserts `lastPickOptions` reflects the toggled `multiple` flag and the entered initial directory.

Sources: [file_picker_flow_test.dart](packages/zuraffa_file_picker/example/test/file_picker_flow_test.dart#L53-L106), [file_picker_flow_test.dart](packages/zuraffa_file_picker/example/test/file_picker_flow_test.dart#L108-L155)

## Running the Suites

The core package runs under the plain Dart VM; every other member and the demonstrator run under the Flutter test binding. The CI matrix encodes exactly this split — one job per member, `dart test` for the core and `flutter test` for the rest — so a failure names the member in the job list.

| Package | Command | Runner |
| --- | --- | --- |
| `zuraffa_file_picker` (core) | `dart test -j 2` | Dart VM |
| `zuraffa_file_picker_platform_interface` | `flutter test --concurrency=2` | Flutter test |
| `zuraffa_file_picker_android` / `_ios` / `_macos` | `flutter test --concurrency=2` | Flutter test |
| `example` (demonstrator) | `flutter test --concurrency=2` | Flutter test |
| `example` (on-device wiring) | `flutter test integration_test` | Device/emulator |

Sources: [test.yml](.github/workflows/test.yml#L22-L75)

To reproduce the whole gate locally without pushing, `scripts/local_ci.sh` parses `.github/workflows/*` at run time and executes the same jobs and steps in order — it does not keep a second copy to drift. Use `--plan` to print every step that would run, or `--job test` to run just the test job.

Sources: [local_ci.sh](scripts/local_ci.sh#L1-L25)

## What Still Needs a Real Platform

Exactly one thing cannot be proven off-device: that the federated native package actually registered and swapped the platform instance. The `integration_test/wiring_test.dart` suite covers this and is deliberately **non-blocking** — every real port operation would open a dialog no automated run can dismiss, so it asserts only the wiring: that `getIt<FilePickerPort>()` is a `MethodChannelFilePickerAdapter`, that `ZuraffaFilePickerPlatform.instance` is the method-channel implementation, and that the pure-Dart fallback did *not* answer.

Sources: [wiring_test.dart](packages/zuraffa_file_picker/example/integration_test/wiring_test.dart#L8-L44)

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Test opens a real OS dialog | Live mode / real port was used | Inject `InMemoryFilePickerAdapter`, or switch the demonstrator to Simulator |
| `pickFiles` returns canceled unexpectedly | No script staged (one-shot consumed) | Call `setNextPickResult(...)` before the call |
| `missing_allowed_extensions` thrown | `FileType.custom` with empty extensions | Add `allowedExtensions`, or expect the typed error deliberately |
| Routing asserts `document` on an iOS test | `debugDefaultTargetPlatformOverride` not set / not reset | Set it in the test; reset in `tearDown` |
| Mock handler leaks between tests | Channel mock not cleared | `setMockMethodCallHandler(channel, null)` in `tearDown` |
| `integration_test` fails on CI | It needs a device | Run it locally against a simulator/emulator, not the `ubuntu` lane |

Sources: [in_memory_file_picker_adapter.dart](packages/zuraffa_file_picker/lib/src/data/file_picker/in_memory_file_picker_adapter.dart#L32-L62), [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L31-L43), [media_source_routing_test.dart](packages/zuraffa_file_picker_platform_interface/test/media_source_routing_test.dart#L45-L50)

## Where to Go Next

Now that you can exercise a full flow headless, connect the dots to the surrounding material: understand the contract you are faking in [The FilePickerPort Contract and FilePickerService Facade](14-the-filepickerport-contract-and-filepickerservice-facade), the injection mechanism in [Dependency Injection and the Platform Port Factory Seam](12-dependency-injection-and-the-platform-port-factory-seam), the mocked channel in [Wire Vocabulary, MethodChannel Contract, and Safe Fallbacks](18-wire-vocabulary-methodchannel-contract-and-safe-fallbacks), and the release-grade per-member strategy in [Test Strategy Across the Federated Members](26-test-strategy-across-the-federated-members). To see the live/simulator split in action, return to [Running the Demonstrator App in Live and Simulator Modes](9-running-the-demonstrator-app-in-live-and-simulator-modes).