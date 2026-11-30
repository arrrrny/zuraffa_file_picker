This page explains how `zuraffa_file_picker` splits into **five coordinated Dart packages** and why that split matters. The design follows Flutter's **federated plugin** convention: apps depend on one pure-Dart facade, while each operating system contributes an implementation package that plugs itself in at startup. Understanding the boundaries between these packages is the prerequisite for reading how the [dependency injection seam](12-dependency-injection-and-the-platform-port-factory-seam) and the [clean architecture layers](13-clean-architecture-layers-port-service-use-case-entities) fit together.

## The Five Packages and Their Roles

The fleet is deliberately layered so that the app-facing package stays **pure Dart** and testable without a platform, while the native work is quarantined in sibling packages. The core package `zuraffa_file_picker` owns the `FilePickerPort` contract, the typed entities, the use case, and an in-memory default adapter. The `zuraffa_file_picker_platform_interface` package owns the wire vocabulary and the `MethodChannel` client that native code implements. The three remaining packages — `_android`, `_ios`, and `_macos` — are thin registration shims plus native Kotlin/Swift plugin classes.

| Package | Layer | Depends on | Responsibility |
| --- | --- | --- | --- |
| `zuraffa_file_picker` | App-facing facade | `zuraffa`, `json_annotation`, `zorphy_annotation` | Port, entities, use case, in-memory adapter, DI registration |
| `zuraffa_file_picker_platform_interface` | Contract | `zuraffa_file_picker`, `plugin_platform_interface` | Wire vocabulary, `MethodChannel` client, port-to-native bridge |
| `zuraffa_file_picker_android` | Platform impl | core + platform_interface | `registerWith()` shim + Kotlin SAF plugin |
| `zuraffa_file_picker_ios` | Platform impl | core + platform_interface | `registerWith()` shim + Swift document/photo plugin |
| `zuraffa_file_picker_macos` | Platform impl | core + platform_interface | `registerWith()` shim + Swift open/save panel plugin |

