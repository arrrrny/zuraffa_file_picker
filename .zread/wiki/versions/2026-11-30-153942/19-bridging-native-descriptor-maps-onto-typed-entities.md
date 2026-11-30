Native operating system pickers—Android's Storage Access Framework, iOS's `UIDocumentPickerViewController` and `PHPickerViewController`, and macOS's `NSOpenPanel`/`NSSavePanel`—expose heterogeneous platform types (`Uri`, `URL`, `NSItemProvider`, `ContentResolver` cursors) wrapped in asynchronous delegate or activity callbacks. Bridging these platform boundaries onto a strictly typed Dart domain (`PickedFile`, `FilePickResult`, and nullable filesystem path strings) requires a deliberate translation layer that eliminates platform-specific resource handles, enforces structural invariants, and preserves cancellation as a first-class value rather than an exceptional state. Within the `zuraffa_file_picker` federated architecture, this translation is executed across three sequential stages: native descriptor assembly in Kotlin/Swift, StandardMethodCodec envelope unwrapping in `MethodChannelZuraffaFilePicker`, and structural normalization in `MethodChannelFilePickerAdapter`.

```mermaid
flowchart LR
    subgraph Native["Native OS Layer (Kotlin / Swift)"]
        OS["System Picker API<br/>(SAF / UIDocumentPicker / PHPicker / NSOpenPanel)"]
        CP["Snapshot / Copy to App Storage<br/>(cacheDir / tmp)"]
        DM["Descriptor Map Assembly<br/>{path, name, size, mimeType}"]
        OS --> CP --> DM
    end

    subgraph Wire["MethodChannel Protocol Layer"]
        MC["MethodChannelZuraffaFilePicker<br/>(Channel: 'zuraffa_file_picker')"]
        PI["ZuraffaFilePickerPlatform<br/>(List&lt;Map&gt;? | String?)"]
        MC --> PI
    end

    subgraph Bridge["Dart Bridge & Domain Layer"]
        AD["MethodChannelFilePickerAdapter<br/>(Type Coercion & Safe Defaults)"]
        PF["PickedFile Entity<br/>(Zorphy Immutable Value Object)"]
        RES["FilePickResult<br/>(Empty List = Cancellation)"]
        AD --> PF --> RES
    end

    DM -->|StandardMethodCodec| MC
    PI --> AD
```

## Stage 1: Native Descriptor Assembly and Scalar Path Resolution

Before any data reaches the Dart virtual machine, each native plugin must convert raw operating system references into a uniform, serializable schema. For multi-file selection (`pickFiles`), every platform constructs a four-key dictionary containing `path` (`String`), `name` (`String`), `size` (`Int` / `Long`), and `mimeType` (`String?`). For single-target operations (`saveFile` and `pickDirectory`), native plugins resolve directly to a nullable filesystem `String` path (`null` when the user dismisses the system dialog). Because system picker URIs—such as Android `content://` URIs or iOS `NSItemProvider` URLs—are transient or permission-scoped, native implementations first copy selected files into application-controlled storage (`cacheDir/zuraffa_file_picker` on Android, `tmp/zuraffa_file_picker` on iOS) or wait for `asCopy: true` export completion so that `path` always points to a directly readable file and `size` reflects the true byte length on disk.

