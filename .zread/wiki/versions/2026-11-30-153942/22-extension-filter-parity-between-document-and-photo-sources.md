`allowedExtensions` does not mean the same thing on both iOS picker sources, and the package says so out loud rather than papering over it. The **document source treats the list as a hard constraint** (for `FileType.custom`), while the **photo source treats it as advisory** and filters by media *kind* instead. This page documents exactly where that asymmetry is introduced, why it is deliberate (`file_picker` parity), what mechanism keeps the two sources *behaviorally* aligned for the invoice flow that motivated the split, and which guarantees you may and may not rely on when you pass an extension list.

Sources: [file_pick_options.dart](packages/zuraffa_file_picker/lib/src/domain/entities/file_pick_options/file_pick_options.dart#L18-L22), [spec.md](specs/002-media-source-pick/spec.md#L34-L39)

## The Asymmetry, Stated Precisely

Parity here is **not** "both sources filter identically" — it is "both sources honor the caller's intent, expressed in the vocabulary each source actually supports." The contract is declared at the option object: extensions are "honored exactly by the document source" and "advisory" on the photo source, explicitly compared to `file_picker`'s `FileType.media` semantics. The router repeats the same statement at the point where it publishes the extension allowlist, so the caveat is discoverable from either entry point.

| Dimension | Document source (`UIDocumentPickerViewController`) | Photo source (`PHPickerViewController`) |
| --- | --- | --- |
| Extension list role | Hard filter, but **only** for `FileType.custom` | Advisory — never read natively |
| Primary filter mechanism | `UTType` list from `contentTypes(for:extensions:)` | `PHPickerFilter` by kind (`.images` / `.videos` / `.any(of:)`) |
| Can return an extension outside the list | No, for `custom` | **Yes** — e.g. `gif`, `webp`, `dng` when you asked for `['jpg','heic']` |
| HEIC | Only if `heic` maps to a `UTType` | Always, as the original file representation |
| Unmapped/unknown extension | Falls back to `[.data]` when the whole list maps to nothing | Not applicable — extensions are not consulted |
| Non-`custom` types (`image`/`video`/`media`/`audio`/`any`) | Extensions ignored; kind UTIs used instead | Extensions ignored; kind filter used |

Sources: [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L104-L124), [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L392-L411), [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L152-L158)

## Where the Filter Decision Actually Happens

The routing decision is made once in Dart and travels as an explicit `source` wire key; the Swift side only switches on that value and defaults to `document` for a missing or unrecognized key. Extension handling therefore forks *after* the source is chosen, and the two branches never see each other's inputs.

```mermaid
flowchart TD
    A["FilePickOptions(type, allowedExtensions, source)"] --> B{"FilePickerService: type == custom<br/>and extensions empty?"}
    B -- yes --> C["throw missing_allowed_extensions"]
    B -- no --> D["MethodChannelFilePickerAdapter.pickFiles"]
    D --> E["PickerSourceRouter.resolve(type, requested, host)"]
    E --> F["wire: {type, allowedExtensions, source}"]
    F --> G{"source == photoLibrary?"}
    G -- no --> H["contentTypes(for: type, extensions:)"]
    H --> I{"type == custom?"}
    I -- yes --> J["UTType(filenameExtension:) per extension<br/>fallback .data"]
    I -- no --> K["kind UTIs: .image / .movie / .audio / .item"]
    G -- yes --> L["photoLibraryFilter(for: type)<br/>extensions never read"]
    J --> M["UIDocumentPickerViewController"]
    K --> M
    L --> N["PHPickerViewController"]
```

Note the shape of the graph: `allowedExtensions` is consumed in exactly one branch, and the fail-fast guard fires *before* routing, so an empty `custom` list never reaches either native surface.

Sources: [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L28-L42), [method_channel_file_picker_adapter.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_file_picker_adapter.dart#L36-L52), [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L37-L54)

## The Document Source: Exact Mapping, Scoped to `custom`

The Swift `contentTypes(for:extensions:)` helper is the single place extensions become a native filter, and it is a `switch` on the type string where only the `custom` case reads the list. Each extension is lowercased and resolved through `UTType(filenameExtension:)`; if *nothing* in the list resolves, the helper returns `[.data]` rather than an empty (unfiltered) set — a deliberate fail-closed default. For `image`, `video`, `audio`, `media` and the default case, the extension array is simply not referenced, which is why "honored exactly" must be read as scoped to `custom` and not as a blanket property of the document source.

This scoping is what makes the two invoice shapes coexist: `custom` + `['pdf']` becomes `UTType(filenameExtension: 'pdf')` and nothing else is selectable, while `media` + `['jpg','jpeg','png','heic']` on an explicit `document` request degrades to `[.audiovisualContent, .image]` — the extension list is present on the wire but inert.

Sources: [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L392-L411), [file_type.dart](packages/zuraffa_file_picker/lib/src/domain/entities/enums/file_type.dart#L18-L21)

## The Photo Source: Kind Filters and Advisory Extensions

`presentPhotoLibrary` builds a `PHPickerConfiguration` and sets `filter` from `photoLibraryFilter(for:)`, a three-case switch over the type string: `video` → `.videos`, `media` → `.any(of: [.images, .videos, .livePhotos])`, everything else → `.images`. The `extensions` array parsed in `presentFiles` is not passed into this function at all. The code documents this as intentional parity with `file_picker`, and the router's own doc comment states the photo source "filters by *kind* (images / videos) and ignores extensions."

The practical consequence for advanced callers is a **widening** of the result set, not a narrowing: a `media` pick can return `gif`, `webp`, `dng` or `tiff` files that never appeared in your list. Any downstream validation that assumes "returned extension ∈ `allowedExtensions`" is unsound on the photo source and must be re-checked in Dart after the pick resolves.

Sources: [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L126-L158), [picker_source_router.dart](packages/zuraffa_file_picker/lib/src/domain/picker_source_router.dart#L30-L36)

## `photoLibraryExtensions`: A Declared Contract, Not an Enforcement Point

The router publishes a `static const` set of thirteen extensions — `jpg`, `jpeg`, `png`, `heic`, `heif`, `gif`, `webp`, `tiff`, `bmp`, `dng`, `mov`, `mp4`, `m4v` — described as "the extensions a photo-library pick can return," with `heic` pinned explicitly because the invoice flow depends on it. Two predicates wrap the set: `isPhotoLibraryExtension` (case-insensitive via `toLowerCase()`) and `supportsPhotoLibraryExtensions` (universal quantification over an iterable).

The critical architectural point is that **neither predicate appears in the pick path**. The set is documentation encoded as data plus a caller-facing query API; it is exercised only by tests. Nothing in `FilePickerService`, the MethodChannel adapter, or the Swift plugin consults it to reject or rewrite a request. Treating it as a validation gate you can rely on implicitly would be a misread — if you need rejection semantics, you must call `supportsPhotoLibraryExtensions` yourself and branch.

One precision note worth flagging: the doc comment describes the argument as "case-insensitive, without the dot," but the implementation only lowercases — `isPhotoLibraryExtension('.heic')` returns `false`. Strip the dot before calling.

Sources: [picker_source_router.dart](packages/zuraffa_file_picker/lib/src/domain/picker_source_router.dart#L37-L97), [media_source_test.dart](packages/zuraffa_file_picker/test/media_source_test.dart#L105-L135)

## Output-Side Parity: The Extension Survives the Copy

Because the photo source cannot constrain *input* by extension, parity is instead enforced on **output** — and this is the part that makes the two sources interchangeable for consumers. The document delegate derives `mimeType` from `UTType(filenameExtension: url.pathExtension)`, and the photo delegate does the same over the copied temp file. For that to work, the copy must preserve a real extension, so `copyIntoPickerTemp` builds the name as `UUID + suggestedName + "." + pathExtension`, falling back to `dat` only when the representation has no extension. The comment states the intent directly: the extension "keeps the MIME type derivable."

The photo branch additionally prefers the item's **native** representation — the original HEIC rather than a transcoded `public.jpeg` — by scanning `registeredTypeIdentifiers` for the first identifier conforming to `.image` or `.movie`. That is what makes `size` the real byte size and `mimeType` resolve to `image/heic`, matching what the document source would have produced for the same underlying file.

```mermaid
flowchart LR
    subgraph Document["Document source"]
        D1["selected URL"] --> D2["descriptor: path, name,<br/>size, UTType(pathExtension)"]
    end
    subgraph Photo["Photo source"]
        P1["PHPickerResult"] --> P2["pickableTypeIdentifier:<br/>first .image / .movie conformance"]
        P2 --> P3["loadFileRepresentation"]
        P3 --> P4["copyIntoPickerTemp:<br/>UUID_name.ext, .dat fallback"]
        P4 --> P5["descriptor: path, name,<br/>size, UTType(pathExtension)"]
    end
    D2 --> R["PickedFile(path, name, size, mimeType)"]
    P5 --> R
```

Sources: [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L233-L251), [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L334-L388), [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L304-L309)

## Consequences for Callers

| If you need… | Do this | Why |
| --- | --- | --- |
| Only `pdf` selectable | `FileType.custom` + `allowedExtensions: ['pdf']`, leave `source` at `auto` | `custom` routes to document, where the list is a hard `UTType` filter |
| Photos including HEIC, whole library | `FileType.media` + `['jpg','jpeg','png','heic']`, `source: auto` | Resolves to `photoLibrary` on iOS; extensions advisory but HEIC guaranteed by kind filtering |
| Hard guarantee that no `gif`/`webp` arrives | Re-validate `pickedFile.name` in Dart after the pick | The photo source cannot filter by extension |
| Photos via the document surface | `source: PickerSource.document` with `FileType.media` | Explicit `document` always wins; extensions become inert and kind UTIs apply |
| Extension-set pre-flight check | Call `PickerSourceRouter.supportsPhotoLibraryExtensions(list)` yourself | The set is not consulted anywhere in the pick path |

Sources: [picker_source_router.dart](packages/zuraffa_file_picker/lib/src/domain/picker_source_router.dart#L60-L97), [picker_source.dart](packages/zuraffa_file_picker/lib/src/domain/entities/enums/picker_source.dart#L13-L20)

## Verification Surface

Parity is pinned at three levels without a device. The pure-Dart suite asserts the extension-coverage contract (`heic` producible, `pdf` not, case-insensitivity) and the full router table including the "explicit `photoLibrary` degrades to document" rows. The platform-interface suite asserts that both invoice shapes serialize the *same* `allowedExtensions` list onto the wire while differing only in the resolved `source` key — the wire is source-agnostic. The iOS registration suite repeats both shapes over the real channel with the host pinned to `PickerHost.ios`, then converts a HEIC descriptor into a fully populated `PickedFile`. The interactive PHPicker surface itself is verified by `xcrun swiftc -parse` plus a simulator run of the demonstrator.

Sources: [media_source_test.dart](packages/zuraffa_file_picker/test/media_source_test.dart#L23-L135), [media_source_routing_test.dart](packages/zuraffa_file_picker_platform_interface/test/media_source_routing_test.dart#L58-L87), [registration_test.dart](packages/zuraffa_file_picker_ios/test/registration_test.dart#L74-L119), [spec.md](specs/002-media-source-pick/spec.md#L59-L74)

## Where to Go Next

Continue with [The iOS Photo Library Source and App-Readable File Copies](21-the-ios-photo-library-source-and-app-readable-file-copies) for the copy lifecycle and temp-directory pruning, then [iOS Document Picker, Export, and Directory Flows](24-ios-document-picker-export-and-directory-flows) for the document branch in full. For the routing table itself, see [PickerSourceRouter: The Single Routing Authority](20-pickersourcerouter-the-single-routing-authority); for the day-one view of filters, see [Choosing a File Type Filter and Extension List](5-choosing-a-file-type-filter-and-extension-list).