Sources: [pubspec.yaml](packages/zuraffa_file_picker/pubspec.yaml#L1-L30), [pubspec.yaml](packages/zuraffa_file_picker_platform_interface/pubspec.yaml#L1-L27), [zuraffa_file_picker.dart](packages/zuraffa_file_picker/lib/zuraffa_file_picker.dart#L1-L34)

## How the Pieces Fit: The Federation Diagram

The dependency arrows all point **inward** toward the core. The platform interface sits between the core and the platform implementations, so native packages never reach into the core's internals directly — they program against the shared contract. The diagram below shows the compile-time dependency direction and the runtime registration path that activates a platform.

```mermaid
graph TD
    App["Your App"] --> Core["zuraffa_file_picker<br/>(pure Dart facade)"]
    App -. "adds one platform pkg" .-> Impl["zuraffa_file_picker_android / _ios / _macos"]
    Core --> Zuraffa["zuraffa framework"]
    PI["zuraffa_file_picker_platform_interface"] --> Core
    PI --> PPI["plugin_platform_interface"]
    Impl --> Core
    Impl --> PI
    Impl -. "registerWith() at startup" .-> PI
    Impl -. "native channel 'zuraffa_file_picker'" .-> Native["Kotlin / Swift plugin"]

    classDef core fill:#e8f0fe,stroke:#4285f4;
    classDef contract fill:#fce8e6,stroke:#ea4335;
    classDef impl fill:#e6f4ea,stroke:#34a853;
    class Core core; class PI,PPI contract; class Impl,Native impl;
```

The critical property is that the app depends on **one** package for its API surface, and the platform package is an *additive* dependency. Nothing in the core imports a platform package; the linkage is inverted through a registration callback, which is the subject of the [platform port factory seam](12-dependency-injection-and-the-platform-port-factory-seam).

Sources: [zuraffa_file_picker.dart](packages/zuraffa_file_picker/lib/zuraffa_file_picker.dart#L1-L34), [zuraffa_file_picker_platform_interface.dart](packages/zuraffa_file_picker_platform_interface/lib/zuraffa_file_picker_platform_interface.dart#L1-L14), [zuraffa_file_picker_android.dart](packages/zuraffa_file_picker_android/lib/zuraffa_file_picker_android.dart#L1-L13)

## The Flutter Plugin Declaration: `implements` and `dartPluginClass`

Federation is not just a naming convention — it is wired into each platform package's `pubspec.yaml` through the `flutter.plugin` block. Every implementation package declares `implements: zuraffa_file_picker`, which tells Flutter this package satisfies the app-facing plugin, and names both a native `pluginClass` and a `dartPluginClass`. The `dartPluginClass` is the Dart entrypoint Flutter calls at startup; the `pluginClass` is the native class that receives the `MethodChannel` calls.

| Package | `implements` | `pluginClass` (native) | `dartPluginClass` (Dart entry) |
| --- | --- | --- | --- |
| Android | `zuraffa_file_picker` | `com.zuraffa.file_picker.ZuraffaFilePickerPlugin` | `ZuraffaFilePickerAndroid` |
| iOS | `zuraffa_file_picker` | `ZuraffaFilePickerPlugin` (Swift) | `ZuraffaFilePickerIOS` |
| macOS | `zuraffa_file_picker` | `ZuraffaFilePickerPlugin` (Swift) | `ZuraffaFilePickerMacOS` |

Because each native plugin binds the **same channel name** — `zuraffa_file_picker` — the Dart-side `MethodChannelZuraffaFilePicker` client works unchanged across all three platforms. The channel name is defined once on the Dart side and mirrored by the Kotlin `CHANNEL_NAME` constant and the Swift `channelName` constant.

Sources: [pubspec.yaml](packages/zuraffa_file_picker_android/pubspec.yaml#L14-L23), [pubspec.yaml](packages/zuraffa_file_picker_ios/pubspec.yaml#L14-L22), [pubspec.yaml](packages/zuraffa_file_picker_macos/pubspec.yaml#L14-L22), [method_channel_zuraffa_file_picker.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_zuraffa_file_picker.dart#L9-L13)

## The Registration Seam: What `registerWith()` Actually Does

Each `dartPluginClass` exposes a single static `registerWith()` method that Flutter invokes during app startup. This method performs **two** assignments that together complete the federation. First it installs the `MethodChannelZuraffaFilePicker` as the platform interface's `instance`, so the wire client becomes the active native implementation. Second it calls `setPlatformFilePickerPortFactory`, handing the core package a factory that produces the real `MethodChannelFilePickerAdapter`. Until a platform package runs this, the core defaults to its `InMemoryFilePickerAdapter`.

The iOS package adds one deliberate refinement: it pins `PickerHost.ios` into the adapter factory. Because the Swift plugin serves **two** pickers (document and photo library), the host must be explicit so media routing resolves correctly regardless of the test host's ambient platform.

| Package | Sets `ZuraffaFilePickerPlatform.instance` | Passes `host` to adapter |
| --- | --- | --- |
| Android | `MethodChannelZuraffaFilePicker()` | ambient (no pin) |
| iOS | `MethodChannelZuraffaFilePicker()` | `PickerHost.ios` (pinned) |
| macOS | `MethodChannelZuraffaFilePicker()` | ambient (no pin) |

Sources: [zuraffa_file_picker_android.dart](packages/zuraffa_file_picker_android/lib/zuraffa_file_picker_android.dart#L8-L13), [zuraffa_file_picker_ios.dart](packages/zuraffa_file_picker_ios/lib/zuraffa_file_picker_ios.dart#L8-L20), [zuraffa_file_picker_macos.dart](packages/zuraffa_file_picker_macos/lib/zuraffa_file_picker_macos.dart#L8-L13), [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L57-L78)

## The Platform Interface as the Shared Contract

The `zuraffa_file_picker_platform_interface` package is the **hinge** of the federation. It defines three things every platform package reuses: the `FilePickerWire` vocabulary of stable method and key strings, the abstract `ZuraffaFilePickerPlatform` contract with a token-verified `instance`, and the `MethodChannelZuraffaFilePicker` client. It also ships `MethodChannelFilePickerAdapter`, which bridges the native descriptor maps back onto the typed `FilePickerPort`.

A subtle but important design choice lives here: the interface carries a `DefaultZuraffaFilePickerPlatform` whose every method returns "dismissed" (`null`). This makes the contract **safe to depend on before any platform package loads** — tests and pure-Dart hosts get a no-op rather than a crash. The token mechanism (`PlatformInterface.verifyToken`) prevents unrelated packages from accidentally claiming the singleton.

Sources: [file_picker_platform_interface.dart](packages/zuraffa_file_picker_platform_interface/lib/src/file_picker_platform_interface.dart#L6-L91), [method_channel_zuraffa_file_picker.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_zuraffa_file_picker.dart#L9-L37), [method_channel_file_picker_adapter.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_file_picker_adapter.dart#L21-L33)

## Mono-Versioning: One Version Across the Fleet

All five packages share the **same version** (`7.6.1`) and the same `repository` and `issue_tracker` URLs. This is deliberate **fleet mono-versioning**: the app-facing package and every platform sibling advance in lockstep, so a consumer never has to reason about a compatibility matrix between core and platform versions. The dependency constraints between siblings are pinned to the same major (`^7.6.1`), which keeps the resolved graph internally consistent.

| Property | Value across all five packages |
| --- | --- |
| Version | `7.6.1` |
| SDK constraint | `^3.11.0` |
| Flutter constraint | `>=3.41.0` (platform/interface packages) |
| Repository | `github.com/arrrrny/zuraffa_file_picker` |

Sources: [pubspec.yaml](packages/zuraffa_file_picker/pubspec.yaml#L1-L30), [pubspec.yaml](packages/zuraffa_file_picker_platform_interface/pubspec.yaml#L1-L27), [pubspec.yaml](packages/zuraffa_file_picker_android/pubspec.yaml#L1-L35)

The mechanics of how these versions are bumped and published together are covered in [Fleet Mono-Versioning and the Publish Pipeline](27-fleet-mono-versioning-and-the-publish-pipeline), and the per-member test story in [Test Strategy Across the Federated Members](26-test-strategy-across-the-federated-members).

## Where to Go Next

Now that the package boundaries and the registration path are clear, follow the wiring inward. [Dependency Injection and the Platform Port Factory Seam](12-dependency-injection-and-the-platform-port-factory-seam) traces exactly how `setPlatformFilePickerPortFactory` and `registerFilePickerDependencies` turn a registered platform package into a resolvable `FilePickerService`. Then [Clean Architecture Layers: Port, Service, Use Case, Entities](13-clean-architecture-layers-port-service-use-case-entities) shows how the core package organizes those pieces internally. To see how a native side fulfills the contract, continue to [Android Storage Access Framework Internals and Cache Snapshots](23-android-storage-access-framework-internals-and-cache-snapshots), [iOS Document Picker, Export, and Directory Flows](24-ios-document-picker-export-and-directory-flows), or [macOS Non-Modal Open and Save Panels](25-macos-non-modal-open-and-save-panels).