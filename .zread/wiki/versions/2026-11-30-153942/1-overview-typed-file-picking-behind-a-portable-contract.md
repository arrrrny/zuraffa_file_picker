This page is your map of the `zuraffa_file_picker` monorepo: what problem it solves, how its five packages fit together, and the small typed surface you actually program against. It is deliberately high-level — enough to understand the shape of the system before you install anything — and it points onward to the pages that carry the detail. Read it first, then follow the reading path at the bottom.

Sources: [README.md](README.md#L14-L38), [zuraffa_file_picker.dart](packages/zuraffa_file_picker/lib/zuraffa_file_picker.dart#L1-L21)

## The Problem It Solves

Opening a file on Android, iOS, and macOS means three completely different native APIs, three different permission models, and three different result shapes. `zuraffa_file_picker` collapses that variety behind **one pure-Dart contract** called `FilePickerPort`, so your application code describes *what* it wants (pick files, save a file, pick a directory) and never *how* a given platform delivers it. The contract exposes exactly three operations, and every platform difference is absorbed by a federated adapter you add separately.

Sources: [file_picker_port.dart](packages/zuraffa_file_picker/lib/src/domain/file_picker_port.dart#L5-L33), [zuraffa_file_picker.dart](packages/zuraffa_file_picker/lib/zuraffa_file_picker.dart#L2-L8)

The second idea worth internalizing on day one is that **cancellation is a value, not an error**. When a user dismisses a picker, the pick resolves to an empty `FilePickResult` (with `isCanceled == true`) and the save/directory flows resolve to a `null` path — never a thrown exception. This means "the user changed their mind" is a plain `if` branch rather than a `try/catch`, and the same contract holds identically on every platform and in tests.

Sources: [file_pick_result.dart](packages/zuraffa_file_picker/lib/src/domain/entities/file_pick_result/file_pick_result.dart#L3-L19), [file_picker_port.dart](packages/zuraffa_file_picker/lib/src/domain/file_picker_port.dart#L13-L32)

## The Shape of the System

Before reading the diagram, one prerequisite: your app depends only on the **port** (the abstract contract), never on a concrete platform class. The concrete adapter that actually talks to the OS is chosen at runtime — either the pure-Dart in-memory default, or a platform bridge that a federated package installs when the app starts. That indirection is the whole trick, and it is what makes picker flows testable without a device.

```mermaid
flowchart TD
    App["Your app code"] --> Service["FilePickerService<br/>(facade + input validation)"]
    Service --> Port["FilePickerPort<br/>(the portable contract)"]
    Port --> Default["InMemoryFilePickerAdapter<br/>(pure-Dart default)"]
    Port --> Bridge["MethodChannelFilePickerAdapter<br/>(platform bridge)"]
    Bridge --> Platform["ZuraffaFilePickerPlatform<br/>MethodChannel 'zuraffa_file_picker'"]
    Platform --> Native["Native OS picker<br/>Android · iOS · macOS"]
    Federated["Federated packages<br/>android / ios / macos"] -. "registerWith() installs the factory" .-> Bridge
```

Reading the diagram left to right: your code calls `FilePickerService`, which validates input and delegates to the `FilePickerPort`. The port is fulfilled by one of two adapters — the in-memory default (used in tests and before any platform loads) or the MethodChannel bridge (used on a real device). The federated packages are what flip the switch, installing the bridge factory at startup so the real OS picker answers automatically.

Sources: [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L19-L98), [method_channel_file_picker_adapter.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_file_picker_adapter.dart#L6-L33), [zuraffa_file_picker_android.dart](packages/zuraffa_file_picker_android/lib/zuraffa_file_picker_android.dart#L4-L13)

## The Five Packages

The monorepo is a **federated plugin**: one app-facing package, one shared platform-interface package, and three thin platform implementations. The table below is the whole cast.

| Package | Role | When you add it |
| --- | --- | --- |
| `zuraffa_file_picker` | App-facing: `FilePickerPort`, `FilePickerService`, typed entities, use case, in-memory default | Always |
| `zuraffa_file_picker_platform_interface` | MethodChannel protocol + `FilePickerPort` bridge | Indirectly (pulled in by platforms) |
| `zuraffa_file_picker_android` | Android implementation (Storage Access Framework) | Ship on Android |
| `zuraffa_file_picker_ios` | iOS implementation (document picker + photo library) | Ship on iOS |
| `zuraffa_file_picker_macos` | macOS implementation (`NSOpenPanel` / `NSSavePanel`) | Ship on macOS |

Sources: [README.md](README.md#L30-L38), [zuraffa_file_picker_platform_interface.dart](packages/zuraffa_file_picker_platform_interface/lib/zuraffa_file_picker_platform_interface.dart#L1-L13)

## Project Structure of the App-Facing Package

The app-facing package is organized as clean-architecture layers: `domain` holds the contract and entities, `data` holds the default adapter, and the service facade sits at the top. The tree below is the part you will touch most.

```
packages/zuraffa_file_picker/lib
├── zuraffa_file_picker.dart          # public barrel — everything you import
└── src
    ├── file_picker_service.dart      # FilePickerService + registerFilePickerDependencies
    ├── data/file_picker/
    │   └── in_memory_file_picker_adapter.dart   # pure-Dart default
    └── domain
        ├── file_picker_port.dart     # the contract (3 operations)
        ├── picker_source_router.dart # media-source routing authority
        ├── usecases/pick_files_usecase.dart
        └── entities
            ├── file_pick_options/    # FilePickOptions
            ├── file_save_options/    # FileSaveOptions
            ├── file_pick_result/     # FilePickResult
            ├── picked_file/          # PickedFile (Zorphy entity)
            └── enums/                # FileType, PickerSource, PickerHost
```

Sources: [zuraffa_file_picker.dart](packages/zuraffa_file_picker/lib/zuraffa_file_picker.dart#L22-L34), [get_dir_structure](packages/zuraffa_file_picker/lib)

## The Typed API at a Glance

Every operation takes a typed options object and returns a typed result. This is the entire surface a beginner needs to recognize; each row is expanded in later pages.

| Operation | Options object | Returns | Cancellation |
| --- | --- | --- | --- |
| `pickFiles(...)` | `FilePickOptions` | `FilePickResult` (list of `PickedFile`) | Empty result, `isCanceled == true` |
| `saveFile(...)` | `FileSaveOptions` | `String?` saved path | `null` |
| `pickDirectory(...)` | `initialDirectory` (optional) | `String?` directory path | `null` |

`FilePickOptions` carries the filter (`FileType`), an extension list for `FileType.custom`, a `multiple` flag, an optional `initialDirectory`, and a `PickerSource` that normally stays at `auto`. `PickedFile` is the entity you receive: a readable `path`, a `name`, a `size` in bytes, and a best-effort `mimeType`. The platform adapters guarantee the bytes are always readable from `path` — no content-URI or security-scoped bookkeeping leaks into your code.

Sources: [file_pick_options.dart](packages/zuraffa_file_picker/lib/src/domain/entities/file_pick_options/file_pick_options.dart#L4-L43), [file_save_options.dart](packages/zuraffa_file_picker/lib/src/domain/entities/file_save_options/file_save_options.dart#L3-L21), [picked_file.dart](packages/zuraffa_file_picker/lib/src/domain/entities/picked_file/picked_file.dart#L6-L24)

## Platform Support

Three platforms are fully implemented, and one universal fallback keeps everything else (and all tests) working without a device.

| Platform | Status | Implementation |
| --- | --- | --- |
| Android | Full | Storage Access Framework |
| iOS | Full | Document picker + photo library (iOS 14+) |
| macOS | Full | `NSOpenPanel` / `NSSavePanel` (macOS 11+) |
| Anywhere | Dev/tests | In-memory simulator (pure-Dart default) |

Sources: [README.md](README.md#L21-L28), [in_memory_file_picker_adapter.dart](packages/zuraffa_file_picker/lib/src/data/file_picker/in_memory_file_picker_adapter.dart#L6-L17)

## How It Wires Together at Startup

You never construct platform classes by hand. You call `registerFilePickerDependencies(getIt)`, which registers the port, the service, and the use case as lazy singletons. The port it registers is decided by a **platform port factory**: a federated package installs that factory from its `registerWith()` (which Flutter runs at app startup), and until one does, the factory is absent and the in-memory default answers. This single seam is why the same app code runs against a real OS picker on a device and against a scripted simulator in tests.

Sources: [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L57-L98), [zuraffa_file_picker_android.dart](packages/zuraffa_file_picker_android/lib/zuraffa_file_picker_android.dart#L8-L13)

## Where to Go Next

Follow this path to move from orientation to a working first pick:

1. [Quick Start: Install, Register, and Pick Your First File](2-quick-start-install-register-and-pick-your-first-file) — install the packages, register the stack, and run a real pick.
2. [The Three Picker Operations and Their Typed Option Objects](3-the-three-picker-operations-and-their-typed-option-objects) — every field of `FilePickOptions`, `FileSaveOptions`, and `FilePickResult`.
3. [Cancellation Is a Value: Empty Results and Null Paths](4-cancellation-is-a-value-empty-results-and-null-paths) — why dismissal is never an exception.
4. [Federated Plugin Architecture and Package Responsibilities](11-federated-plugin-architecture-and-package-responsibilities) — the full five-package story and how the factory seam is installed.