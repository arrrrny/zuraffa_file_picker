The iOS photo library source is the plugin's answer to a deceptively hard requirement: let a user pick a photo or video from their **entire** library — not just the two items the document picker happens to surface under "Recents" — without a permission string, and hand the Dart caller a file the app can actually open, measure, and upload. This page dissects that source end to end: how a `media` request is routed to `PHPickerViewController`, why the picker's raw representation URLs are useless outside their completion block, and how the plugin manufactures a durable, app-readable copy in a private temporary directory before a single descriptor crosses the MethodChannel. The scope stops at the native photo path and its copy semantics; the general routing authority lives in [PickerSourceRouter: The Single Routing Authority](20-pickersourcerouter-the-single-routing-authority), the wire contract in [Wire Vocabulary, MethodChannel Contract, and Safe Fallbacks](18-wire-vocabulary-methodchannel-contract-and-safe-fallbacks), and extension parity in [Extension Filter Parity Between Document and Photo Sources](22-extension-filter-parity-between-document-and-photo-sources).

## Why a Second Source Exists at All

Spec 001 shipped only `UIDocumentPickerViewController` on iOS. That was sufficient for PDFs and arbitrary documents, but it left one capability gap that blocked a real downstream consumer: the invoice-upload flow in zik_zak needs `FileType.media` to browse the whole photo library, and the document picker's "Recents only" behavior is exactly the trap that flow cannot tolerate. Spec 002 closes that gap with a second native source backed by `PHPickerViewController`, and pins its semantics to those of `file_picker`'s `FileType.media`: the whole library, images/videos/live photos, HEIC delivered as the original file, and no `NSPhotoLibraryUsageDescription` prompt because PHPicker runs out-of-process and only vends what the user explicitly taps.

The plugin's own header documents this two-source design as a first-class contract, and it is worth reading as the design intent before the mechanism: the Dart side resolves *which* source runs and sends it explicitly, while the Swift side merely switches on that value and defaults to `document` when the key is absent.

