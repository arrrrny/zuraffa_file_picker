The `zuraffa_file_picker` fleet ships a single Flutter host app — the **demonstrator** — that exercises every `FilePickerPort` operation (`pickFiles`, `saveFile`, `pickDirectory`) through the package's public `FilePickerService` API. This page is your hands-on guide to launching that app and driving it in its two operating modes: **Live OS mode**, where every button opens the real system picker, and **Simulator mode**, where a pure-Dart in-memory adapter lets you stage any outcome on demand. By the end you will know how to install, launch, switch modes, read the screen, and verify that the live native wiring is actually connected.

Sources: [README.md](packages/zuraffa_file_picker/example/README.md#L1-L13), [main.dart](packages/zuraffa_file_picker/example/lib/main.dart#L7-L20)

## What "Live" and "Simulator" Actually Mean

The demonstrator is built around one idea: **the same UI, two adapters behind the port**. In Live mode the app drives the GetIt-registered stack, which resolves to the real method-channel platform adapters (`zuraffa_file_picker_android` / `_ios` / `_macos`) that register themselves when Flutter starts the app. In Simulator mode the very same panels drive a scripted `InMemoryFilePickerAdapter`, so outcomes a real dialog would never hand you — a cancellation, a three-file result, a fake path — can be staged and observed repeatedly. The mode switch is a `SegmentedButton` in the app bar labeled **Live OS** and **Simulator**, and the controller simply routes each operation to the service bound to the active mode.

Sources: [main.dart](packages/zuraffa_file_picker/example/lib/main.dart#L7-L20), [file_picker_home.dart](packages/zuraffa_file_picker/example/lib/src/file_picker_home.dart#L49-L72), [picker_controller.dart](packages/zuraffa_file_picker/example/lib/src/picker_controller.dart#L19-L36)

The diagram below shows the decision path you follow every time you launch and use the app. The `main()` entry point always registers the real stack onto GetIt first; the mode toggle then decides which service the panels talk to.

```mermaid
flowchart TD
    A["flutter run"] --> B["main(): registerFilePickerDependencies(GetIt)"]
    B --> C{"Platform adapter registered?"}
    C -->|"Yes (android/ios/macos)"| D["Live stack: real MethodChannel port"]
    C -->|"No (e.g. desktop-less / tests)"| E["In-memory default port"]
    D --> F["FilePickerApp(liveService: GetIt service)"]
    E --> F
    F --> G{"Mode switch in app bar"}
    G -->|"Live OS (default)"| H["Panels drive the live service"]
    G -->|"Simulator"| I["Panels drive FilePickerService(InMemoryFilePickerAdapter)"]
    H --> J["Real OS dialog opens"]
    I --> K["Staged seam outcome resolves"]
```

Sources: [main.dart](packages/zuraffa_file_picker/example/lib/main.dart#L17-L20), [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L74-L98), [picker_controller.dart](packages/zuraffa_file_picker/example/lib/src/picker_controller.dart#L34-L36)

## Prerequisites and First-Time Setup

The demonstrator lives at `packages/zuraffa_file_picker/example` and is a standard Flutter app (`publish_to: 'none'`, so it is never published). It targets the Dart SDK `^3.13.3` and pulls the app-facing package plus all federated siblings at the fleet version `7.6.1`, with `get_it` and `zuraffa` for dependency injection. Before the first launch you run `flutter pub get` once from the example directory; this resolves the federated members and generates the platform project glue.

Sources: [pubspec.yaml](packages/zuraffa_file_picker/example/pubspec.yaml#L1-L28), [README.md](packages/zuraffa_file_picker/example/README.md#L30-L36)

| Requirement | Value | Where it is set |
| --- | --- | --- |
| Dart SDK | `^3.13.3` | `pubspec.yaml` environment |
| App-facing package | `zuraffa_file_picker: ^7.6.1` | `pubspec.yaml` dependencies |
| Federated siblings | `_android`, `_ios`, `_macos`, `_platform_interface` | `pubspec.yaml` dependencies |
| DI frameworks | `get_it`, `zuraffa` | `pubspec.yaml` dependencies |
| Android minimum | `minSdk = 23` | `android/app/build.gradle.kts` |
| iOS minimum | `IPHONEOS_DEPLOYMENT_TARGET = 15.0` | `ios/Runner.xcodeproj` |
| macOS minimum | `MACOSX_DEPLOYMENT_TARGET = 12.0` | `macos/Podfile`, `Runner.xcodeproj` |

Sources: [pubspec.yaml](packages/zuraffa_file_picker/example/pubspec.yaml#L8-L23), [build.gradle.kts](packages/zuraffa_file_picker/example/android/app/build.gradle.kts#L17-L30), [Podfile](packages/zuraffa_file_picker/example/macos/Podfile#L1-L2)

## Launching in Live OS Mode

Live OS mode is the default: the app opens with the toggle on **Live OS**, and every action button opens the real system picker. You launch it exactly as the example README prescribes — from the example directory, after `pub get`, targeting a real device or a platform that has a native half. On this macOS host the simplest target is `-d macos`; an Android emulator or an iOS simulator works the same way.

```sh
cd packages/zuraffa_file_picker/example
flutter pub get
flutter run -d macos        # or an Android emulator / iOS simulator
```

Sources: [README.md](packages/zuraffa_file_picker/example/README.md#L30-L36)

The reason Live mode "just works" is the registration seam. `main()` calls `registerFilePickerDependencies(GetIt.instance)`, which registers a lazy `FilePickerPort` whose factory is `_defaultFilePickerPort()`. That default returns the platform package's real adapter **if one registered** via `setPlatformFilePickerPortFactory` (which each federated member calls from its `registerWith()`), and otherwise falls back to the in-memory adapter. The `liveService` handed to `FilePickerApp` is the `FilePickerService` GetIt resolved from that port.

Sources: [main.dart](packages/zuraffa_file_picker/example/lib/main.dart#L17-L20), [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L66-L98)

| Platform | Launch target | Native half that answers | Minimum |
| --- | --- | --- | --- |
| macOS | `flutter run -d macos` | `NSOpenPanel` / `NSSavePanel` via `zuraffa_file_picker_macos` | macOS 11+ (example pins 12.0) |
| Android | `flutter run -d <emulator-id>` | Storage Access Framework via `zuraffa_file_picker_android` | `minSdk 23` |
| iOS | `flutter run -d <simulator-id>` | `UIDocumentPickerViewController` + `PHPickerViewController` via `zuraffa_file_picker_ios` | iOS 14+ (example pins 15.0) |

Sources: [README.md](packages/zuraffa_file_picker/example/README.md#L51-L63), [build.gradle.kts](packages/zuraffa_file_picker/example/android/app/build.gradle.kts#L22-L22)

One macOS detail matters for save flows: the example's entitlements already carry both `com.apple.security.files.user-selected.read-only` and `.read-write`, so sandboxed saves work out of the box without any extra configuration on your part.

Sources: [DebugProfile.entitlements](packages/zuraffa_file_picker/example/macos/Runner/DebugProfile.entitlements#L4-L15)

## Launching in Simulator Mode

Simulator mode requires no platform at all — it is the pure-Dart path, which is why the widget tests run it headlessly. You switch to it at runtime by tapping **Simulator** in the app bar; a dedicated **Simulator seams** card then appears above the operation panels. That card exposes the `InMemoryFilePickerAdapter`'s producer-side seams as buttons, letting you script the *next* operation's outcome. Every seam is **one-shot**: the adapter clears the script in a `finally` block, so the following operation reverts to the default "canceled" result until you stage again.

Sources: [file_picker_home.dart](packages/zuraffa_file_picker/example/lib/src/file_picker_home.dart#L52-L87), [in_memory_file_picker_adapter.dart](packages/zuraffa_file_picker/lib/src/data/file_picker/in_memory_file_picker_adapter.dart#L54-L82)

| Seam button | What it stages | Adapter call |
| --- | --- | --- |
| **Stage 1 file** | One `PickedFile` (`picked-file-1.png`, `image/png`) | `setNextPickResult(...)` |
| **Stage 3 files** | Three `PickedFile` entries | `setNextPickResult(...)` |
| **Stage save path** | `/simulated/report.txt` | `setNextSavePath(...)` |
| **Stage directory** | `/simulated/documents` | `setNextDirectory(...)` |
| **Stage cancel (default)** | Nothing staged → every op resolves to canceled | (adapter default) |

Sources: [simulator_seams_card.dart](packages/zuraffa_file_picker/example/lib/src/simulator_seams_card.dart#L19-L95), [in_memory_file_picker_adapter.dart](packages/zuraffa_file_picker/lib/src/data/file_picker/in_memory_file_picker_adapter.dart#L32-L52)

The before/after table below captures the practical difference between the two modes for the same button press — this is the mental model to carry while switching back and forth.

| Aspect | Live OS mode | Simulator mode |
| --- | --- | --- |
| What opens | The real OS dialog | No dialog; a staged value resolves |
| Outcome control | Whatever the user does in the dialog | Whatever you script via the seams |
| Cancellation | Dismissing the dialog | Default, or **Stage cancel** |
| Repeatability | One real interaction each time | Unlimited, scriptable, one-shot |
| Works headless (CI) | No (opens a dialog) | Yes (widget tests) |
| Extra UI | None | **Simulator seams** card appears |

Sources: [README.md](packages/zuraffa_file_picker/example/README.md#L7-L13), [simulator_seams_card.dart](packages/zuraffa_file_picker/example/lib/src/simulator_seams_card.dart#L47-L95)

## Reading the Screen

The home screen is a single scrolling list with a fixed anatomy, so once you know the four regions you can read any run at a glance. From top to bottom: an optional **error banner** (only when the last operation threw), the **Simulator seams** card (only in Simulator mode), the three operation panels — **pickFiles**, **saveFile**, **pickDirectory** — and finally the **Flow log**. Every operation writes one line to the flow log, newest first, capped at 50 entries, and errors are surfaced verbatim rather than swallowed.

Sources: [file_picker_home.dart](packages/zuraffa_file_picker/example/lib/src/file_picker_home.dart#L73-L115), [picker_controller.dart](packages/zuraffa_file_picker/example/lib/src/picker_controller.dart#L38-L67)

The error banner is deliberately verbatim because its text is diagnostic: a typed `missing_allowed_extensions` failure comes straight from the service's own validation (select type *custom* with no extension chips and run to see it), while a `channel-error` would prove a missing native half — exactly the failure Live mode is meant to expose.

Sources: [file_picker_home.dart](packages/zuraffa_file_picker/example/lib/src/file_picker_home.dart#L118-L149), [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L31-L43)

| Region | Visible when | What it tells you |
| --- | --- | --- |
| Error banner | Last op threw | Verbatim error text (`missing_allowed_extensions`, `channel-error`, …) |
| Simulator seams | Simulator mode only | Buttons to script the next outcome |
| pickFiles / saveFile / pickDirectory | Always | One panel per port operation, with a result/canceled tile |
| Flow log | Always | Newest-first record of every operation (max 50) |

Sources: [file_picker_home.dart](packages/zuraffa_file_picker/example/lib/src/file_picker_home.dart#L83-L109), [flow_log_view.dart](packages/zuraffa_file_picker/example/lib/src/flow_log_view.dart#L5-L46)

## Verifying the Live Wiring Without Opening a Dialog

Live mode's one untestable-by-hand property is whether the federated registration actually swapped the platform instance — a dialog opening proves it indirectly, but the repository ships an integration test that proves it directly and non-blockingly. Run it on a real OS (macOS is the convenient host here); it asserts the resolved port is a `MethodChannelFilePickerAdapter`, the platform instance is `MethodChannelZuraffaFilePicker`, and the pure-Dart `DefaultZuraffaFilePickerPlatform` did **not** answer. It never opens a dialog, so it is safe to run unattended.

```sh
flutter test integration_test/wiring_test.dart -d macos
```

Sources: [README.md](packages/zuraffa_file_picker/example/README.md#L38-L49), [wiring_test.dart](packages/zuraffa_file_picker/example/integration_test/wiring_test.dart#L24-L47)

For the Simulator side, the widget tests double as executable documentation: `flutter test` drives every port operation over the in-memory adapter — including cancellation and the typed error path — without any platform. That is the automated counterpart to clicking through Simulator mode by hand.

Sources: [README.md](packages/zuraffa_file_picker/example/README.md#L38-L49), [file_picker_flow_test.dart](packages/zuraffa_file_picker/example/test/file_picker_flow_test.dart#L1-L10)

## Troubleshooting

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| `channel-error` in the banner (Live mode) | No native half registered for the target | Run on macOS/Android/iOS with the matching federated package present |
| Every op returns "canceled" in Simulator | A seam is one-shot and was already consumed | Press the relevant **Stage …** button again before running |
| `missing_allowed_extensions` banner | Type *custom* with no extension chips | Select at least one extension chip, then run |
| `flutter pub get` resolves wrong versions | Stale resolution | Re-run from the example dir; siblings are pinned at the fleet version |
| macOS save does nothing | Missing sandbox entitlement | The example already ships read-only + read-write; verify you run the example target |
| Build fails on Android | `minSdk` below 23 | The example pins `minSdk = 23`; keep it |

Sources: [file_picker_home.dart](packages/zuraffa_file_picker/example/lib/src/file_picker_home.dart#L118-L149), [in_memory_file_picker_adapter.dart](packages/zuraffa_file_picker/lib/src/data/file_picker/in_memory_file_picker_adapter.dart#L54-L82), [build.gradle.kts](packages/zuraffa_file_picker/example/android/app/build.gradle.kts#L22-L22)

## Where to Go Next

Now that you can launch and drive both modes, the natural next step is to make the flows repeatable in code: [Testing Picker Flows Without a Platform](10-testing-picker-flows-without-a-platform) shows how the in-memory adapter and widget tests turn these manual clicks into an automated suite. To understand *why* the Live/Simulator split exists and how the port is resolved, continue to [Dependency Injection and the Platform Port Factory Seam](12-dependency-injection-and-the-platform-port-factory-seam) and [Federated Plugin Architecture and Package Responsibilities](11-federated-plugin-architecture-and-package-responsibilities). If you have not yet configured a specific OS, the platform onboarding pages — [Android Onboarding: No Permissions, Minimum SDK 23](6-android-onboarding-no-permissions-minimum-sdk-23), [iOS Onboarding: iOS 14+ With No Permission Strings](7-ios-onboarding-ios-14-with-no-permission-strings), and [macOS Onboarding: Sandbox Entitlements for User-Selected Files](8-macos-onboarding-sandbox-entitlements-for-user-selected-files) — cover the per-platform setup in depth.