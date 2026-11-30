Two declarations sit at the center of `zuraffa_file_picker`: an abstract **port** that names the three things a file picker can do, and a thin **service** that apps actually call. The port is the technology-agnostic seam every platform adapter implements; the service is the app-facing facade that adds one fail-fast validation rule and otherwise delegates verbatim. Understanding the relationship between these two types is the key to reading the rest of the package, because the port is what makes the picker testable in pure Dart and the service is what makes it safe to wire without a platform.

Sources: [file_picker_port.dart](packages/zuraffa_file_picker/lib/src/domain/file_picker_port.dart#L5-L33), [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L13-L24)

## The FilePickerPort Contract

`FilePickerPort` is a pure-Dart `abstract class` with exactly three asynchronous methods, each of which maps to one native picker surface. It carries no Flutter import, no MethodChannel, and no platform detail — it is the **technology-agnostic contract** (FR-001) that consumers program against while platform adapters (`_android` / `_ios` / `_macos`) supply the implementation. This inversion is deliberate: the app-facing package depends on an abstraction it owns, and the concrete OS picker is a replaceable detail plugged in from the outside.

| Method | Input | Output | Canceled result |
| --- | --- | --- | --- |
| `pickFiles` | `FilePickOptions` | `Future<FilePickResult>` | empty result (`isCanceled == true`) |
| `saveFile` | `FileSaveOptions` | `Future<String?>` | `null` path |
| `pickDirectory` | `{String? initialDirectory}` | `Future<String?>` | `null` path |

The signatures are intentionally minimal. `pickFiles` takes a single typed options object and returns a typed result; `saveFile` and `pickDirectory` return a nullable `String` path. In every case, **cancellation is a value, never an exception** — a dismissed dialog resolves to an empty `FilePickResult` or a `null` path rather than throwing, so callers branch on the outcome instead of wrapping the call in `try`/`catch`. The doc comments on each method state this contract explicitly, and it is the single most important semantic to internalize before using the port.

Sources: [file_picker_port.dart](packages/zuraffa_file_picker/lib/src/domain/file_picker_port.dart#L15-L33), [file_pick_result.dart](packages/zuraffa_file_picker/lib/src/domain/entities/file_pick_result/file_pick_result.dart#L3-L19)

### Why an abstract port and not a concrete class

The choice of an `abstract class` over a single concrete implementation is what enables the package's **test-without-a-platform** guarantee (FR-005). Because any type can `implements FilePickerPort`, the package ships a pure-Dart `InMemoryFilePickerAdapter` as the default, and federated platform packages ship `MethodChannelFilePickerAdapter` as the real one — both satisfy the identical contract. The port therefore acts as a **seam** rather than a base class: nothing forces inheritance, and the same call site works against a scripted in-memory adapter in a unit test and a live OS picker in production.

Sources: [file_picker_port.dart](packages/zuraffa_file_picker/lib/src/domain/file_picker_port.dart#L5-L14), [in_memory_file_picker_adapter.dart](packages/zuraffa_file_picker/lib/src/data/file_picker/in_memory_file_picker_adapter.dart#L6-L18)

The following diagram shows where the port sits relative to the service, the use case, and the two interchangeable implementations. The port is the hub: everything above it depends on the abstraction, and everything below it provides a concrete behavior.

```mermaid
classDiagram
    class FilePickerService {
        +FilePickerPort port
        +pickFiles(options) Future~FilePickResult~
        +saveFile(options) Future~String~
        +pickDirectory(initialDirectory) Future~String~
    }
    class FilePickerPort {
        <<abstract>>
        +pickFiles(options) Future~FilePickResult~
        +saveFile(options) Future~String~
        +pickDirectory(initialDirectory) Future~String~
    }
    class PickFilesUseCase {
        +execute(params, token) Future~FilePickResult~
    }
    class InMemoryFilePickerAdapter {
        +setNextPickResult(result)
        +lastPickOptions
    }
    class MethodChannelFilePickerAdapter {
        +PickerHost host
    }
    FilePickerService --> FilePickerPort : delegates to
    PickFilesUseCase --> FilePickerPort : calls
    InMemoryFilePickerAdapter ..|> FilePickerPort : implements (default)
    MethodChannelFilePickerAdapter ..|> FilePickerPort : implements (federated)
```

Sources: [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L19-L54), [pick_files_usecase.dart](packages/zuraffa_file_picker/lib/src/domain/usecases/pick_files_usecase.dart#L10-L22), [in_memory_file_picker_adapter.dart](packages/zuraffa_file_picker/lib/src/data/file_picker/in_memory_file_picker_adapter.dart#L18-L18), [method_channel_file_picker_adapter.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_file_picker_adapter.dart#L21-L33)

## The FilePickerService Facade

`FilePickerService` is the type an app holds and calls. It is a **facade over the port**: it exposes the same three operations but adds input validation and supplies a default port when the caller injects none. The constructor is the entire wiring story at this level — `port ?? InMemoryFilePickerAdapter()` — meaning a bare `FilePickerService()` is immediately usable and returns "canceled" for every operation until a scripted or platform port is provided.

```dart
final picker = FilePickerService(port: InMemoryFilePickerAdapter());
final result = await picker.pickFiles(FilePickOptions(type: FileType.image));
```

The service re-exports the port type (`export 'domain/file_picker_port.dart';`), so importing the service also brings the abstraction into scope — a consumer never needs to import the port file separately. This is why the barrel file and the service both surface `FilePickerPort` as if it were defined alongside the service.

Sources: [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L11-L24), [zuraffa_file_picker.dart](packages/zuraffa_file_picker/lib/zuraffa_file_picker.dart#L14-L20)

### Delegation with one guard

Two of the three methods are pure pass-throughs. `saveFile` and `pickDirectory` forward their arguments directly to the port and return its result unchanged, preserving the "cancellation is a value" contract without alteration. `pickFiles` is the only method that does work before delegating: it enforces a single **fail-fast** rule. If the caller requests `FileType.custom` but supplies an empty `allowedExtensions`, the service throws a typed `ZuraffaPlatformException` with code `missing_allowed_extensions` *before* the port is ever reached — a typo in picker wiring should surface immediately rather than open an unfiltered dialog.

| Service method | Adds behavior? | Delegates to | On invalid input |
| --- | --- | --- | --- |
| `pickFiles` | Yes — custom-type guard | `port.pickFiles(options)` | throws `missing_allowed_extensions` |
| `saveFile` | No | `port.saveFile(options)` | n/a |
| `pickDirectory` | No | `port.pickDirectory(...)` | n/a |

This guard is the only reason the service exists as more than an alias for the port. The typed-error mechanics and the full catalog of fail-fast wiring mistakes are covered separately in [Typed Validation Errors and Fail-Fast Wiring Mistakes](15-typed-validation-errors-and-fail-fast-wiring-mistakes); here the point is structural — the service is the correct place to enforce call-site invariants because it is the layer apps call directly, while the port stays a pure mechanical contract.

Sources: [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L26-L54), [file_type.dart](packages/zuraffa_file_picker/lib/src/domain/entities/enums/file_type.dart#L18-L22)

The sequence below traces a single `pickFiles` call from the app through the service's guard and into whichever port implementation is installed. The guard short-circuits invalid custom requests; valid requests always reach the port.

```mermaid
sequenceDiagram
    participant App
    participant Service as FilePickerService
    participant Port as FilePickerPort
    App->>Service: pickFiles(FilePickOptions)
    alt type == custom AND allowedExtensions empty
        Service-->>App: throw ZuraffaPlatformException(missing_allowed_extensions)
    else valid options
        Service->>Port: pickFiles(options)
        Port-->>Service: FilePickResult (empty if canceled)
        Service-->>App: FilePickResult
    end
```

Sources: [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L31-L43), [file_picker_port.dart](packages/zuraffa_file_picker/lib/src/domain/file_picker_port.dart#L16-L20)

## How the Port and Service Compose

The relationship is a strict one-directional dependency: the service **holds** a port (`final FilePickerPort port`) and never inherits from it. This composition-over-inheritance choice means the service can be constructed against any port — the in-memory default, a federated MethodChannel adapter, or a test double — without the service knowing which one it holds. The port is a public field, so callers and tests can assert on the exact instance in use (`picker.port`).

Sources: [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L19-L24), [file_picker_test.dart](packages/zuraffa_file_picker/test/file_picker_test.dart#L147-L159)

Because the default constructor falls back to `InMemoryFilePickerAdapter`, the service is **safe to instantiate before any platform package loads**. In a federated app, a platform package's `registerWith()` installs a real port factory at startup so that a bare `FilePickerService()` resolves to the OS picker; until then the service quietly defaults to the in-memory adapter and reports cancellation. That factory-and-registration mechanism is the subject of [Dependency Injection and the Platform Port Factory Seam](12-dependency-injection-and-the-platform-port-factory-seam), and the surrounding clean-architecture layering is detailed in [Clean Architecture Layers: Port, Service, Use Case, Entities](13-clean-architecture-layers-port-service-use-case-entities).

Sources: [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L23-L24), [zuraffa_file_picker_ios.dart](packages/zuraffa_file_picker_ios/lib/zuraffa_file_picker_ios.dart#L8-L19)

## Reading the Contract at a Glance

The table below summarizes each port operation alongside the service method that fronts it, so the delegation surface is visible in one view. Note that the wire-level MethodChannel protocol, the resolved-source routing, and the native descriptor mapping are separate concerns layered *beneath* the port — they are not part of this contract and are documented on their own pages.

| Port operation | Service front | Options / args type | Result type | Detailed reference |
| --- | --- | --- | --- | --- |
| `pickFiles` | `FilePickerService.pickFiles` | `FilePickOptions` | `FilePickResult` | [The Three Picker Operations and Their Typed Option Objects](3-the-three-picker-operations-and-their-typed-option-objects) |
| `saveFile` | `FilePickerService.saveFile` | `FileSaveOptions` | `String?` | [The Three Picker Operations and Their Typed Option Objects](3-the-three-picker-operations-and-their-typed-option-objects) |
| `pickDirectory` | `FilePickerService.pickDirectory` | `String? initialDirectory` | `String?` | [The Three Picker Operations and Their Typed Option Objects](3-the-three-picker-operations-and-their-typed-option-objects) |

The picked-file metadata that flows back inside `FilePickResult.files` is a Zuraffa (Zorphy) entity with `path`, `name`, `size`, and `mimeType`; its generation and JSON serialization are covered in [PickedFile Entity, Zorphy Generation, and Serialization](16-pickedfile-entity-zorphy-generation-and-serialization). The `PickFilesUseCase` that also depends on this port — adding `CancelToken` support on top of the same contract — is covered in [PickFilesUseCase and Cancellation Tokens](17-pickfilesusecase-and-cancellation-tokens).

Sources: [file_picker_port.dart](packages/zuraffa_file_picker/lib/src/domain/file_picker_port.dart#L15-L33), [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L31-L54), [picked_file.dart](packages/zuraffa_file_picker/lib/src/domain/entities/picked_file/picked_file.dart#L6-L24)

## Suggested Next Steps

Having read the contract and its facade, continue into the domain model with [Typed Validation Errors and Fail-Fast Wiring Mistakes](15-typed-validation-errors-and-fail-fast-wiring-mistakes) to see the full validation surface, then [PickedFile Entity, Zorphy Generation, and Serialization](16-pickedfile-entity-zorphy-generation-and-serialization) for the entity that rides inside `FilePickResult`. To understand how a real port is installed behind this contract, read [Dependency Injection and the Platform Port Factory Seam](12-dependency-injection-and-the-platform-port-factory-seam).