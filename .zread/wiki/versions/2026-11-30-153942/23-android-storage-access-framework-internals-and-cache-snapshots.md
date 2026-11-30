The Android implementation of `zuraffa_file_picker` reconciles a fundamental impedance mismatch in the Android operating system: user-selected files in the **Storage Access Framework (SAF)** are exposed as ephemeral, permission-scoped `content://` URIs rather than POSIX filesystem paths, whereas cross-platform Dart applications expect stable `File` paths that can be opened, hashed, or uploaded directly. This page dissects the internal mechanics of `ZuraffaFilePickerPlugin.kt`, examining how `ACTION_OPEN_DOCUMENT`, `ACTION_CREATE_DOCUMENT`, and `ACTION_OPEN_DOCUMENT_TREE` are orchestrated, how content streams are snapshotted into the application cache (`cacheDir/zuraffa_file_picker`), and how native lifecycle state and concurrency guards preserve the portable contract.

Sources: [ZuraffaFilePickerPlugin.kt](packages/zuraffa_file_picker_android/android/src/main/kotlin/com/zuraffa/file_picker/ZuraffaFilePickerPlugin.kt#L19-L61), [AndroidManifest.xml](packages/zuraffa_file_picker_android/android/src/main/AndroidManifest.xml#L1-L8)

## Architectural Position: Engine Binding and Activity Lifecycle State

The Kotlin plugin `ZuraffaFilePickerPlugin` implements three Flutter embedding interfaces—`FlutterPlugin`, `ActivityAware`, and `PluginRegistry.ActivityResultListener`—to bridge Flutter's `MethodChannel` into Android's Activity Result API. Because SAF pickers are launched via `startActivityForResult`, the plugin cannot operate without a foreground `Activity` context; instead of caching an application `Context`, it tracks the active `Activity` across attachment and configuration change transitions. When the user rotates the device or resizes the window, `onDetachedFromActivityForConfigChanges` clears `activity` to `null`, and `onReattachedToActivityForConfigChanges` rebinds the new `Activity` instance and re-registers `this` as an `ActivityResultListener`.

At the Dart registration seam, `ZuraffaFilePickerAndroid.registerWith()` binds `MethodChannelZuraffaFilePicker` onto `ZuraffaFilePickerPlatform.instance` and sets `MethodChannelFilePickerAdapter` as the default `FilePickerPort` factory. Once registered, any call from `FilePickerService` traverses the channel `"zuraffa_file_picker"` into `onMethodCall`. To prevent concurrent OS modal flows, `onMethodCall` inspects `pendingResult`; if an operation is already awaiting an Activity result, any subsequent invocation immediately fails with `result.error("already_active", ...)` before dispatching to `pickFiles`, `saveFile`, or `pickDirectory`.

```mermaid
sequenceDiagram
    participant App as Dart App / FilePickerService
    participant Adapter as MethodChannelFilePickerAdapter
    participant Client as MethodChannelZuraffaFilePicker
    participant Plugin as ZuraffaFilePickerPlugin
    participant SAF as Android SAF Intent / DocumentsProvider

    App->>Adapter: pickFiles(FilePickOptions)
    Adapter->>Client: invokeMethod("pickFiles", optionsMap)
    Client->>Plugin: onMethodCall(call, result)
    alt pendingResult != null
        Plugin-->>Client: error("already_active")
    else activity == null
        Plugin-->>Client: error("no_activity")
    else valid activity
        Plugin->>Plugin: pendingResult = result
        Plugin->>SAF: startActivityForResult(ACTION_OPEN_DOCUMENT, 40781)
        SAF-->>Plugin: onActivityResult(40781, RESULT_OK, data)
        Plugin->>SAF: ContentResolver query & openInputStream(uri)
        SAF-->>Plugin: DisplayName + InputStream
        Plugin->>Plugin: copyToCache(cacheDir/zuraffa_file_picker)
        Plugin-->>Client: result.success(List<Map> descriptors)
        Client-->>Adapter: List<Map> or null
        Adapter-->>App: FilePickResult
    end
```

Sources: [zuraffa_file_picker_android.dart](packages/zuraffa_file_picker_android/lib/zuraffa_file_picker_android.dart#L4-L13), [ZuraffaFilePickerPlugin.kt](packages/zuraffa_file_picker_android/android/src/main/kotlin/com/zuraffa/file_picker/ZuraffaFilePickerPlugin.kt#L63-L105), [method_channel_zuraffa_file_picker.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_zuraffa_file_picker.dart#L9-L37)

## First-Principles Motivation: Content URIs Versus Cache Snapshots

In Android's SAF model, document providers (such as `ExternalStorageProvider`, `DownloadsProvider`, or cloud providers like Google Drive) grant temporary read or write access to a `android.net.Uri` of the form `content://<authority>/<document_id>`. While `ContentResolver.openInputStream(uri)` and `ContentResolver.openOutputStream(uri)` can read or write bytes through that URI, the URI itself is not a filesystem path: low-level system calls, native C libraries, external processes, or Dart packages expecting a `File(path)` cannot open `content://` strings. Furthermore, the URI grant is scoped to the activity instance that received the result and is not guaranteed to remain valid once the activity is destroyed.

To uphold the cross-platform contract where `PickedFile.path` is always a readable filesystem `String`, `ZuraffaFilePickerPlugin` snapshots document contents into the app's internal cache directory (`context.cacheDir/zuraffa_file_picker`) before returning descriptors to Dart. Directory picking (`ACTION_OPEN_DOCUMENT_TREE`) is the deliberate exception: because a directory tree URI represents a hierarchical namespace grant rather than a byte stream that can be copied as a single file, `pickDirectory` attempts a best-effort mathematical mapping from `primary:<relative>` tree document IDs to `/storage/emulated/0/<relative>` via `Environment.getExternalStorageDirectory()`.

Sources: [ZuraffaFilePickerPlugin.kt](packages/zuraffa_file_picker_android/android/src/main/kotlin/com/zuraffa/file_picker/ZuraffaFilePickerPlugin.kt#L19-L28), [ZuraffaFilePickerPlugin.kt](packages/zuraffa_file_picker_android/android/src/main/kotlin/com/zuraffa/file_picker/ZuraffaFilePickerPlugin.kt#L258-L301), [ZuraffaFilePickerPlugin.kt](packages/zuraffa_file_picker_android/android/src/main/kotlin/com/zuraffa/file_picker/ZuraffaFilePickerPlugin.kt#L303-L321)

## Operation 1 Internals: `pickFiles` and Intent Filter Synthesis

When `pickFiles` is invoked, the plugin constructs an `Intent(Intent.ACTION_OPEN_DOCUMENT)` with `Intent.CATEGORY_OPENABLE` added so that only providers capable of opening a content stream are displayed. Wire arguments arriving from `MethodChannelFilePickerAdapter` (`type`, `allowedExtensions`, `multiple`, `source`, and optional `initialDirectory`) are evaluated selectively: Android always uses the system SAF document UI, so `source` is ignored, and because `ACTION_OPEN_DOCUMENT` does not honor a standard string path extra across all providers in this implementation, `initialDirectory` (`KEY_INITIAL_DIRECTORY`) is also ignored.

The core filter translation occurs in `mimeFilterFor(type, extensions)`, which maps the high-level `FileType` enum string and extension list into a primary MIME type string for `setType(mime)` and an optional `Array<String>` for `Intent.putExtra(Intent.EXTRA_MIME_TYPES, extraMimes)`. Using `EXTRA_MIME_TYPES` alongside a broad primary type (`"*/*"`) is essential on Android because `ACTION_OPEN_DOCUMENT` intersects `setType()` with `EXTRA_MIME_TYPES` when both are present.

| Wire `type` Value | Primary `setType(mime)` | `EXTRA_MIME_TYPES` Array | Android SAF Filtering Behavior |
| :--- | :--- | :--- | :--- |
| `"image"` | `"image/*"` | `null` | All image subtypes (`image/jpeg`, `image/png`, `image/heic`, etc.) |
| `"video"` | `"video/*"` | `null` | All video subtypes |
| `"audio"` | `"audio/*"` | `null` | All audio subtypes |
| `"media"` | `"*/*"` | `["image/*", "video/*", "audio/*"]` | Union of images, videos, and audio via `EXTRA_MIME_TYPES` |
| `"custom"` | `"*/*"` | Resolved per extension via `MimeTypeMap` | Specific MIME types mapped from `allowedExtensions`; unknown extensions fall back to `"application/octet-stream"` |
| `"any"` (or default) | `"*/*"` | `null` | Unrestricted document selection across all providers |

Sources: [ZuraffaFilePickerPlugin.kt](packages/zuraffa_file_picker_android/android/src/main/kotlin/com/zuraffa/file_picker/ZuraffaFilePickerPlugin.kt#L107-L128), [ZuraffaFilePickerPlugin.kt](packages/zuraffa_file_picker_android/android/src/main/kotlin/com/zuraffa/file_picker/ZuraffaFilePickerPlugin.kt#L167-L182)

## The Cache Snapshot Pipeline: `describeAndCopy`, `queryName`, and `copyToCache`

When `onActivityResult` receives `PICK_FILES_REQUEST` (`40781`) with `resultCode == Activity.RESULT_OK`, the plugin extracts selected URIs from two possible locations in the returned `Intent`: single-selection picks place the URI in `data.data`, while multi-selection (`EXTRA_ALLOW_MULTIPLE = true`) places items in `data.clipData`. The plugin iterates `0 until clip.itemCount`, deduplicating URIs via `!uris.contains(it)` while preserving provider selection order.

Each unique `Uri` is passed to `describeAndCopy(context, uri)`, which orchestrates three distinct steps inside a `try` block returning `Map<String, Any?>?`:

1. **Display Name Resolution (`queryName`)**: Queries `context.contentResolver.query(uri, null, null, null, null)` for `OpenableColumns.DISPLAY_NAME`. If the cursor is non-null, `getColumnIndex(OpenableColumns.DISPLAY_NAME) >= 0`, and `moveToFirst()` succeeds, it extracts the provider's display name; otherwise it falls back to `uri.lastPathSegment`, and finally to `"document"` in `describeAndCopy` if both are null.
2. **Byte Stream Copy (`copyToCache`)**: Ensures `File(context.cacheDir, "zuraffa_file_picker")` exists via `mkdirs()`, strips any directory separators from `name` using `name.substringAfterLast('/')` to prevent path traversal, and constructs a collision-free target filename `"${UUID.randomUUID()}_$safeName"`. The `UUID` prefix guarantees that picking two different files with the same display name (e.g., `image.jpg` from two folders) never overwrites the first cached file. It then opens `context.contentResolver.openInputStream(uri)` and streams bytes via `input.copyTo(output)` into the target file.
3. **Metadata & Size Assembly**: Resolves `mime` via `context.contentResolver.getType(uri)` and measures `size` directly from the newly written cache file via `file.length()`, returning `{path: file.absolutePath, name: name, size: file.length(), mime: mime}`.

Because `uris.mapNotNull { describeAndCopy(currentActivity, it) }` is used, if `queryName` or `openInputStream` throws an `Exception` for one specific URI in a multi-select batch (for example, a provider temporarily revoking access mid-batch), `describeAndCopy` catches the exception and returns `null`, causing `mapNotNull` to omit that single failed item rather than crashing the entire `pickFiles` call.

```mermaid
flowchart TD
    START["onActivityResult(PICK_FILES_REQUEST)"] --> CHK{"resultCode == RESULT_OK<br/>and data != null?"}
    CHK -->|No / Dismissed| NULL1["result.success(null)"]
    CHK -->|Yes| COLLECT["Collect unique URIs from<br/>data.data + data.clipData"]
    COLLECT --> MAP["uris.mapNotNull { describeAndCopy(ctx, uri) }"]
    MAP --> QNAME["queryName(uri)<br/>OpenableColumns.DISPLAY_NAME"]
    QNAME --> MIME["context.contentResolver.getType(uri)"]
    MIME --> COPY["copyToCache(ctx, uri, safeName)<br/>cacheDir/zuraffa_file_picker/UUID_name"]
    COPY --> META["Map(path, name, size: file.length(), mimeType)"]
    MAP --> RES["result.success(descriptors)"]
```

Sources: [ZuraffaFilePickerPlugin.kt](packages/zuraffa_file_picker_android/android/src/main/kotlin/com/zuraffa/file_picker/ZuraffaFilePickerPlugin.kt#L184-L210), [ZuraffaFilePickerPlugin.kt](packages/zuraffa_file_picker_android/android/src/main/kotlin/com/zuraffa/file_picker/ZuraffaFilePickerPlugin.kt#L258-L301)

## Operation 2 Internals: `saveFile` Write-Back and Snapshot Symmetry

`saveFile` launches `Intent(Intent.ACTION_CREATE_DOCUMENT)` with request code `SAVE_FILE_REQUEST` (`40782`). Before launching the intent, the plugin derives the document's MIME type by extracting the substring after the last `'.'` in `fileName` (defaulting to `""` if no extension exists, or `"application/octet-stream"` if `MimeTypeMap.getSingleton().getMimeTypeFromExtension(...)` returns null) and passes `fileName` via `Intent.putExtra(Intent.EXTRA_TITLE, fileName)`. Any optional `bytes` (`ByteArray?`) sent over the wire is held in the instance field `saveBytes` while the system creation dialog is foreground.

When `onActivityResult` returns for `SAVE_FILE_REQUEST`, the plugin executes a fault-tolerant write-then-snapshot sequence:

- If the user dismissed the dialog (`resultCode != Activity.RESULT_OK` or `data?.data == null`), `saveBytes` is immediately cleared to `null` and `result.success(null)` is returned.
- If an `uri` was created and `activity` is still attached, any non-null `saveBytes` payload is written to `currentActivity.contentResolver.openOutputStream(uri)?.use { out -> out.write(bytes) }` inside a `try ... catch (_: Exception) {}` block. Even if `openOutputStream` or `out.write(bytes)` fails, the catch block deliberately suppresses the exception because SAF has already created the empty document at `uri`.
- Regardless of whether `bytes` was null, written successfully, or failed to write, the plugin clears `saveBytes = null` and invokes `snapshot(currentActivity, uri)`. `snapshot` calls `queryName` and `copyToCache` to read the newly created document back from the provider and materialize it in `cacheDir/zuraffa_file_picker`, returning the absolute cache `String?` path (or `null` if reading back fails) to Dart.

| Phase / Exit Condition | `SAVE_FILE_REQUEST` Branch | `saveBytes` Lifecycle | Returned Wire Value |
| :--- | :--- | :--- | :--- |
| Dismissed (`resultCode != RESULT_OK` / `data == null`) | Clears state, resolves success | `saveBytes = null` | `null` (Dart treats as canceled `String?`) |
| Activity detached mid-save | Clears state, emits error | `saveBytes = null` | `FlutterError("no_activity")` |
| Created with `bytes` (write succeeds) | Writes bytes to `openOutputStream(uri)`, snapshots back to cache | `saveBytes = null` | Cache snapshot `absolutePath` |
| Created with `bytes` (provider write throws) | Catches `Exception`, snapshots empty document from `uri` | `saveBytes = null` | Cache snapshot `absolutePath` |
| Created without `bytes` (`bytes == null`) | Skips write, snapshots empty document from `uri` | Already `null` | Cache snapshot `absolutePath` |

Sources: [ZuraffaFilePickerPlugin.kt](packages/zuraffa_file_picker_android/android/src/main/kotlin/com/zuraffa/file_picker/ZuraffaFilePickerPlugin.kt#L130-L152), [ZuraffaFilePickerPlugin.kt](packages/zuraffa_file_picker_android/android/src/main/kotlin/com/zuraffa/file_picker/ZuraffaFilePickerPlugin.kt#L211-L236), [ZuraffaFilePickerPlugin.kt](packages/zuraffa_file_picker_android/android/src/main/kotlin/com/zuraffa/file_picker/ZuraffaFilePickerPlugin.kt#L273-L279)

## Operation 3 Internals: `pickDirectory` and `treeUriToPath` Mapping

Directory selection invokes `Intent(Intent.ACTION_OPEN_DOCUMENT_TREE)` with request code `PICK_DIRECTORY_REQUEST` (`40783`). When `onActivityResult` receives `RESULT_OK`, it extracts the tree URI from `data?.data` and passes it to `treeUriToPath(uri)`.

Unlike individual document URIs which can be streamed into a cache file, a directory tree cannot be copied into `cacheDir`. Instead, `treeUriToPath` uses `DocumentsContract.getTreeDocumentId(uri)` and checks whether the document ID begins with `"primary:"` (which identifies the device's primary shared/external storage volume). If matched, it strips `"primary:"`, replaces `':'` separators with `'/'`, and joins the relative path onto `Environment.getExternalStorageDirectory()`. If the URI points to any other provider or volume—such as an SD card (`<UUID>:...`), a USB drive, or a cloud document provider like Google Drive—`treeUriToPath` returns `null`, and `onActivityResult` replies with `result.error("unresolved_directory", ...)`.

Sources: [ZuraffaFilePickerPlugin.kt](packages/zuraffa_file_picker_android/android/src/main/kotlin/com/zuraffa/file_picker/ZuraffaFilePickerPlugin.kt#L154-L165), [ZuraffaFilePickerPlugin.kt](packages/zuraffa_file_picker_android/android/src/main/kotlin/com/zuraffa/file_picker/ZuraffaFilePickerPlugin.kt#L237-L256), [ZuraffaFilePickerPlugin.kt](packages/zuraffa_file_picker_android/android/src/main/kotlin/com/zuraffa/file_picker/ZuraffaFilePickerPlugin.kt#L303-L321)

## Cross-Operation Comparison and Native State Matrix

The table below consolidates the SAF intents, request codes, wire argument consumption, and snapshot behaviors across all three picker operations implemented in `ZuraffaFilePickerPlugin.kt`.

| Dimension | `pickFiles` | `saveFile` | `pickDirectory` |
| :--- | :--- | :--- | :--- |
| **SAF Intent Action** | `Intent.ACTION_OPEN_DOCUMENT` | `Intent.ACTION_CREATE_DOCUMENT` | `Intent.ACTION_OPEN_DOCUMENT_TREE` |
| **Request Code Constant** | `PICK_FILES_REQUEST` (`40781`) | `SAVE_FILE_REQUEST` (`40782`) | `PICK_DIRECTORY_REQUEST` (`40783`) |
| **Category & Flags** | `CATEGORY_OPENABLE`, `EXTRA_ALLOW_MULTIPLE` | `CATEGORY_OPENABLE` | Default category |
| **Consumed Wire Keys** | `type`, `allowedExtensions`, `multiple` | `fileName`, `bytes` | None (`initialDirectory` ignored) |
| **Ignored Wire Keys** | `source`, `initialDirectory` | `initialDirectory` | `initialDirectory` |
| **State Field Held** | `pendingResult` | `pendingResult`, `saveBytes` | `pendingResult` |
| **Snapshot / Path Mechanism** | `copyToCache` into `cacheDir/zuraffa_file_picker` | Write bytes to `uri`, then `copyToCache` into `cacheDir/zuraffa_file_picker` | `treeUriToPath` on `primary:` or error |
| **Cancellation (`RESULT_CANCELED`)** | `result.success(null)` | `result.success(null)` | `result.success(null)` |
| **Non-Cancellation Errors** | `already_active`, `no_activity` | `already_active`, `no_activity` | `already_active`, `no_activity`, `unresolved_directory` |

Sources: [ZuraffaFilePickerPlugin.kt](packages/zuraffa_file_picker_android/android/src/main/kotlin/com/zuraffa/file_picker/ZuraffaFilePickerPlugin.kt#L32-L56), [ZuraffaFilePickerPlugin.kt](packages/zuraffa_file_picker_android/android/src/main/kotlin/com/zuraffa/file_picker/ZuraffaFilePickerPlugin.kt#L91-L256), [method_channel_file_picker_adapter.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_file_picker_adapter.dart#L35-L69)

## Cache Lifetime and Eviction Semantics

Because all picked files and saved files are materialized under `context.cacheDir` (`/data/user/0/<package>/cache/zuraffa_file_picker`), they reside in Android's **internal cache storage**. Unlike `context.filesDir`, files in `context.cacheDir` may be evicted by the operating system under storage pressure or cleared when the user clears the application cache. Furthermore, Android does not automatically garbage-collect old UUID-prefixed files inside `cacheDir/zuraffa_file_picker` on every picker invocation within a single app session. Application developers must treat `PickedFile.path` and the `String?` returned by `saveFile` as ephemeral session paths: if a file needs to persist beyond the current app lifecycle or survive low-storage eviction, the application must copy or move the cached snapshot into durable app storage or upload it immediately after picking.

Sources: [ZuraffaFilePickerPlugin.kt](packages/zuraffa_file_picker_android/android/src/main/kotlin/com/zuraffa/file_picker/ZuraffaFilePickerPlugin.kt#L291-L301), [README.md](packages/zuraffa_file_picker_android/README.md#L19-L22)

## Where to Go Next

Having examined the Android SAF internals and cache snapshot architecture, continue exploring the other native platform implementations and underlying contracts:
- [iOS Document Picker, Export, and Directory Flows](24-ios-document-picker-export-and-directory-flows)
- [macOS Non-Modal Open and Save Panels](25-macos-non-modal-open-and-save-panels)
- [Android Onboarding: No Permissions, Minimum SDK 23](6-android-onboarding-no-permissions-minimum-sdk-23)
- [Bridging Native Descriptor Maps onto Typed Entities](19-bridging-native-descriptor-maps-onto-typed-entities)
- [Wire Vocabulary, MethodChannel Contract, and Safe Fallbacks](18-wire-vocabulary-methodchannel-contract-and-safe-fallbacks)