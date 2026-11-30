Every file-picker library eventually faces the same design fork: when something is wrong, does the code **throw** or does it **degrade**? `zuraffa_file_picker` answers with a deliberate split. **Developer mistakes** — a mis-wired picker, an unregistered platform, a `custom` filter with no extensions — fail *fast* and *loud*, surfacing as a typed exception thrown synchronously before any dialog opens. **Runtime and user conditions** — a dismissed picker, a malformed native descriptor, an unservable media source — fail *safe*, resolving to plain values. This page documents the fail-fast half of that contract and contrasts it against the fail-safe half, because the boundary between them is the whole point. The two philosophies are complementary: fail-fast protects the developer during wiring, fail-safe protects the user during use.

Sources: [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L26-L43), [spec.md](specs/001-file-picker-port/spec.md#L21-L23)

## Two Failure Philosophies, One Sharp Boundary

The architecture routes every failure into one of two categories based on a single question: *whose mistake is this?* A **wiring mistake** belongs to the developer who assembled the picker, and the library refuses to run a half-configured graph — it throws immediately. A **runtime condition** belongs to the user or the OS, and the library represents it as a value the caller branches on. The diagram below shows the decision each failure type takes as it crosses the layers.

```mermaid
flowchart TD
    A[Caller invokes FilePickerService.pickFiles] --> B{type == custom AND extensions empty?}
    B -- yes --> C[THROW ZuraffaPlatformException<br/>missing_allowed_extensions]
    B -- no --> D[Delegate to FilePickerPort]
    D --> E{Platform package registered?}
    E -- no --> F[FALLBACK InMemory adapter<br/>canceled-by-default]
    E -- yes --> G[MethodChannel adapter]
    G --> H{User dismissed picker?}
    H -- yes --> I[RETURN FilePickResult.canceled<br/>a value, not an error]
    H -- no --> J{Native descriptor well-formed?}
    J -- no --> K[DEGRADE to safe defaults<br/>size 0, name '', mime null]
    J -- yes --> L[RETURN populated PickedFile]
    C -. developer wiring .-> M[Fail fast]
    F -. safe default .-> N[Fail safe]
    I -. user action .-> N
    K -. malformed data .-> N
```

The comparison below makes the split explicit; the remainder of this page walks each fail-fast mechanism and then shows the fail-safe mechanisms it is deliberately *not* confused with.

| Dimension | Fail-Fast (this page) | Fail-Safe (contrast) |
| --- | --- | --- |
| Trigger | Developer wiring error | User action or OS condition |
| Representation | Thrown `ZuraffaPlatformException` | Value: canceled result, `null`, safe default |
| Timing | Synchronous, before the platform call | Asynchronous, after the platform responds |
| Example | `custom` type, no extensions | User dismisses the dialog |
| Caller handling | `try`/`catch` (should never fire in shipped code) | `if (result.isCanceled)` branch |

Sources: [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L31-L43), [file_pick_result.dart](packages/zuraffa_file_picker/lib/src/domain/entities/file_pick_result/file_pick_result.dart#L1-L19)

## The One Typed Validation Error: `missing_allowed_extensions`

There is exactly one place where the app-facing service throws on its own authority, and it guards a single rule: **`FileType.custom` is meaningless without a non-empty `allowedExtensions` list.** The `pickFiles` method checks this condition *before* touching the port, so a mis-wired filter never reaches a native dialog. Opening an unfiltered picker because a developer forgot the extension list would be a silent, hard-to-diagnose bug — the user would see every file, and the developer would see nothing wrong. The typed error converts that silent failure into an immediate, self-describing one whose message even shows the correct usage.

```dart
Future<FilePickResult> pickFiles([
  FilePickOptions options = const FilePickOptions(),
]) {
  if (options.type == FileType.custom && options.allowedExtensions.isEmpty) {
    throw ZuraffaPlatformException(
      code: 'missing_allowed_extensions',
      message:
          'FileType.custom requires FilePickOptions.allowedExtensions, '
          'e.g. FilePickOptions(type: FileType.custom, allowedExtensions: ["pdf"]).',
    );
  }
  return port.pickFiles(options);
}
```

The error is **typed**, not a bare `Exception`: it is a `ZuraffaPlatformException` carrying a stable `code` string, so callers and tests can match on `code == 'missing_allowed_extensions'` rather than parsing a message. The contract is documented at three levels — the enum value itself, the options field, and the service method — so a developer reading any one of them learns the rule. The behavioral suite pins both directions: the empty case throws the typed error, and the populated case passes the extensions through verbatim.

| Assertion | Input | Expected outcome |
| --- | --- | --- |
| Typed error fires | `FilePickOptions(type: FileType.custom)` | `ZuraffaPlatformException` with `code == 'missing_allowed_extensions'` |
| Valid custom passes | `custom` + `allowedExtensions: ['pdf']` | Port receives `['pdf']` unchanged |

Sources: [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L26-L43), [file_type.dart](packages/zuraffa_file_picker/lib/src/domain/entities/enums/file_type.dart#L18-L21), [file_pick_options.dart](packages/zuraffa_file_picker/lib/src/domain/entities/file_pick_options/file_pick_options.dart#L14-L22), [file_picker_test.dart](packages/zuraffa_file_picker/test/file_picker_test.dart#L161-L186)

## Fail-Fast Wiring: The Platform Port Factory Seam

The second fail-fast surface is not a validation rule but a **wiring seam** that resolves the correct `FilePickerPort` at startup. The app-facing package is pure Dart and knows nothing about any platform; a federated sibling (`_android` / `_ios` / `_macos`) installs a *factory* at registration time via `setPlatformFilePickerPortFactory`. When the composition root later asks for a port and none was injected, `_defaultFilePickerPort` calls that factory — or falls back to the in-memory adapter if no platform package loaded. This ordering is what lets the same code run headless in tests and against the real OS in production without a conditional.

```mermaid
sequenceDiagram
    participant App
    participant Sibling as Platform sibling
    participant Seam as Port factory seam
    participant GetIt
    App->>Sibling: registerWith() at startup
    Sibling->>Seam: setPlatformFilePickerPortFactory(MethodChannelFilePickerAdapter.new)
    Note over Sibling: iOS also pins PickerHost.ios
    App->>GetIt: registerFilePickerDependencies(getIt)
    GetIt->>Seam: _defaultFilePickerPort() if no port injected
    Seam-->>GetIt: platform factory() OR InMemoryFilePickerAdapter()
    GetIt-->>App: FilePickerService + FilePickerPort + PickFilesUseCase
```

The precedence is strict and testable: an **explicitly injected port wins over every default**, the **platform factory is consulted next**, and the **in-memory adapter is the last resort**. The suite verifies all three tiers, and its `tearDown` restores the pure-Dart default by installing a factory that reproduces the built-in fallback — a small but telling example of the seam being used to reset state deterministically. Because the resolution is lazy (`registerLazySingleton`), the factory is invoked only when the port is first needed, so a mis-registration surfaces at first use rather than at import.

| Priority | Source of the port | When it applies |
| --- | --- | --- |
| 1 (highest) | `port:` argument to `registerFilePickerDependencies` | Caller injected a port explicitly |
| 2 | `_platformPortFactory` set by a platform sibling | A federated package registered at startup |
| 3 (fallback) | `InMemoryFilePickerAdapter()` | No injection, no platform package |

Sources: [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L57-L98), [zuraffa_file_picker_android.dart](packages/zuraffa_file_picker_android/lib/zuraffa_file_picker_android.dart#L8-L13), [zuraffa_file_picker_ios.dart](packages/zuraffa_file_picker_ios/lib/zuraffa_file_picker_ios.dart#L8-L19), [file_picker_test.dart](packages/zuraffa_file_picker/test/file_picker_test.dart#L224-L253)

## The Platform Token: Fail-Fast at the Federated Boundary

Federated plugins introduce a subtler wiring mistake: a package that *claims* to be the platform implementation but did not construct itself through the official interface. The `plugin_platform_interface` package solves this with a **private token**. The base `ZuraffaFilePickerPlatform` constructor captures a private `_token`, and the `instance` setter runs `PlatformInterface.verifyToken` before accepting the new value. A counterfeit implementation — one that `implements` the interface without passing the token up through `super()` — throws the moment it is assigned, rather than corrupting the registry silently. This is fail-fast applied to *plugin identity* itself.

```mermaid
flowchart LR
    A[Platform package assigns instance] --> B{verifyToken value against _token}
    B -- valid --> C[Registry updated]
    B -- invalid --> D[THROW at assignment<br/>counterfeit implementation]
```

The same interface also ships a **safe fallback** for the *absence* of a platform — `DefaultZuraffaFilePickerPlatform`, whose every method returns the dismissed value. This is the fail-safe twin of the token: a missing platform is a legitimate runtime state (tests, pure-Dart hosts) and must not throw, whereas a *fake* platform is a wiring mistake and must. The pairing is the whole philosophy in miniature — **absence degrades, forgery throws.**

Sources: [file_picker_platform_interface.dart](packages/zuraffa_file_picker_platform_interface/lib/src/file_picker_platform_interface.dart#L43-L91)

## The Fail-Safe Counterpart (Why It Does Not Throw)

To sharpen the boundary, it helps to see what the library *refuses* to throw on. Three runtime conditions are modeled as values or safe defaults, never exceptions, and each is verified by a test. First, **cancellation is a value**: a dismissed picker yields `FilePickResult.canceled` (an empty result whose `isCanceled` is `true`) or a `null` path, so callers branch instead of wrapping calls in `try`/`catch`. Second, **malformed native descriptors degrade**: the `MethodChannelFilePickerAdapter` coerces each field through `_toInt` and string interpolation, so a missing name becomes `''`, a non-numeric size becomes `0`, and an absent mime stays `null`. Third, **an unservable media source degrades**: `PickerSourceRouter.resolve` downgrades a `photoLibrary` request to `document` when the type or host cannot serve it, rather than opening an unfiltered surface.

| Runtime condition | Fail-safe representation | Verified by |
| --- | --- | --- |
| User dismisses picker | `FilePickResult.canceled` / `null` path | `a dismissed picker is an empty result, not an exception` |
| Malformed descriptor field | `size → 0`, `name → ''`, `mime → null` | `malformed descriptor fields degrade to safe defaults` |
| Photo source can't serve type/host | Resolve to `document` | `an explicit photoLibrary request is honored only where servable` |

The distinction is not cosmetic. Throwing on any of these would force every caller into defensive `try`/`catch` around ordinary user behavior, and would make the pure-Dart test path impossible without a platform. By confining exceptions to genuine wiring errors, the library keeps the happy path and the canceled path both exception-free. For the full cancellation model, see [Cancellation Is a Value: Empty Results and Null Paths](4-cancellation-is-a-value-empty-results-and-null-paths); for the routing rule, see [PickerSourceRouter: The Single Routing Authority](20-pickersourcerouter-the-single-routing-authority).

Sources: [file_pick_result.dart](packages/zuraffa_file_picker/lib/src/domain/entities/file_pick_result/file_pick_result.dart#L1-L19), [method_channel_file_picker_adapter.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_file_picker_adapter.dart#L71-L98), [method_channel_port_test.dart](packages/zuraffa_file_picker_platform_interface/test/method_channel_port_test.dart#L221-L237), [picker_source_router.dart](packages/zuraffa_file_picker/lib/src/domain/picker_source_router.dart#L65-L84)

## Summary: What Fails Fast vs. What Degrades

The table below is the whole page as a single reference. When you add a new option or a new platform, route its failure into exactly one row: if it is the developer's wiring, throw a typed error synchronously; if it is a user or OS condition, return a value.

| Situation | Category | Mechanism | Where |
| --- | --- | --- | --- |
| `custom` filter, empty extensions | Fail-fast | `ZuraffaPlatformException(missing_allowed_extensions)` | `FilePickerService.pickFiles` |
| Counterfeit platform implementation | Fail-fast | `PlatformInterface.verifyToken` throws at assignment | `ZuraffaFilePickerPlatform.instance` setter |
| No platform package registered | Fail-safe | `InMemoryFilePickerAdapter` / `DefaultZuraffaFilePickerPlatform` | Factory seam + interface default |
| User dismisses the picker | Fail-safe | Canceled result / `null` path | Port contract |
| Malformed native descriptor | Fail-safe | Coerce to `0` / `''` / `null` | `MethodChannelFilePickerAdapter` |
| Unservable photo source | Fail-safe | Degrade to `document` | `PickerSourceRouter.resolve` |

Sources: [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L26-L98), [file_picker_platform_interface.dart](packages/zuraffa_file_picker_platform_interface/lib/src/file_picker_platform_interface.dart#L43-L91), [spec.md](specs/001-file-picker-port/spec.md#L26-L32)

## Where to Go Next

Having seen how the service validates input and how the wiring seam resolves a port, continue into the domain model that flows through it. Read [The FilePickerPort Contract and FilePickerService Facade](14-the-filepickerport-contract-and-filepickerservice-facade) for the full contract surface, then [PickedFile Entity, Zorphy Generation, and Serialization](16-pickedfile-entity-zorphy-generation-and-serialization) for the entity these guards protect. To see how the dependency seam is wired end to end, follow [Dependency Injection and the Platform Port Factory Seam](12-dependency-injection-and-the-platform-port-factory-seam); for the cancellation-as-value model that keeps the runtime path exception-free, see [PickFilesUseCase and Cancellation Tokens](17-pickfilesusecase-and-cancellation-tokens).