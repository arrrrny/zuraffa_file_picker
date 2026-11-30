The `zuraffa_file_picker` fleet is a federated plugin: a pure-Dart app-facing package, a platform-interface package that owns the wire protocol, and three native packages (Android/Kotlin, iOS/Swift, macOS/Swift) that each implement the same channel. This page documents the **contract that binds them** — the stable string vocabulary exchanged over the `MethodChannel`, the method-by-method request/result shapes, and the layered fallbacks that keep the whole stack safe when a platform package is absent, a field is malformed, or a native side hits an edge condition. Everything here is verifiable from the interface source and the three native plugins; the typed options and entities that sit above the wire are covered in [The FilePickerPort Contract and FilePickerService Facade](14-the-filepickerport-contract-and-filepickerservice-facade) and [PickedFile Entity, Zorphy Generation, and Serialization](16-pickedfile-entity-zorphy-generation-and-serialization).

## The Wire Vocabulary: One Frozen String Table

The entire protocol is expressed as stable string constants collected in a single `abstract final class FilePickerWire`. This is the **only** place method names, request keys, and descriptor keys are defined on the Dart side; the native plugins mirror the same literals independently (Kotlin as `const val`, Swift as inline string literals), and the contract holds because both sides agree on these exact strings. The vocabulary partitions cleanly into three groups: three **method names**, seven **request keys**, and four **file-descriptor keys**.

| Group | Constant | Wire string | Consumed by |
| --- | --- | --- | --- |
| Method | `pickFiles` | `"pickFiles"` | all three natives |
| Method | `saveFile` | `"saveFile"` | all three natives |
| Method | `pickDirectory` | `"pickDirectory"` | all three natives |
| Request | `type` | `"type"` | all three natives |
| Request | `allowedExtensions` | `"allowedExtensions"` | iOS, macOS, Android |
| Request | `multiple` | `"multiple"` | iOS, macOS, Android |
| Request | `initialDirectory` | `"initialDirectory"` | iOS, macOS (Android accepts & ignores) |
| Request | `source` | `"source"` | iOS only (resolved value) |
| Request | `fileName` | `"fileName"` | all three natives |
| Request | `bytes` | `"bytes"` | iOS, macOS, Android |
| Descriptor | `path` | `"path"` | produced by all three natives |
| Descriptor | `name` | `"name"` | produced by all three natives |
| Descriptor | `size` | `"size"` | produced by all three natives |
| Descriptor | `mimeType` | `"mimeType"` | produced by all three natives |

The `source` key is the one piece of vocabulary that carries **resolved** semantics rather than raw caller intent: the Dart side runs `PickerSourceRouter.resolve(...)` and sends only an explicit `"document"` or `"photoLibrary"` value, so the native side never re-derives the routing rule — it switches on the value and defaults to `document` when the key is absent. This keeps the routing authority single-sourced on the Dart side, a design detailed in [PickerSourceRouter: The Single Routing Authority](20-pickersourcerouter-the-single-routing-authority).

