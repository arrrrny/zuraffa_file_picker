This page dissects the four concentric layers that make `zuraffa_file_picker` testable without a platform: the **entities** that carry data, the **port** that declares the contract, the **use case** that expresses business intent, and the **service** that faces the application. The scope is deliberately narrow — *why each layer exists, what it is allowed to know, and in which direction dependencies are permitted to point*. Once you can name the layer a piece of code belongs to, the rest of the wiki becomes a set of drill-downs into individual rings rather than a flat wall of APIs.

Sources: [zuraffa_file_picker.dart](packages/zuraffa_file_picker/lib/zuraffa_file_picker.dart#L1-L35), [spec.md](specs/001-file-picker-port/spec.md#L1-L30)

## The Four Layers and the One Rule That Governs Them

Clean architecture is not a folder convention; it is a **dependency rule**. Source-level dependencies may only point *inward*, from the volatile outer rings toward the stable inner ones. In this repository the innermost ring is the entity set (plain immutable data plus enums), the port sits immediately outside it as a pure abstract contract, the use case wraps the port in an invocation, and the service is the outermost app-facing object that also owns the only adapter shipped inside the package. Nothing in the inner rings imports Flutter, a MethodChannel, or a native type — the domain files import nothing but sibling entities and the Zuraffa framework.

```mermaid
graph TD
    subgraph APP["Application code"]
        S["FilePickerService<br/>facade + validation"]
        UC["PickFilesUseCase<br/>UseCase&lt;FilePickResult, FilePickOptions&gt;"]
    end
    subgraph DOMAIN["Domain ring (pure Dart)"]
        P["FilePickerPort<br/>abstract contract"]
        E["Entities<br/>PickedFile · FilePickResult<br/>FilePickOptions · FileSaveOptions · enums"]
        R["PickerSourceRouter<br/>routing authority"]
    end
    subgraph DATA["Data ring (adapters)"]
        IM["InMemoryFilePickerAdapter<br/>scripted, pure Dart"]
        MC["MethodChannelFilePickerAdapter<br/>wire → entities"]
    end
    subgraph NATIVE["Outermost"]
        PI["ZuraffaFilePickerPlatform<br/>MethodChannel"]
        OS["Kotlin / Swift plugins"]
    end

    S --> P
    S -.-> IM
    UC --> P
    P --> E
    R --> E
    IM -.-> P
    MC -.-> P
    MC --> R
    MC --> PI
    PI --> OS

    classDef inner fill:#eef,stroke:#446;
    class E,P,R inner;
```

The dashed arrows are the **inversions**: the data ring *implements* the port rather than the port depending on the data ring, which is precisely what allows the same application code to run against a scripted in-memory adapter in a unit test and against the real OS picker in production without a single conditional. The table below is the practical contract for the whole package — if a change would violate the "must not know" column, it belongs in a different ring.

| Layer | Home file | Responsibility | May depend on | Must not know about |
| --- | --- | --- | --- | --- |
| Entities | `domain/entities/**` | Carry data and derived value semantics | Sibling entities, enums, Zorphy annotations | Flutter, MethodChannel, adapters, I/O |
| Port | `domain/file_picker_port.dart` | Declare the three operations | Entities | Any implementation, any platform |
| Use case | `domain/usecases/pick_files_usecase.dart` | Express one business invocation, honor cancellation | Port, entities, Zuraffa `UseCase` | Flutter, statics, adapters |
| Service | `file_picker_service.dart` | App-facing facade + fail-fast input validation | Port, entities, use case, default adapter | Native code, wire vocabulary |
| Data (adapters) | `data/**`, platform-interface package | Implement the port over a real mechanism | Port, entities, router, platform interface | Application services, UI |

Sources: [file_picker_port.dart](packages/zuraffa_file_picker/lib/src/domain/file_picker_port.dart#L1-L33), [pick_files_usecase.dart](packages/zuraffa_file_picker/lib/src/domain/usecases/pick_files_usecase.dart#L1-L23), [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L1-L55), [in_memory_file_picker_adapter.dart](packages/zuraffa_file_picker/lib/src/data/file_picker/in_memory_file_picker_adapter.dart#L1-L18)

## Entities: The Innermost Ring

Entities are the only ring with no abstractions inside it, and they are correspondingly boring in the best sense: immutable value objects with a generated `copyWith`, field-wise equality, and JSON round-tripping. `PickedFile` is declared as an abstract `$PickedFile` annotated with `@Zorphy(generateJson: true)`, and the generator emits the concrete class plus serialization as `part` files, so the entity's *shape* is the hand-written declaration while its *boilerplate* is mechanical. The four fields — `path`, `name`, `size`, and an optional `mimeType` — are the exact set apps reach for, and the doc comment states the invariant that makes the entity safe: bytes are always readable from `path` because adapters copy picked documents into app-accessible storage, so no content-URI or security-scoped bookkeeping leaks into the domain.

Sources: [picked_file.dart](packages/zuraffa_file_picker/lib/src/domain/entities/picked_file/picked_file.dart#L1-L24), [picked_file.zorphy.dart](packages/zuraffa_file_picker/lib/src/domain/entities/picked_file/picked_file.zorphy.dart#L1-L43)

The result and option entities carry the layer's most important semantic decision. `FilePickResult` models cancellation as **absence of data** rather than as a control-flow event: `files` defaults to an empty list, the `canceled` constant is just the default instance, and `isCanceled` is a derived getter over `files.isEmpty`. Because the entity encodes the rule, every layer above it inherits cancellation-as-a-value for free — the port's documentation, the adapter's `null` handling, and the service's return type all agree without any of them implementing a check.

| Entity | Kind | Notable derived behavior | Cancellation shape |
| --- | --- | --- | --- |
| `PickedFile` | Zorphy entity | `copyWith`, `copyWithField`, equality, JSON | n/a |
| `FilePickResult` | Value object | `isCanceled` from `files.isEmpty`; `canceled` constant | Empty `files` list |
| `FilePickOptions` | Immutable request | `toString` for diagnostics; `source` defaults to `auto` | n/a |
| `FileSaveOptions` | Immutable request | `bytes` optional; `toString` reports byte count only | `null` path |
| `FileType` / `PickerSource` / `PickerHost` | Enums | Closed vocabularies; `.name` used on the wire | n/a |

Sources: [file_pick_result.dart](packages/zuraffa_file_picker/lib/src/domain/entities/file_pick_result/file_pick_result.dart#L1-L19), [file_pick_options.dart](packages/zuraffa_file_picker/lib/src/domain/entities/file_pick_options/file_pick_options.dart#L1-L43), [file_save_options.dart](packages/zuraffa_file_picker/lib/src/domain/entities/file_save_options/file_save_options.dart#L1-L21), [file_type.dart](packages/zuraffa_file_picker/lib/src/domain/entities/enums/file_type.dart#L1-L22)

The enums are worth reading as a layer statement in their own right. `FileType` is a *user intent* vocabulary (`any`, `media`, `image`, `video`, `audio`, `custom`) with no platform leakage, while `PickerHost` exists solely so an adapter can be told which host it serves without reading `defaultTargetPlatform` — a seam that keeps routing testable. `PickerSource` is the escape hatch that lets a caller force `document` or `photoLibrary` while defaulting to `auto`, and its doc comment explicitly states that off iOS the photo source degrades to the document picker. Deeper treatment of the generated members lives in [PickedFile Entity, Zorphy Generation, and Serialization](16-pickedfile-entity-zorphy-generation-and-serialization), and the filter semantics in [Choosing a File Type Filter and Extension List](5-choosing-a-file-type-filter-and-extension-list).

Sources: [picker_host.dart](packages/zuraffa_file_picker/lib/src/domain/entities/enums/picker_host.dart#L1-L2), [picker_source.dart](packages/zuraffa_file_picker/lib/src/domain/entities/enums/picker_source.dart#L1-L21), [method_channel_file_picker_adapter.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_file_picker_adapter.dart#L26-L33)

## The Port: A Contract, Not a Platform Handle

`FilePickerPort` is a three-method abstract class and nothing else — no base class, no platform interface inheritance, no Flutter types. That purity is the whole point: consumers program against the port, platform adapters implement it, and the default implementation is a pure-Dart scripted adapter, so the contract can be exercised in a `test` run with no plugin registered. The doc comment also fixes the cancellation contract at the boundary ("never an exception"), which is what makes the empty-result convention enforceable rather than merely conventional.

| Operation | Input entity | Success value | Canceled value |
| --- | --- | --- | --- |
| `pickFiles` | `FilePickOptions` | `FilePickResult` with ≥1 `PickedFile` | `FilePickResult.canceled` (empty `files`) |
| `saveFile` | `FileSaveOptions` | Saved document path (readable snapshot) | `null` |
| `pickDirectory` | `initialDirectory` (nullable `String`) | Selected directory path | `null` |

Sources: [file_picker_port.dart](packages/zuraffa_file_picker/lib/src/domain/file_picker_port.dart#L5-L33), [file_pick_result.dart](packages/zuraffa_file_picker/lib/src/domain/entities/file_pick_result/file_pick_result.dart#L3-L18)

Two structural consequences follow from the port being an interface rather than a class hierarchy. First, **implementations are substitutable at the object level**, which is exactly what the test suite exploits when it swaps a scripted adapter under the service. Second, because the port lives in the app-facing package while the real adapter lives in a *different* package (`zuraffa_file_picker_platform_interface`), the inversion is enforced at package granularity: the app-facing package does not merely avoid importing the implementation, it cannot import it. The full contract walkthrough is in [The FilePickerPort Contract and FilePickerService Facade](14-the-filepickerport-contract-and-filepickerservice-facade).

Sources: [zuraffa_file_picker.dart](packages/zuraffa_file_picker/lib/zuraffa_file_picker.dart#L23-L34), [method_channel_file_picker_adapter.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_file_picker_adapter.dart#L1-L21)

## The Use Case: One Business Invocation, One Object

`PickFilesUseCase` extends Zuraffa's `UseCase<FilePickResult, FilePickOptions>` and holds a single dependency, the port. Its `execute` method is two statements: `cancelToken?.throwIfCancelled()` and `return _port.pickFiles(params)`. That minimalism is deliberate and is asserted by the class doc comment — *pure, no statics, no Flutter* — because a use case is the ring where business rules accumulate, and every ambient dependency added here is a rule that can no longer be tested in isolation. The inherited `call()` wrapper additionally folds the result into a Zuraffa `Result`, so callers can choose between a raw value and an explicit failure channel without the use case knowing which they picked.

Sources: [pick_files_usecase.dart](packages/zuraffa_file_picker/lib/src/domain/usecases/pick_files_usecase.dart#L7-L23), [file_picker_test.dart](packages/zuraffa_file_picker/test/file_picker_test.dart#L202-L221)

The service and the use case are frequently confused, so the distinction is worth stating as a comparison rather than a definition. The service is a **facade over the whole port** (three operations) plus a validation gate; the use case is a **single invocation** of one operation with cancellation semantics. Neither delegates to the other in the current wiring — they are two independent consumers of the same port, which is why registration constructs both from the same `FilePickerPort` instance.

| Concern | `FilePickerService` | `PickFilesUseCase` |
| --- | --- | --- |
| Scope | All three port operations | `pickFiles` only |
| Extra behavior | Fail-fast validation of `FileType.custom` | Cancellation token check, `Result` via `call()` |
| Base type | Plain class | Zuraffa `UseCase<R, P>` |
| Typical consumer | App/UI code | Domain workflows needing cancellation |
| Constructed from | `FilePickerPort` (or default adapter) | `FilePickerPort` |

Sources: [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L19-L54), [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L87-L98), [file_picker_test.dart](packages/zuraffa_file_picker/test/file_picker_test.dart#L188-L200)

Cancellation tokens deserve their own page and get one — see [PickFilesUseCase and Cancellation Tokens](17-pickfilesusecase-and-cancellation-tokens). The layering-relevant fact is only this: the token is a parameter of the use case invocation, never a field of the port, so the port's contract stays free of framework types.

Sources: [pick_files_usecase.dart](packages/zuraffa_file_picker/lib/src/domain/usecases/pick_files_usecase.dart#L15-L22), [file_picker_port.dart](packages/zuraffa_file_picker/lib/src/domain/file_picker_port.dart#L15-L32)

## The Service: Facade Plus the Only Validation Gate

`FilePickerService` is the object applications actually hold. It exposes `port` publicly, defaults it to `InMemoryFilePickerAdapter` when none is injected, and re-exports the port type so a single import gives consumers both the facade and the contract. Its three methods are thin — `saveFile` and `pickDirectory` are one-line delegations — with exactly one piece of real logic: `pickFiles` rejects `FileType.custom` with an empty `allowedExtensions` by throwing `ZuraffaPlatformException(code: 'missing_allowed_extensions')` *before* touching the port.

Sources: [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L11-L43), [file_picker_test.dart](packages/zuraffa_file_picker/test/file_picker_test.dart#L161-L185)

That placement is a layer decision, not an accident. Validation lives in the service because it is a **policy about caller intent**, and both inner rings must stay ignorant of it: entities cannot validate because they are dumb values, and the port cannot validate because every adapter would have to re-implement the same check (and a native side reached over a MethodChannel is the worst place to discover a wiring typo). Note also that `pickFiles` is *not* declared `async` — the guard throws synchronously, so a malformed request fails at the call site rather than inside a future the caller may never await. The error taxonomy behind that code is documented in [Typed Validation Errors and Fail-Fast Wiring Mistakes](15-typed-validation-errors-and-fail-fast-wiring-mistakes).

Sources: [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L26-L43), [file_type.dart](packages/zuraffa_file_picker/lib/src/domain/entities/enums/file_type.dart#L17-L21)

## The Data Ring: Adapters That Implement the Port

Two adapters implement `FilePickerPort`, and comparing them is the fastest way to see what the ring is for. `InMemoryFilePickerAdapter` is pure Dart, records the options each call received (`lastPickOptions`, `lastSaveOptions`, `lastDirectoryInitial`), and scripts one-shot outcomes through `setNextPickResult` / `setNextSavePath` / `setNextDirectory`; because the script is consumed in a `finally` block, an unscripted call deterministically reports "the user canceled". `MethodChannelFilePickerAdapter` is the production adapter: it serializes typed options into the wire vocabulary, resolves the picker source through `PickerSourceRouter`, and rebuilds typed entities from native descriptor maps, degrading malformed fields to safe defaults instead of throwing.

| Aspect | `InMemoryFilePickerAdapter` | `MethodChannelFilePickerAdapter` |
| --- | --- | --- |
| Package | `zuraffa_file_picker` (data ring) | `zuraffa_file_picker_platform_interface` |
| Mechanism | Scripted fields, no I/O | `MethodChannel` via `ZuraffaFilePickerPlatform` |
| Inputs | Records options for assertions | Serializes to wire keys |
| Outputs | Scripted value or canceled default | Descriptor maps → `PickedFile` |
| Failure mode | Never fails | Malformed field degrades (`size` 0, `mimeType` null) |
| Host awareness | None | `PickerHost` (pinned to `ios` by the iOS package) |

Sources: [in_memory_file_picker_adapter.dart](packages/zuraffa_file_picker/lib/src/data/file_picker/in_memory_file_picker_adapter.dart#L6-L83), [method_channel_file_picker_adapter.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_file_picker_adapter.dart#L35-L98), [zuraffa_file_picker_ios.dart](packages/zuraffa_file_picker_ios/lib/zuraffa_file_picker_ios.dart#L9-L19)

The adapter ring is also where the dependency rule becomes visible in `import` statements: the in-memory adapter imports only `../../domain/**`, and the MethodChannel adapter imports the app-facing package's barrel plus `flutter/foundation.dart` — never a service, never a use case. Adapters are *mechanism*, and mechanism is the thing the inner rings were designed not to depend on. Wire-level detail belongs to [Wire Vocabulary, MethodChannel Contract, and Safe Fallbacks](18-wire-vocabulary-methodchannel-contract-and-safe-fallbacks) and [Bridging Native Descriptor Maps onto Typed Entities](19-bridging-native-descriptor-maps-onto-typed-entities); the pure-Dart testing payoff is in [Testing Picker Flows Without a Platform](10-testing-picker-flows-without-a-platform).

Sources: [in_memory_file_picker_adapter.dart](packages/zuraffa_file_picker/lib/src/data/file_picker/in_memory_file_picker_adapter.dart#L1-L4), [method_channel_file_picker_adapter.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_file_picker_adapter.dart#L1-L4), [zuraffa_file_picker.dart](packages/zuraffa_file_picker/lib/zuraffa_file_picker.dart#L23-L34)

## How the Layers Compose at Runtime

Composition is where the rings meet, and the sequence below shows both available paths through the stack. The application may call the service (validation, then port) or the use case (cancellation check, then port); from the port onward the path is identical, and only the *identity* of the adapter differs between a test run and a shipped app. The native hop exists solely in the production configuration, which is why the pure-Dart suite never needs a plugin, a simulator, or a platform channel mock.

```mermaid
sequenceDiagram
    participant App
    participant Svc as FilePickerService
    participant UC as PickFilesUseCase
    participant Port as FilePickerPort
    participant AD as Adapter
    participant PI as ZuraffaFilePickerPlatform
    participant OS as Native plugin

    App->>Svc: pickFiles(FilePickOptions)
    Svc->>Svc: validate custom + extensions
    Svc->>Port: pickFiles(options)
    App->>UC: execute(options, cancelToken)
    UC->>UC: throwIfCancelled()
    UC->>Port: pickFiles(options)
    Port->>AD: dynamic dispatch
    alt In-memory (tests)
        AD-->>Port: scripted FilePickResult
    else MethodChannel (production)
        AD->>PI: pickFiles(wire map)
        PI->>OS: invokeMethod
        OS-->>PI: descriptor maps or null
        PI-->>AD: List&lt;Map&gt;?
        AD-->>Port: FilePickResult (null → canceled)
    end
    Port-->>Svc: FilePickResult
    Port-->>UC: FilePickResult
```

Registration is a single function that constructs all three inner objects from one port instance, which is what guarantees the service and the use case can never end up talking to different adapters. Precedence is explicit and total: an injected `port` wins, otherwise a factory installed by a federated platform package supplies the real adapter, otherwise the in-memory default answers.

| Registration order | Registered type | Resolved from | Purpose |
| --- | --- | --- | --- |
| 1 | `FilePickerPort` | injected `port` → platform factory → `InMemoryFilePickerAdapter` | Single swap point for the whole stack |
| 2 | `FilePickerService` | `getIt<FilePickerPort>()` | App-facing facade |
| 3 | `PickFilesUseCase` | `getIt<FilePickerPort>()` | Cancellable invocation |

Sources: [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L57-L98), [file_picker_test.dart](packages/zuraffa_file_picker/test/file_picker_test.dart#L224-L253), [zuraffa_file_picker_android.dart](packages/zuraffa_file_picker_android/lib/zuraffa_file_picker_android.dart#L8-L13)

The factory seam itself — how `registerWith()` on each federated sibling installs the port before the app's first frame — is the subject of [Dependency Injection and the Platform Port Factory Seam](12-dependency-injection-and-the-platform-port-factory-seam), and the package-level responsibilities behind the diagram are in [Federated Plugin Architecture and Package Responsibilities](11-federated-plugin-architecture-and-package-responsibilities).

Sources: [zuraffa_file_picker_ios.dart](packages/zuraffa_file_picker_ios/lib/zuraffa_file_picker_ios.dart#L9-L19), [zuraffa_file_picker_macos.dart](packages/zuraffa_file_picker_macos/lib/zuraffa_file_picker_macos.dart#L8-L13), [zuraffa_file_picker_android.dart](packages/zuraffa_file_picker_android/lib/zuraffa_file_picker_android.dart#L8-L13)

## Deciding Where New Code Belongs

The layer model earns its keep at edit time, when you must choose a home for something new. The routing table below is the decision procedure distilled from the existing code: locate the *kind* of change, and the ring follows. The right-hand column names the failure you get if you put it one ring too far in — each of these is a real coupling that the current structure avoids.

| You need to… | Put it in | Because | If you put it deeper |
| --- | --- | --- | --- |
| Add a field to a picked file | Entity + Zorphy regen | Data shape is the innermost fact | Port/adapters must change in lockstep |
| Add a picker operation | Port + all adapters + service | The contract is the widest blast radius | Service becomes the de-facto contract |
| Add a caller-mistake check | Service | Policy about intent, not about data | Every adapter re-implements it |
| Add a cancellable workflow | Use case | Cancellation is invocation-scoped | Port acquires framework types |
| Choose photo vs document source | `PickerSourceRouter` (domain) | One authority, adapters only switch | Native sides re-derive the rule |
| Talk to native code | Adapter (data ring) | Mechanism isolation | Domain imports Flutter |
| Script a test outcome | `InMemoryFilePickerAdapter` | Tests substitute at the port | Tests depend on a platform |

Sources: [picker_source_router.dart](packages/zuraffa_file_picker/lib/src/domain/picker_source_router.dart#L5-L28), [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L26-L43), [pick_files_usecase.dart](packages/zuraffa_file_picker/lib/src/domain/usecases/pick_files_usecase.dart#L7-L22)

Two anti-patterns are structurally impossible here and worth preserving deliberately. A **service that reaches past the port** to a platform type would invert the dependency arrow; today the service imports only `zuraffa`, the data adapter, and domain files, so the compiler enforces the rule. An **entity with behavior beyond derived getters** would drag policy into the innermost ring; today the only computed member on the result type is `isCanceled`, and `FileSaveOptions.toString` redacts bytes to a count rather than formatting content.

Sources: [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L1-L9), [file_pick_result.dart](packages/zuraffa_file_picker/lib/src/domain/entities/file_pick_result/file_pick_result.dart#L14-L18), [file_save_options.dart](packages/zuraffa_file_picker/lib/src/domain/entities/file_save_options/file_save_options.dart#L17-L20)

## Verifying That the Layers Hold

The layer structure is not aspirational — it is asserted by a **pure Dart suite with no Flutter import**, which is only possible because the inner rings have no platform dependencies. Each group in the suite pins one ring: the enum vocabulary, the entity's value semantics, the result's cancellation rule, the adapter's script/state machine, the service's routing and validation, the use case's `Result` and cancellation behavior, and the DI wiring that binds port, service, and use case together.

| Suite group | Ring under test | Representative assertion |
| --- | --- | --- |
| `file type enum (FR-004)` | Entities | Exactly six filters, in order |
| `picked-file entity (FR-002)` | Entities | `copyWith`, equality, JSON round-trip |
| `pick result (FR-001 …)` | Entities | Dismissed picker is empty, not an exception |
| `in-memory adapter (FR-005)` | Data | One-shot scripts; options recorded |
| `FilePickerService (FR-001/FR-004)` | Service | Injected port wins; typed error on bad wiring |
| `PickFilesUseCase (FR-003)` | Use case | `UseCase` subtype; `call()` folds into `Result` |
| `DI wiring (FR-007)` | Composition | Port, service, use case resolve to one stack |

Sources: [file_picker_test.dart](packages/zuraffa_file_picker/test/file_picker_test.dart#L1-L24), [file_picker_test.dart](packages/zuraffa_file_picker/test/file_picker_test.dart#L73-L186), [file_picker_test.dart](packages/zuraffa_file_picker/test/file_picker_test.dart#L188-L253), [spec.md](specs/001-file-picker-port/spec.md#L20-L30)

The cross-package suite in `zuraffa_file_picker_platform_interface` covers the remaining seam — the wire vocabulary, the canceled-by-default fallback, and the adapter bridge — which is the data ring's own verification story rather than the domain's. The full per-package strategy is in [Test Strategy Across the Federated Members](26-test-strategy-across-the-federated-members).

Sources: [method_channel_port_test.dart](packages/zuraffa_file_picker_platform_interface/test/method_channel_port_test.dart#L1-L1), [file_picker_platform_interface.dart](packages/zuraffa_file_picker_platform_interface/lib/src/file_picker_platform_interface.dart#L77-L91)

## Where to Go Next

With the rings named, the natural next step is to read the contract and its facade in full — [The FilePickerPort Contract and FilePickerService Facade](14-the-filepickerport-contract-and-filepickerservice-facade) — then follow whichever ring your task touches: [Typed Validation Errors and Fail-Fast Wiring Mistakes](15-typed-validation-errors-and-fail-fast-wiring-mistakes) for the service's guard, [PickFilesUseCase and Cancellation Tokens](17-pickfilesusecase-and-cancellation-tokens) for the use case, or [PickedFile Entity, Zorphy Generation, and Serialization](16-pickedfile-entity-zorphy-generation-and-serialization) for the innermost ring. If your change crosses a package boundary rather than a ring, return to [Federated Plugin Architecture and Package Responsibilities](11-federated-plugin-architecture-and-package-responsibilities) and [Dependency Injection and the Platform Port Factory Seam](12-dependency-injection-and-the-platform-port-factory-seam).