Sources: [ZuraffaFilePickerPlugin.kt](packages/zuraffa_file_picker_android/android/src/main/kotlin/com/zuraffa/file_picker/ZuraffaFilePickerPlugin.kt#L19-L56), [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L5-L29)

On **Android**, `ZuraffaFilePickerPlugin` handles `ACTION_OPEN_DOCUMENT` results in `onActivityResult`. It extracts unique `Uri` instances from both `data.data` and `data.clipData`, then maps each `Uri` through `describeAndCopy`. Metadata extraction queries `OpenableColumns.DISPLAY_NAME` via `ContentResolver` (falling back to `"document"` if the provider omits a display name) and resolves the MIME type via `contentResolver.getType(uri)`. Simultaneously, `copyToCache` streams the document into `cacheDir/zuraffa_file_picker/<UUID>_<safeName>` and packages the four descriptor keys (`KEY_PATH`, `KEY_NAME`, `KEY_SIZE`, `KEY_MIME`) into a `Map<String, Any?>`. Any `Exception` during metadata query or cache copy causes `describeAndCopy` to return `null`, which `mapNotNull` silently filters out before returning the list of maps to Flutter.

Sources: [ZuraffaFilePickerPlugin.kt](packages/zuraffa_file_picker_android/android/src/main/kotlin/com/zuraffa/file_picker/ZuraffaFilePickerPlugin.kt#L184-L210), [ZuraffaFilePickerPlugin.kt](packages/zuraffa_file_picker_android/android/src/main/kotlin/com/zuraffa/file_picker/ZuraffaFilePickerPlugin.kt#L258-L301)

On **iOS**, `SwiftZuraffaFilePickerPlugin` assembles descriptor dictionaries across two distinct `UIDocumentPickerDelegate` and `PHPickerViewControllerDelegate` paths. When `UIDocumentPickerViewController` finishes with `asCopy: true`, `documentPicker(_:didPickDocumentsAt:)` maps each `URL` directly to `["path": url.path, "name": url.lastPathComponent, "size": fileSize(at: url), "mimeType": ...]`. When `PHPickerViewController` finishes, `picker(_:didFinishPicking:)` dispatches concurrent `loadFileRepresentation` calls on a `DispatchGroup`, copies each representation into `tmp/zuraffa_file_picker/<UUID>_<baseName>.<ext>` via `copyIntoPickerTemp`, and atomically writes each populated `[String: Any?]` descriptor into its corresponding index under an `NSLock`.

Sources: [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L233-L257), [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L267-L332), [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L348-L416)

On **macOS**, `SwiftZuraffaFilePickerPlugin` uses non-modal `NSOpenPanel.begin(completionHandler:)`. Once the user confirms (`response == .OK`), `panel.urls` is mapped into an array of `[String: Any?]` dictionaries where `size` is read from `FileManager.default.attributesOfItem` and `mimeType` is extracted from `url.resourceValues(forKeys: [.contentTypeKey]).contentType?.preferredMIMEType`. Across all three platforms, `saveFile` and `pickDirectory` bypass dictionary assembly entirely and return either `url.path` / `snapshot(...).absolutePath` on success or `nil` / `null` on dismissal.

Sources: [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_macos/macos/Classes/SwiftZuraffaFilePickerPlugin.swift#L39-L69), [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_macos/macos/Classes/SwiftZuraffaFilePickerPlugin.swift#L73-L153), [ZuraffaFilePickerPlugin.kt](packages/zuraffa_file_picker_android/android/src/main/kotlin/com/zuraffa/file_picker/ZuraffaFilePickerPlugin.kt#L211-L279)

The following table summarizes how each native platform populates the four descriptor fields and handles single-path results:

| Wire Key / Return Type | Android (`ZuraffaFilePickerPlugin.kt`) | iOS (`SwiftZuraffaFilePickerPlugin.swift`) | macOS (`SwiftZuraffaFilePickerPlugin.swift`) |
| :--- | :--- | :--- | :--- |
| **`path` (`String`)** | `File.absolutePath` in `cacheDir/zuraffa_file_picker/` | `URL.path` in `tmp/zuraffa_file_picker/` or exported `tmp` | `URL.path` of selected `NSOpenPanel` item |
| **`name` (`String`)** | `OpenableColumns.DISPLAY_NAME` (fallback: `"document"`) | `URL.lastPathComponent` (or `<UUID>_<suggestedName>.<ext>`) | `URL.lastPathComponent` |
| **`size` (`Long` / `Int`)** | `File.length()` of cached copy | `FileManager` `.size` attribute (fallback: `0`) | `FileManager` `.size` attribute (fallback: `0`) |
| **`mimeType` (`String?`)** | `ContentResolver.getType(uri)` | `UTType(...).preferredMIMEType` | `URLResourceValues.contentType.preferredMIMEType` |
| **Dismissed `pickFiles`** | `result.success(null)` | `result(nil)` | `result(nil)` |
| **Dismissed `saveFile` / `pickDirectory`** | `result.success(null)` | `result(nil)` | `result(nil)` |

Sources: [ZuraffaFilePickerPlugin.kt](packages/zuraffa_file_picker_android/android/src/main/kotlin/com/zuraffa/file_picker/ZuraffaFilePickerPlugin.kt#L38-L48), [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L242-L263), [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_macos/macos/Classes/SwiftZuraffaFilePickerPlugin.swift#L53-L66)

## Stage 2: Channel Unwrapping and Platform Interface Contract

Once native code invokes the `FlutterResult` / `MethodChannel.Result` callback, Flutter's `StandardMethodCodec` deserializes the payload into Dart objects. The client half of the channel, `MethodChannelZuraffaFilePicker`, isolates this transport mechanics behind `ZuraffaFilePickerPlatform`. In `pickFiles`, `channel.invokeMethod<List<Object?>?>` receives a raw `List<Object?>?`. If the native side returned `null` (cancellation), the null-aware cascade short-circuits and returns `null` directly to the caller. If the native side returned a list of serialized maps, each entry is structurally cast via `Map<Object?, Object?>.from(entry as Map)` into a `List<Map<Object?, Object?>>`.

Sources: [method_channel_zuraffa_file_picker.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_zuraffa_file_picker.dart#L9-L25), [file_picker_platform_interface.dart](packages/zuraffa_file_picker_platform_interface/lib/src/file_picker_platform_interface.dart#L28-L66)

A critical architectural property of `ZuraffaFilePickerPlatform` is its fail-safe default implementation, `DefaultZuraffaFilePickerPlatform`. When no federated platform package (`_android`, `_ios`, `_macos`) has registered an override, `DefaultZuraffaFilePickerPlatform` resolves `pickFiles` to `null` and `saveFile` / `pickDirectory` to `null`. Consequently, even in headless environments without a native engine, the channel contract safely degrades to cancellation values rather than throwing `MissingPluginException`.

Sources: [file_picker_platform_interface.dart](packages/zuraffa_file_picker_platform_interface/lib/src/file_picker_platform_interface.dart#L77-L91), [method_channel_port_test.dart](packages/zuraffa_file_picker_platform_interface/test/method_channel_port_test.dart#L89-L114)

## Stage 3: Bridging Unstructured Maps onto Typed Domain Entities

The final stage of the bridge is implemented by `MethodChannelFilePickerAdapter`, which implements the pure-Dart `FilePickerPort` interface and translates untyped wire primitives into strongly typed domain entities. Unlike JSON deserialization—which typically relies on `json_serializable` with `checked: true` and throws `CheckedFromJsonException` on type mismatches—platform channel replies originate from three independent native implementations (Kotlin on Android, Swift on iOS, Swift on macOS) where integer widths, nullability, and string formatting can vary across OS versions or provider implementations. `MethodChannelFilePickerAdapter` therefore employs a **non-throwing structural normalization strategy** via `_toPickedFile` and `_toInt`.

Sources: [method_channel_file_picker_adapter.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_file_picker_adapter.dart#L21-L56), [picked_file.g.dart](packages/zuraffa_file_picker/lib/src/domain/entities/picked_file/picked_file.g.dart#L9-L18)

When `MethodChannelFilePickerAdapter.pickFiles` awaits `platform.pickFiles(...)`, it evaluates the returned `List<Map<Object?, Object?>>?`:
1. **Cancellation Branch (`descriptors == null`)**: Immediately returns `FilePickResult.canceled` (an immutable constant holding an empty `List<PickedFile>` where `isCanceled == true`).
2. **Success Branch (`descriptors != null`)**: Iterates over each `Map<Object?, Object?>` and invokes `_toPickedFile(descriptor)` to construct a `PickedFile` entity, wrapping the resulting list in a `FilePickResult`.

Sources: [method_channel_file_picker_adapter.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_file_picker_adapter.dart#L35-L57), [file_pick_result.dart](packages/zuraffa_file_picker/lib/src/domain/entities/file_pick_result/file_pick_result.dart#L4-L19)

Inside `_toPickedFile`, each of the four wire keys defined in `FilePickerWire` is resolved with deterministic coercion rules so that missing or malformed fields degrade to safe domain defaults (`''`, `0`, or `null`) instead of crashing the picker flow:

```mermaid
flowchart TD
    RAW["Raw Descriptor Map<br/>Map&lt;Object?, Object?&gt;"]
    P{"descriptor[FilePickerWire.path] ?? ''"}
    N{"descriptor[FilePickerWire.name] ?? ''"}
    S{"descriptor[FilePickerWire.size]"}
    M{"descriptor[FilePickerWire.mimeType]?.toString()"}
    CO{"_toInt(value)"}

    RAW --> P --> PF["PickedFile.path (String)"]
    RAW --> N --> PF2["PickedFile.name (String)"]
    RAW --> S --> CO
    CO -->|is int| I["value"]
    CO -->|is num| NUM["value.toInt()"]
    CO -->|is String| STR["int.tryParse(value) ?? 0"]
    CO -->|other / null| DEF["0"]
    I --> SZ["PickedFile.size (int)"]
    NUM --> SZ
    STR --> SZ
    DEF --> SZ
    RAW --> M --> MT["PickedFile.mimeType (String?)"]
```

Sources: [method_channel_file_picker_adapter.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_file_picker_adapter.dart#L71-L77), [file_picker_platform_interface.dart](packages/zuraffa_file_picker_platform_interface/lib/src/file_picker_platform_interface.dart#L21-L26)

### Field-by-Field Coercion and Degradation Matrix

| `PickedFile` Field | Source Wire Key (`FilePickerWire`) | Dart Coercion Expression | Behavior on Missing / Null / Malformed Input |
| :--- | :--- | :--- | :--- |
| **`path`** (`String`, required) | `FilePickerWire.path` (`'path'`) | `'${descriptor[FilePickerWire.path] ?? ''}` | Null or absent key coerces to empty string `''`. Any non-string value is stringified via interpolation. |
| **`name`** (`String`, required) | `FilePickerWire.name` (`'name'`) | `'${descriptor[FilePickerWire.name] ?? ''}` | Null, absent, or omitted key (e.g. partial descriptor `{path: '/tmp/b.pdf'}`) coerces to `''`. |
| **`size`** (`int`, required) | `FilePickerWire.size` (`'size'`) | `_toInt(descriptor[FilePickerWire.size])` | `int` passes through; `num` calls `.toInt()`; `String` calls `int.tryParse(value) ?? 0`; `null` or unparseable string (`'not-a-number'`) yields `0`. |
| **`mimeType`** (`String?`, optional) | `FilePickerWire.mimeType` (`'mimeType'`) | `descriptor[FilePickerWire.mimeType]?.toString()` | Null or absent key evaluates to `null`; non-null values are converted via `.toString()`. |

Sources: [method_channel_file_picker_adapter.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_file_picker_adapter.dart#L71-L98), [picked_file.dart](packages/zuraffa_file_picker/lib/src/domain/entities/picked_file/picked_file.dart#L6-L24), [method_channel_port_test.dart](packages/zuraffa_file_picker_platform_interface/test/method_channel_port_test.dart#L208-L237)

For `saveFile` and `pickDirectory`, the bridge is a direct pass-through of `Future<String?>`. `MethodChannelFilePickerAdapter.saveFile` serializes optional `fileName`, `initialDirectory`, and `Uint8List? bytes` onto the request map, awaits `platform.saveFile(...)`, and returns the nullable `String?` path directly (or `null` on cancellation). `pickDirectory` forwards `initialDirectory` to `platform.pickDirectory(initialDirectory)` and returns the nullable directory path string.

Sources: [method_channel_file_picker_adapter.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_file_picker_adapter.dart#L59-L69), [file_save_options.dart](packages/zuraffa_file_picker/lib/src/domain/entities/file_save_options/file_save_options.dart#L4-L21), [method_channel_port_test.dart](packages/zuraffa_file_picker_platform_interface/test/method_channel_port_test.dart#L239-L272)

## Native Edge Cases and Contract Verification

While individual field malformation in Dart degrades silently to safe defaults, catastrophic native failures are prevented from masquerading as user cancellation. In iOS `picker(_:didFinishPicking:)`, if the user actually selected items but every single item failed to download from iCloud or copy into `tmp/zuraffa_file_picker/` (leaving `descriptors` entirely empty), the Swift plugin returns a `FlutterError(code: "copy_failed")` rather than `nil`. Returning `nil` in that scenario would cause `MethodChannelFilePickerAdapter` to construct `FilePickResult.canceled`, falsely reporting that the user dismissed the picker when they explicitly selected files.

Sources: [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L294-L331), [method_channel_file_picker_adapter.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_file_picker_adapter.dart#L52-L56)

To verify this bridging behavior deterministically without native execution, `method_channel_port_test.dart` and `media_source_routing_test.dart` inject `_ScriptedFilePickerPlatform` into `MethodChannelFilePickerAdapter`. Tests assert that standard four-key descriptor maps convert cleanly into `PickedFile` instances with exact `path`, `name`, `size`, and `mimeType` values, that partial or string-typed descriptors (`size: '512'`, `size: 'not-a-number'`, `mimeType: null`) degrade without throwing, and that both document and photo-library shapes resolve `null` replies into `FilePickResult.canceled`.

Sources: [method_channel_port_test.dart](packages/zuraffa_file_picker_platform_interface/test/method_channel_port_test.dart#L12-L54), [method_channel_port_test.dart](packages/zuraffa_file_picker_platform_interface/test/method_channel_port_test.dart#L199-L237), [media_source_routing_test.dart](packages/zuraffa_file_picker_platform_interface/test/media_source_routing_test.dart#L141-L227), [registration_test.dart](packages/zuraffa_file_picker_ios/test/registration_test.dart#L121-L147)

## Next Steps

Having examined how raw native maps are bridged into typed domain entities, continue through the remaining pages in the **Deep Dive** catalog:
- [Wire Vocabulary, MethodChannel Contract, and Safe Fallbacks](18-wire-vocabulary-methodchannel-contract-and-safe-fallbacks)
- [PickerSourceRouter: The Single Routing Authority](20-pickersourcerouter-the-single-routing-authority)
- [The iOS Photo Library Source and App-Readable File Copies](21-the-ios-photo-library-source-and-app-readable-file-copies)
- [Extension Filter Parity Between Document and Photo Sources](22-extension-filter-parity-between-document-and-photo-sources)
- [PickedFile Entity, Zorphy Generation, and Serialization](16-pickedfile-entity-zorphy-generation-and-serialization)