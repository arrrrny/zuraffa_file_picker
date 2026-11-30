Dependency injection in `zuraffa_file_picker` is not a framework bolted onto the picker — it is the mechanism that lets a single pure-Dart package behave as a headless, fully-testable library in isolation and as a real OS-backed picker the moment a federated sibling is added to the app. The design turns on one deliberate **seam**: a module-level factory slot that platform packages populate at startup, and that the composition root consults only when the caller has not injected a port of their own. This page dissects that seam, the two registration points that fire at app launch, the GetIt composition root, and the adapter that bridges the wire protocol onto the port. It assumes you already understand the port contract itself; for that, see [The FilePickerPort Contract and FilePickerService Facade](14-the-filepickerport-contract-and-filepickerservice-facade).

Sources: [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L57-L98), [zuraffa_file_picker.dart](packages/zuraffa_file_picker/lib/zuraffa_file_picker.dart#L1-L21)

## The Three-Tier Resolution Chain

Every port in the system is resolved through a single function, `_defaultFilePickerPort`, and that function encodes a strict precedence order. When you construct a `FilePickerService` or call `registerFilePickerDependencies` without an explicit `port`, the resolver asks three questions in sequence: was a port injected by hand, did a platform package register a factory, or neither? The first affirmative answer wins, and the chain always terminates in the pure-Dart `InMemoryFilePickerAdapter` so the package never fails to resolve a port. This ordering is the entire DI contract in miniature — explicit injection is an escape hatch that overrides everything, the platform factory is the automatic federated path, and the in-memory adapter is the floor that guarantees headless operation.

Sources: [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L23-L24), [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L74-L78)

```mermaid
flowchart TD
    A["Caller: FilePickerService(port: ...) or<br/>registerFilePickerDependencies(getIt)"] --> B{"Explicit port injected?"}
    B -- "yes" --> C["Use the injected FilePickerPort<br/>(highest precedence)"]
    B -- "no" --> D{"Platform factory registered?"}
    D -- "yes" --> E["_platformPortFactory.call()<br/>→ MethodChannelFilePickerAdapter"]
    D -- "no" --> F["InMemoryFilePickerAdapter<br/>(pure-Dart floor)"]
```

The three tiers are not merely fallback logic; they are distinct architectural roles, each with a different owner and lifetime. The table below maps each tier to who supplies it, when it applies, and what it buys you.

| Tier | Supplied by | Applies when | Primary benefit |
|------|-------------|--------------|-----------------|
| Explicit `port:` | Application / test code | Caller passes `port:` to the service or composition root | Total control; overrides every default |
| Platform factory | Federated package `registerWith()` | A sibling package is in the dependency graph | Real OS picker with zero manual wiring |
| In-memory default | The app-facing package itself | Nothing else registered | Pure-Dart, headless, scriptable testing |

Sources: [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L87-L98), [in_memory_file_picker_adapter.dart](packages/zuraffa_file_picker/lib/src/data/file_picker/in_memory_file_picker_adapter.dart#L6-L18)

## Two Registration Seams Fire at Startup

A federated platform package wires the stack through **two** coordinated assignments inside a single `registerWith()` method, and understanding why there are two is the crux of the architecture. The first assignment swaps the token-verified `ZuraffaFilePickerPlatform.instance` to a `MethodChannelZuraffaFilePicker` — this is the wire-level seam that the platform interface guards with a private token so only legitimate implementations can claim it. The second assignment calls `setPlatformFilePickerPortFactory`, installing a factory that produces a `MethodChannelFilePickerAdapter` — this is the app-facing seam that the pure-Dart port layer reads. Flutter invokes `registerWith()` automatically when the app starts, so both seams are live before any user code runs, and neither requires the application author to write a single line of wiring.

Sources: [zuraffa_file_picker_android.dart](packages/zuraffa_file_picker_android/lib/zuraffa_file_picker_android.dart#L8-L13), [file_picker_platform_interface.dart](packages/zuraffa_file_picker_platform_interface/lib/src/file_picker_platform_interface.dart#L43-L60)

```mermaid
sequenceDiagram
    participant App
    participant Pkg as Platform Pkg.registerWith()
    participant PI as ZuraffaFilePickerPlatform
    participant Slot as _platformPortFactory
    participant GetIt
    App->>Pkg: Flutter calls registerWith() at startup
    Pkg->>PI: instance = MethodChannelZuraffaFilePicker()
    Note over PI: token-verified wire seam
    Pkg->>Slot: setPlatformFilePickerPortFactory(adapter factory)
    Note over Slot: app-facing port seam
    App->>GetIt: registerFilePickerDependencies(getIt)
    GetIt->>Slot: _defaultFilePickerPort()
    Slot-->>GetIt: MethodChannelFilePickerAdapter
```

The two seams operate at different layers and enforce different guarantees. The platform-interface instance is guarded by `PlatformInterface.verifyToken`, which rejects any implementation not built with the interface's private token — a defensive measure against accidental or malicious interface implementations. The port factory is deliberately unguarded: it is a plain function slot whose only contract is "return a `FilePickerPort`," which is exactly what lets tests substitute `InMemoryFilePickerAdapter.new` for it without ceremony.

| Seam | Type | Guard | Owns | Replaced by |
|------|------|-------|------|-------------|
| Platform instance | `ZuraffaFilePickerPlatform.instance` | Token-verified | Wire protocol / native channel | `MethodChannelZuraffaFilePicker` |
| Port factory | `_platformPortFactory` | None (plain function slot) | App-facing `FilePickerPort` | `MethodChannelFilePickerAdapter` |

Sources: [file_picker_platform_interface.dart](packages/zuraffa_file_picker_platform_interface/lib/src/file_picker_platform_interface.dart#L49-L60), [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L66-L72), [zuraffa_file_picker_ios.dart](packages/zuraffa_file_picker_ios/lib/zuraffa_file_picker_ios.dart#L8-L20)

## registerFilePickerDependencies: The GetIt Composition Root

The composition root is a single top-level function, `registerFilePickerDependencies`, that binds three lazy singletons onto a GetIt instance: the `FilePickerPort`, a `FilePickerService` built on that port, and a `PickFilesUseCase` built on the same port. Because all three are registered as lazy singletons and the service and use case both pull `getIt<FilePickerPort>()`, the resolved port is a **single shared instance** — the wiring test asserts this explicitly with `getIt<FilePickerService>().port, same(port)`. This is the FR-007 requirement made concrete: the entire picker stack is resolvable from the Zuraffa service locator, and it resolves to one coherent object graph rather than three independently constructed adapters.

Sources: [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L80-L98), [wiring_test.dart](packages/zuraffa_file_picker/example/integration_test/wiring_test.dart#L28-L34)

```dart
void registerFilePickerDependencies(GetIt getIt, {FilePickerPort? port}) {
  getIt
    ..registerLazySingleton<FilePickerPort>(
      () => port ?? _defaultFilePickerPort(),
    )
    ..registerLazySingleton<FilePickerService>(
      () => FilePickerService(port: getIt<FilePickerPort>()),
    )
    ..registerLazySingleton<PickFilesUseCase>(
      () => PickFilesUseCase(getIt<FilePickerPort>()),
    );
}
```

The optional `port:` parameter on the composition root is the explicit-injection tier of the resolution chain, surfaced at the composition boundary. Passing it short-circuits the factory entirely, which is precisely what the unit tests exercise when they assert that an injected port wins over every default. The application entrypoint uses the no-argument form and lets the federated factory supply the real adapter, while a test uses the parameterized form to pin a scripted adapter.

| Registration | Type | Depends on | Resolves to |
|--------------|------|-----------|-------------|
| `FilePickerPort` | Lazy singleton | `port:` or `_defaultFilePickerPort()` | Injected / platform / in-memory |
| `FilePickerService` | Lazy singleton | `getIt<FilePickerPort>()` | Shared port instance |
| `PickFilesUseCase` | Lazy singleton | `getIt<FilePickerPort>()` | Same shared port instance |

Sources: [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L87-L98), [main.dart](packages/zuraffa_file_picker/example/lib/main.dart#L17-L20), [file_picker_test.dart](packages/zuraffa_file_picker/test/file_picker_test.dart#L239-L244)

## The MethodChannel Adapter Bridge

The `MethodChannelFilePickerAdapter` is the concrete `FilePickerPort` that the factory produces, and it is the object that actually crosses the seam between the pure-Dart app world and the wire protocol. It implements `FilePickerPort` directly and delegates every operation to a `ZuraffaFilePickerPlatform` instance — defaulting to `ZuraffaFilePickerPlatform.instance` — translating typed option objects into the wire's string-keyed maps on the way out and translating descriptor maps back into typed `PickedFile` entities on the way in. Crucially, both its `platform` and `host` are constructor-injected with sensible ambient defaults, so a test can hand it a mock platform and a fixed host without touching global state. This constructor injection is what makes the adapter itself testable in pure Dart, mirroring the same DI philosophy at a smaller scale.

Sources: [method_channel_file_picker_adapter.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_file_picker_adapter.dart#L21-L34), [method_channel_zuraffa_file_picker.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_zuraffa_file_picker.dart#L9-L13)

```mermaid
classDiagram
    class FilePickerService {
      +FilePickerPort port
      +pickFiles()
      +saveFile()
      +pickDirectory()
    }
    class FilePickerPort {
      <<interface>>
      +pickFiles()
      +saveFile()
      +pickDirectory()
    }
    class InMemoryFilePickerAdapter
    class MethodChannelFilePickerAdapter {
      +ZuraffaFilePickerPlatform platform
      +PickerHost host
    }
    class ZuraffaFilePickerPlatform {
      <<abstract>>
      +instance
    }
    class MethodChannelZuraffaFilePicker
    FilePickerService --> FilePickerPort
    InMemoryFilePickerAdapter ..|> FilePickerPort
    MethodChannelFilePickerAdapter ..|> FilePickerPort
    MethodChannelFilePickerAdapter --> ZuraffaFilePickerPlatform
    MethodChannelZuraffaFilePicker --|> ZuraffaFilePickerPlatform
```

What actually crosses the seam is deliberately narrow and stable: a method name, a request map, and a result of either descriptor maps or a nullable path. The adapter is the only place that knows both vocabularies, which keeps the app-facing port and the native wire contract decoupled — a change to the wire keys touches only the adapter, never the port or the service.

| Direction | App-facing type | Wire representation | Handled by |
|-----------|-----------------|---------------------|------------|
| Request | `FilePickOptions` / `FileSaveOptions` | String-keyed `Map` | Adapter `pickFiles` / `saveFile` |
| Result | `FilePickResult` / `PickedFile` | `List<Map>` descriptors or `null` | Adapter `_toPickedFile` |
| Cancellation | `FilePickResult.canceled` / `null` | `null` from platform | Adapter (`null` → empty result) |

Sources: [method_channel_file_picker_adapter.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_file_picker_adapter.dart#L35-L77), [file_picker_platform_interface.dart](packages/zuraffa_file_picker_platform_interface/lib/src/file_picker_platform_interface.dart#L28-L42)

## The iOS Host Pin: A Seam Refinement

The iOS package's `registerWith()` reveals that the factory seam is not always a trivial one-liner — it is a place to encode platform-specific wiring that cannot live in the shared adapter. Because the Swift plugin serves two distinct native pickers (a document picker and a photo-library picker), the iOS factory pins `PickerHost.ios` explicitly rather than relying on the adapter's ambient `defaultTargetPlatform`. This guarantees that `media`/`image`/`video` requests resolve to the photo library regardless of the host running the test, which the iOS registration suite verifies by asserting the resolved port's `host` equals `PickerHost.ios`. The factory slot thus doubles as a per-platform configuration point, absorbing host quirks so the shared adapter stays platform-agnostic.

Sources: [zuraffa_file_picker_ios.dart](packages/zuraffa_file_picker_ios/lib/zuraffa_file_picker_ios.dart#L9-L19), [registration_test.dart](packages/zuraffa_file_picker_ios/test/registration_test.dart#L66-L72)

The Android and macOS packages, by contrast, register the plain adapter with no host pin, because their native sides route on the resolved source alone and do not need a host override. This divergence is the strongest evidence that the factory seam is the correct architectural location for platform-specific composition: each package customizes its own construction without any change to the shared resolution logic.

| Package | Factory body | Host handling | Reason |
|---------|--------------|---------------|--------|
| Android | `MethodChannelFilePickerAdapter()` | Ambient | Single native document picker |
| macOS | `MethodChannelFilePickerAdapter()` | Ambient | Single native panel pair |
| iOS | `MethodChannelFilePickerAdapter(host: PickerHost.ios)` | Pinned | Dual pickers (document + photo library) |

Sources: [zuraffa_file_picker_android.dart](packages/zuraffa_file_picker_android/lib/zuraffa_file_picker_android.dart#L9-L12), [zuraffa_file_picker_macos.dart](packages/zuraffa_file_picker_macos/lib/zuraffa_file_picker_macos.dart#L9-L12), [method_channel_file_picker_adapter.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_file_picker_adapter.dart#L79-L91)

## Testability: The In-Memory Seam

The floor of the resolution chain, `InMemoryFilePickerAdapter`, is itself a test seam — a scriptable port that records the options it received and resolves each operation to a pre-staged outcome. Its `setNext*` methods let a test or the demonstrator UI stage exactly what the next `pickFiles`, `saveFile`, or `pickDirectory` call will return, and with no script every operation resolves to "canceled," which means production code paths execute headless without a platform. Because the platform factory is a plain function slot, a test can point it at this adapter with `setPlatformFilePickerPortFactory(InMemoryFilePickerAdapter.new)` and then restore the default in `tearDown`, exercising the full GetIt composition root entirely in pure Dart. This is the same seam that powers the demonstrator's "Simulator seams" card, where staged files, paths, and cancellations are surfaced as UI buttons.

Sources: [in_memory_file_picker_adapter.dart](packages/zuraffa_file_picker/lib/src/data/file_picker/in_memory_file_picker_adapter.dart#L18-L52), [file_picker_test.dart](packages/zuraffa_file_picker/test/file_picker_test.dart#L224-L252), [simulator_seams_card.dart](packages/zuraffa_file_picker/example/lib/src/simulator_seams_card.dart#L4-L17)

| Seam method | Stages | Default when unset |
|-------------|--------|--------------------|
| `setNextPickResult` | Next `pickFiles` outcome | `FilePickResult.canceled` |
| `setNextSavePath` | Next `saveFile` path | `null` (canceled) |
| `setNextDirectory` | Next `pickDirectory` path | `null` (canceled) |

Sources: [in_memory_file_picker_adapter.dart](packages/zuraffa_file_picker/lib/src/data/file_picker/in_memory_file_picker_adapter.dart#L32-L62)

## Resolution Precedence at a Glance

The following decision table is the complete behavioral contract of the seam, distilled from the unit tests that characterize it. Reading down the "Result" column is reading the resolver's logic: an injected port always wins, a registered factory supplies the port next, and the in-memory adapter is the guaranteed terminus.

| Injected `port:` | Factory registered | Resolved `FilePickerPort` | Verified by |
|------------------|--------------------|-----------------------------|-------------|
| yes | (ignored) | The injected instance | "an injected port wins over every default" |
| no | yes | Factory's adapter | "the platform factory supplies the port" |
| no | no | `InMemoryFilePickerAdapter` | "registers port, service and use case" |

Sources: [file_picker_test.dart](packages/zuraffa_file_picker/test/file_picker_test.dart#L231-L252), [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L74-L98)

## Where to Go Next

Having traced how the port is injected and how the platform factory bridges the wire onto it, the natural next step is to see the internal layering that the injected port sits within — the port, service, use case, and entities that the composition root assembles — in [Clean Architecture Layers: Port, Service, Use Case, Entities](13-clean-architecture-layers-port-service-use-case-entities). To see how the federated packages divide responsibility and why each owns its own `registerWith()`, read [Federated Plugin Architecture and Package Responsibilities](11-federated-plugin-architecture-and-package-responsibilities). And to understand what the `MethodChannelFilePickerAdapter` actually transmits across the seam, continue to [Wire Vocabulary, MethodChannel Contract, and Safe Fallbacks](18-wire-vocabulary-methodchannel-contract-and-safe-fallbacks).