Sources: [file_picker_platform_interface.dart](packages/zuraffa_file_picker_platform_interface/lib/src/file_picker_platform_interface.dart#L6-L26), [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L37-L54), [ZuraffaFilePickerPlugin.kt](packages/zuraffa_file_picker_android/android/src/main/kotlin/com/zuraffa/file_picker/ZuraffaFilePickerPlugin.kt#L32-L56)

## The MethodChannel Contract: Name, Arguments, Results

Every platform package registers the **same** channel name — the literal `"zuraffa_file_picker"` — declared once as `MethodChannelZuraffaFilePicker.channel` and re-exported by each platform package as its registration target. Because the name is identical across Android, iOS, and macOS, the Dart client half is written exactly once and reused verbatim; a platform package only swaps the *instance* behind the interface, never the channel. The contract for each method is a fixed triple of `(method name → argument map → result shape)`, and the interface documents all three in prose above the abstract class so the native implementers have a single normative reference.

| Method | Arguments (request map) | Result | Dismissed result |
| --- | --- | --- | --- |
| `pickFiles` | `{type, allowedExtensions, multiple, source, initialDirectory?}` | `List<Map>` of descriptors `{path, name, size, mimeType}` | `null` |
| `saveFile` | `{fileName?, initialDirectory?, bytes?}` | `String?` saved path | `null` |
| `pickDirectory` | `String?` (initial directory, passed as the bare argument) | `String?` directory path | `null` |

Two structural details make this contract robust. First, **cancellation is a value, never an exception**: a dismissed picker resolves `null` on every method, and the Dart adapter reads that `null` as `FilePickResult.canceled` — the same value an in-memory test adapter produces, so cancellation is uniform end to end. Second, `pickDirectory` is the odd shape: its argument is the bare `String?` initial directory rather than a map, which is why the client half passes `initialDirectory` directly instead of wrapping it. The sequence below traces a `pickFiles` call from the app-facing port, across the wire, into a native plugin, and back as typed entities.

```mermaid
sequenceDiagram
    participant App
    participant Adapter as MethodChannelFilePickerAdapter
    participant Router as PickerSourceRouter
    participant Client as MethodChannelZuraffaFilePicker
    participant Native as Native Plugin (Kotlin/Swift)
    App->>Adapter: pickFiles(FilePickOptions)
    Adapter->>Router: resolve(type, requested, host)
    Router-->>Adapter: PickerSource (document/photoLibrary)
    Adapter->>Client: pickFiles(request map with source)
    Client->>Native: invokeMethod("pickFiles", map)
    Native-->>Client: List<Map> descriptors OR null
    Client-->>Adapter: raw descriptor maps OR null
    Adapter-->>App: FilePickResult (canceled if null)
```

Sources: [file_picker_platform_interface.dart](packages/zuraffa_file_picker_platform_interface/lib/src/file_picker_platform_interface.dart#L28-L75), [method_channel_zuraffa_file_picker.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_zuraffa_file_picker.dart#L9-L37), [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L74-L100)

## The Client Half: One MethodChannel, Three Typed Calls

`MethodChannelZuraffaFilePicker` is the concrete `ZuraffaFilePickerPlatform` that wraps the shared channel. It is deliberately thin — it holds no state and performs no translation beyond what the codec requires. `pickFiles` invokes the method with the raw options map and normalizes the returned `List<Object?>` into a list of `Map<Object?, Object?>` (each entry cast through `Map.from`), while `saveFile` and `pickDirectory` are one-line `invokeMethod` calls returning `String?`. Because every platform package registers *this* class as the platform instance, the same client code path serves Android, iOS, and macOS without modification; the only per-platform difference is which native plugin answers on the other end of the channel.

The client's fidelity to the contract is verified by a mock-handler test that asserts the method name and serialized argument map arrive exactly once, that a descriptor list survives the codec as descriptor maps, and that `saveFile`/`pickDirectory` round-trip nullable paths — including the `null` that represents dismissal. This is the seam that lets the entire wire protocol be exercised in pure Dart without a device.

Sources: [method_channel_zuraffa_file_picker.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_zuraffa_file_picker.dart#L14-L37), [method_channel_port_test.dart](packages/zuraffa_file_picker_platform_interface/test/method_channel_port_test.dart#L116-L166)

## The Adapter Bridge: Wire Maps onto Typed Entities

`MethodChannelFilePickerAdapter` is the translation layer that sits between the app-facing pure-Dart `FilePickerPort` and the wire. It is the only component that knows both vocabularies: it **serializes** typed `FilePickOptions`/`FileSaveOptions` into request maps keyed by `FilePickerWire` constants, and **deserializes** native descriptor maps back into `PickedFile` entities. On the outbound path it copies `type.name`, a defensive `List.of` copy of `allowedExtensions`, `multiple`, and the router-resolved `source`, adding `initialDirectory` only when non-null; `saveFile` adds `fileName`/`initialDirectory`/`bytes` only when present, so the wire map stays minimal and the native side can rely on absence meaning "not provided."

The adapter is also where the **safe fallback for malformed descriptors** lives. `_toPickedFile` coerces each field defensively: `path` and `name` fall back to the empty string via `'${... ?? ''}'`, `mimeType` passes through `?.toString()` (yielding `null` when absent), and `size` runs through `_toInt`, which accepts an `int`, a `num`, or a numeric `String` and otherwise degrades to `0`. A missing or wrong-typed field therefore never crashes the flow — it becomes a documented default. The host defaults to the ambient `defaultTargetPlatform` mapped onto `PickerHost`, but the iOS package pins `PickerHost.ios` explicitly so its photo-library routing is testable without a device.

Sources: [method_channel_file_picker_adapter.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_file_picker_adapter.dart#L35-L98), [zuraffa_file_picker_ios.dart](packages/zuraffa_file_picker_ios/lib/zuraffa_file_picker_ios.dart#L8-L19)

## Safe Fallbacks: Three Layers of Graceful Degradation

Safety is layered, not bolted on. The contract defines a fallback at three distinct altitudes, each verified by the behavioral test suite. The table below maps each layer to its trigger, its behavior, and its verification.

| Layer | Trigger | Behavior | Verified by |
| --- | --- | --- | --- |
| No platform registered | App depends on interface before a platform package loads | `DefaultZuraffaFilePickerPlatform` answers every method with `null` (dismissed) | "defaults to the dismissed fallback" |
| Malformed descriptor field | Native sends a missing/wrong-typed `size`, `name`, `mimeType` | `_toInt`/string coercion degrade to `0` / `''` / `null` | "malformed descriptor fields degrade to safe defaults" |
| Concurrent operation | A second `pickFiles`/`saveFile` arrives while one is pending | Native replies `already_active` error (iOS/Android) | native `pendingResult` guard |

The **default fallback** is the foundational layer: `DefaultZuraffaFilePickerPlatform` is the static `_instance` until a platform package calls `registerWith()` and swaps in `MethodChannelZuraffaFilePicker`. This makes the interface safe to depend on in pure-Dart hosts and tests — every operation reports "dismissed" rather than throwing. The **malformed-descriptor** layer is verified by a test that feeds a descriptor with `size: '512'` (a numeric string, coerced to `512`), a `null` mimeType (stays `null`), and a second descriptor missing `name` entirely (becomes `''`) with `size: 'not-a-number'` (becomes `0`) — proving the flow survives hostile input. The **concurrency** layer is enforced natively: both the iOS Swift plugin and the Android Kotlin plugin guard `pendingResult`/`pendingResult != null` and reject a re-entrant call with an `already_active` error before touching the OS picker.

Sources: [file_picker_platform_interface.dart](packages/zuraffa_file_picker_platform_interface/lib/src/file_picker_platform_interface.dart#L77-L91), [method_channel_file_picker_adapter.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_file_picker_adapter.dart#L71-L98), [method_channel_port_test.dart](packages/zuraffa_file_picker_platform_interface/test/method_channel_port_test.dart#L89-L107), [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L74-L82), [ZuraffaFilePickerPlugin.kt](packages/zuraffa_file_picker_android/android/src/main/kotlin/com/zuraffa/file_picker/ZuraffaFilePickerPlugin.kt#L91-L105)

## Native-Side Contract Adherence and Error Codes

Each native plugin independently honors the same wire contract, and each defines its own small set of `FlutterError` codes for conditions that are *not* dismissal. These codes are the native side's way of failing loudly on genuine errors while keeping dismissal as a plain `null`. The iOS and Android plugins share the `already_active` guard; the iOS plugin adds `no_view_controller` and `copy_failed` (the latter distinguishing "user picked items but every copy failed" from "user dismissed"), while Android adds `no_activity` and `unresolved_directory` (a picked tree URI that cannot be mapped to a filesystem path). macOS is the simplest — it has no pending-operation guard and resolves `nil` for a dismissed panel, surfacing only a `write_failed` if staged bytes cannot be written.

The native plugins also demonstrate the vocabulary's flexibility: the `type` string is mapped to platform-native filters (Kotlin `mimeFilterFor`, Swift `contentTypes`), `allowedExtensions` is honored exactly by the document picker but treated as advisory by the iOS photo library, and `initialDirectory` is accepted-and-ignored on Android because `ACTION_OPEN_DOCUMENT_TREE` has no such extra. These per-platform behaviors are the subject of the native-internals pages, but they confirm the wire contract is expressive enough to carry every option each OS needs.

| Platform | Error code | Meaning |
| --- | --- | --- |
| iOS / Android | `already_active` | Another picker operation is in progress |
| iOS | `no_view_controller` | No presented view hierarchy to anchor the picker |
| iOS | `copy_failed` | Items were picked but none could be copied |
| iOS / macOS | `staging_failed` / `write_failed` | Staged/written bytes could not be persisted |
| Android | `no_activity` | No foreground activity to launch the intent |
| Android | `unresolved_directory` | Picked tree URI has no filesystem path mapping |

Sources: [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L74-L96), [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L315-L331), [ZuraffaFilePickerPlugin.kt](packages/zuraffa_file_picker_android/android/src/main/kotlin/com/zuraffa/file_picker/ZuraffaFilePickerPlugin.kt#L107-L165), [ZuraffaFilePickerPlugin.kt](packages/zuraffa_file_picker_android/android/src/main/kotlin/com/zuraffa/file_picker/ZuraffaFilePickerPlugin.kt#L237-L253), [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_macos/macos/Classes/SwiftZuraffaFilePickerPlugin.swift#L23-L35)

## Where to Go Next

The wire vocabulary and method contract are the substrate; the next page shows how a raw descriptor map becomes a fully-typed, validated `PickedFile` entity — including Zorphy generation and serialization. From there, the routing authority that produces the `source` value is detailed in [PickerSourceRouter: The Single Routing Authority](20-pickersourcerouter-the-single-routing-authority), and the native internals that answer each method are covered in [Android Storage Access Framework Internals and Cache Snapshots](23-android-storage-access-framework-internals-and-cache-snapshots), [iOS Document Picker, Export, and Directory Flows](24-ios-document-picker-export-and-directory-flows), and [macOS Non-Modal Open and Save Panels](25-macos-non-modal-open-and-save-panels). To see how the adapter is registered as the real port, read [Dependency Injection and the Platform Port Factory Seam](12-dependency-injection-and-the-platform-port-factory-seam).