Sources: [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L5-L26), [spec.md](specs/002-media-source-pick/spec.md#L5-L18)

## The Handoff: An Explicit Source Key, Never a Re-Derived Rule

The routing decision is made once, in pure Dart, and travels to native code as a resolved string. The `MethodChannelFilePickerAdapter` calls `PickerSourceRouter.resolve(...)` and places the result under the `source` wire key on every `pickFiles` call, so the native side never re-implements the "which source" rule — it only reads an explicit `document` or `photoLibrary` value.

```mermaid
flowchart LR
    A["FilePickOptions\n(type: media, source: auto)"] --> B["MethodChannelFilePickerAdapter.pickFiles"]
    B --> C["PickerSourceRouter.resolve\n(type, requested, host)"]
    C -->|"ios + media/image/video"| D["source = 'photoLibrary'\non the wire"]
    C -->|"otherwise"| E["source = 'document'\non the wire"]
    D --> F["Swift handle(pickFiles)\nPickerSource(raw:)"]
    E --> F
    F --> G["presentPhotoLibrary"]
    F --> H["presentFiles → document"]
```

On the native side, `PickerSource(raw:)` maps the wire string to a private enum. The `nil` case (no `source` key) deliberately falls back to `document` to mirror the Dart default, and an unrecognized value is logged via `NSLog` before defaulting — a fail-loud seam for a typo'd or renamed key rather than a silent re-route. This keeps the routing authority singular while still surfacing a malformed wire value at the native edge.

Sources: [method_channel_file_picker_adapter.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_file_picker_adapter.dart#L36-L57), [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L37-L54)

## Configuring PHPicker: Kind Filters and Selection Limits

Once `presentFiles` sees `.photoLibrary`, it dispatches to `presentPhotoLibrary`, which builds a `PHPickerConfiguration`. Two parameters matter: the **filter** (which media kinds the library shows) and the **selectionLimit** (`0` for unlimited multiple selection, `1` for a single pick). The filter is derived from the request `type` through a small, total mapping — `video` → `.videos`, `media` → `.any(of: [.images, .videos, .livePhotos])`, and everything else → `.images`.

Critically, `allowedExtensions` is **advisory** on this path. PHPicker filters by *kind*, not by extension, so a `media` request with `['jpg','jpeg','png','heic']` still surfaces every image and video the library holds — HEIC included — which is precisely the parity behavior the invoice flow depends on. The presentation itself is dispatched on the main queue, anchors the popover to the topmost view controller for iPad, and stashes the `FlutterResult` in `pendingResult` so the delegate can resolve it later.

| Request `type` | `PHPickerFilter` | Serves |
| --- | --- | --- |
| `video` | `.videos` | Videos only |
| `media` | `.any(of: [.images, .videos, .livePhotos])` | Images, videos, live photos |
| `image` / default | `.images` | Images only |

Sources: [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L104-L158)

## The Core Problem: Representation URLs Are Ephemeral

Here is the crux that justifies the entire copy apparatus. When the user finishes picking, `picker(_:didFinishPicking:)` receives an array of `PHPickerResult`. Each result exposes an `NSItemProvider`, and the file representation loaded from that provider is delivered through `loadFileRepresentation(forTypeIdentifier:)` — but the URL handed to that completion handler is **only valid inside the completion block**. The system stages the representation in a location it reclaims the moment the block returns. Hand that raw URL back to Dart and the app opens it to find nothing there.

The plugin's answer is to copy each representation into its own temporary directory *inside* the completion block, so the descriptor carries a path that outlives the block. The diagram below shows the concurrency model: a `DispatchGroup` tracks every in-flight copy, an `NSLock` guards the shared descriptor array (the completions run concurrently), and `group.notify` fires the single `FlutterResult` only after all copies settle.

```mermaid
flowchart TD
    A["didFinishPicking(results)"] --> B{"results empty?"}
    B -->|"yes (dismissed)"| C["result(nil)\ncancellation as a value"]
    B -->|"no"| D["allocate descriptors[count]\nlock + DispatchGroup"]
    D --> E["for each PHPickerResult"]
    E --> F["pickableTypeIdentifier(from: provider)"]
    F --> G["group.enter()\nloadFileRepresentation(...)"]
    G --> H["copyIntoPickerTemp(url, provider)"]
    H --> I["lock → descriptors[index] = ... → unlock\ngroup.leave()"]
    I --> J{"all copies done?\ngroup.notify(main)"}
    J --> K["filter non-empty\ndelivered"]
    K --> L{"delivered empty?"}
    L -->|"yes"| M["FlutterError copy_failed"]
    L -->|"no"| N["result(delivered)"]
```

Sources: [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L267-L332)

## Preserving the Original: Type-Identifier Selection

Before a copy can happen, the plugin must choose *which* representation to load, and this choice is what preserves HEIC as the original file rather than a transcoded JPEG. `pickableTypeIdentifier(from:)` walks the provider's `registeredTypeIdentifiers` and returns the first that conforms to `.image` or `.movie` — the native representation — falling back to the first registered identifier only if none match. Because the native image representation for an iPhone photo is HEIC, `size` reflects the real byte size of the original asset, and the extension derived from the copied file keeps the MIME type recoverable. An item with no loadable type identifier is logged and skipped without aborting the batch — a single unreadable item must not lose the whole pick.

Sources: [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L334-L346)

## Manufacturing the App-Readable Copy

`copyIntoPickerTemp(_:provider:)` is where an ephemeral representation becomes a durable, app-owned file. It performs four distinct jobs, and the ordering is deliberate.

First, it ensures a private subdirectory `tmp/zuraffa_file_picker/` exists (creating it with intermediate directories on demand). Second, it runs an **age-gated prune**: because iOS empties `tmp` only opportunistically, repeated picks would otherwise grow this directory every session, so any file whose `contentModificationDate` is older than 24 hours is removed. The freshly written copy is never at risk because it is created *after* the prune and its path is about to be handed to Dart. Third, it constructs a **stable, unique, app-chosen name** — a `UUID` prefix plus the provider's suggested name (sanitized of `/`) and the representation's real extension (or `dat` when absent) — so `name` reads like the picker's own name and the extension keeps the MIME type derivable. Fourth, it `copyItem`s the representation to that target and returns the new URL, or `nil` on any failure.

| Step | Mechanism | Purpose |
| --- | --- | --- |
| Directory | `tmp/zuraffa_file_picker/` created on demand | App-owned, stable location |
| Prune | Remove files older than 24h by mtime | Bound session growth |
| Naming | `UUID_suggestedName.ext` | Unique, readable, MIME-derivable |
| Copy | `FileManager.copyItem` | Durable path outliving the block |

Sources: [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L348-L388)

## Descriptor Population Parity

Once a copy succeeds, the descriptor built for that item mirrors exactly the shape the document source produces, so downstream Dart cannot tell the two sources apart. The `path` is the copied file's path, `name` is its last path component, `size` is measured from the copied file via `fileSize(at:)` (real bytes, never zero or a placeholder), and `mimeType` is derived from the file extension through `UTType`, yielding `null` when undeterminable. This parity is the whole point of the copy: it lets the photo source satisfy the same `PickedFile` population contract as the document source, which spec 002 pins as FR-3.

Sources: [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L304-L313), [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L413-L416), [spec.md](specs/002-media-source-pick/spec.md#L40-L46)

## Cancellation Is a Value — But a Failed Copy Is Not

The photo source sharpens the "cancellation is a value" contract into two clearly separated states, and the distinction is the subtle part. When the user **dismisses** the picker, `results` is empty and the plugin resolves `nil`, which Dart reads as a canceled `FilePickResult` — never an exception. But when the user demonstrably picked items and *every* copy into app storage fails, resolving an empty result would lie: Dart would interpret it as a dismissal. So `group.notify` filters the descriptors, and if the delivered set is empty despite a non-empty pick, it resolves a `FlutterError(code: "copy_failed")` instead. Cancellation-as-the-value is scoped strictly to dismissal; lost copies fail loudly.

| Native outcome | Wire result | Dart interpretation |
| --- | --- | --- |
| Picker dismissed (`results` empty) | `nil` | `FilePickResult.canceled` |
| Items picked, ≥1 copy succeeds | descriptor list | `FilePickResult` with files |
| Items picked, all copies fail | `FlutterError("copy_failed")` | surfaced error, not cancellation |

Sources: [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L273-L277), [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L315-L331), [spec.md](specs/002-media-source-pick/spec.md#L47-L53)

## Where to Go Next

The photo source is one branch of a single routing authority — read the full resolution table, the degrade-to-document rules, and the `photoLibraryExtensions` set in [PickerSourceRouter: The Single Routing Authority](20-pickersourcerouter-the-single-routing-authority). To see how the advisory-vs-exact extension behavior differs between the two sources, continue to [Extension Filter Parity Between Document and Photo Sources](22-extension-filter-parity-between-document-and-photo-sources). For the sibling native flows — the document picker, export, and directory modes that share this plugin's `pendingResult` machinery — see [iOS Document Picker, Export, and Directory Flows](24-ios-document-picker-export-and-directory-flows). And for how a HEIC descriptor becomes a full `PickedFile` in tests, see [Test Strategy Across the Federated Members](26-test-strategy-across-the-federated-members).