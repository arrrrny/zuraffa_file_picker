Every call to `pickFiles` opens a dialog, and the single most important decision you make is **what the user is allowed to see**. That decision is expressed with just two fields on `FilePickOptions`: a `type` drawn from the `FileType` enum, and an optional `allowedExtensions` list of strings. This page explains what each of the six filter types means, when and how to supply an extension list, the one rule that turns a wiring mistake into an immediate error instead of a silently unfiltered dialog, and how your choice is translated into a real filter on iOS, Android, and macOS. By the end you will be able to pick the right combination for any flow — from "any file at all" to "only a PDF" — and predict exactly how each platform will honor it.

Sources: [file_pick_options.dart](packages/zuraffa_file_picker/lib/src/domain/entities/file_pick_options/file_pick_options.dart#L4-L22), [file_type.dart](packages/zuraffa_file_picker/lib/src/domain/entities/enums/file_type.dart#L1-L22)

## The Two Knobs: `type` and `allowedExtensions`

A filter is the combination of a **coarse category** and an optional **fine-grained list**. The category is the `type` field, one of six `FileType` values, and it defaults to `FileType.any` so a bare `FilePickOptions()` never surprises you by hiding files. The fine-grained list is `allowedExtensions`, which defaults to the empty list `const []` and only becomes meaningful when the type is `FileType.custom`. Keeping these as two separate fields is deliberate: the category drives the broad native filter (images, videos, everything), while the extension list narrows a custom request to exact formats.

The table below is the complete vocabulary you can choose from. The "Native effect" column previews how each type is actually enforced by the platform code, which the later sections unpack in detail.

| `FileType` value | Meaning | Requires `allowedExtensions`? | Native effect (summary) |
| --- | --- | --- | --- |
| `any` | No filter — every file is selectable | No | iOS/macOS `[.item]`, Android `*/*` |
| `media` | Images, video, and audio together | No | iOS/macOS audiovisual surface, Android `*/*` + extra MIMEs |
| `image` | Images only | No | `image/*` / `[.image]` |
| `video` | Video only | No | `video/*` / `[.movie, .video]` |
| `audio` | Audio only | No | `audio/*` / `[.audio]` |
| `custom` | Exactly the extensions you list | **Yes** | Extensions mapped to UTTypes / MIME types |

Sources: [file_type.dart](packages/zuraffa_file_picker/lib/src/domain/entities/enums/file_type.dart#L2-L22), [file_pick_options.dart](packages/zuraffa_file_picker/lib/src/domain/entities/file_pick_options/file_pick_options.dart#L6-L22)

## The `custom` Rule: Fail Fast on an Empty List

The one hard rule in the whole filter system is this: **if you set `type: FileType.custom`, you must also provide a non-empty `allowedExtensions`.** An empty custom filter is not a valid "show everything" request — that is what `FileType.any` is for — so the service refuses it before any dialog opens. This is a deliberate design choice: a typo in your own picker wiring should surface immediately as a typed error, not open an unfiltered dialog that quietly lets the user pick the wrong kind of file.

The check lives in `FilePickerService.pickFiles`, which throws a `ZuraffaPlatformException` with the stable code `missing_allowed_extensions` when the type is `custom` and the list is empty. Because the code is a typed, documented string, you can assert on it in tests and branch on it at runtime rather than parsing a message.

```dart
// WRONG — throws ZuraffaPlatformException('missing_allowed_extensions')
await picker.pickFiles(const FilePickOptions(type: FileType.custom));

// RIGHT — a custom filter with at least one extension
await picker.pickFiles(
  const FilePickOptions(type: FileType.custom, allowedExtensions: ['pdf']),
);
```

The behavior is pinned by tests: a custom type with no extensions throws the typed error, and a custom type with `['pdf']` passes straight through to the port untouched.

Sources: [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L26-L43), [file_picker_test.dart](packages/zuraffa_file_picker/test/file_picker_test.dart#L161-L185)

## Formatting Your Extension List

Extensions are plain strings **without the leading dot**, conventionally lowercase — `['pdf', 'png']`, not `['.pdf', '.PNG']`. The doc comment on the field spells this out, and every native mapping lowercases the string before matching, so the case-insensitive comparison is forgiving even though the convention is lowercase. The example app models this exactly: it offers a fixed set `['pdf', 'png', 'txt', 'csv', 'zip']` and renders each as a selectable chip labeled with a dot prefix for readability, while storing the bare extension in the set.

| Do | Don't |
| --- | --- |
| `allowedExtensions: ['pdf', 'png']` | `allowedExtensions: ['.pdf', '.png']` |
| lowercase, e.g. `['jpeg', 'heic']` | mixed case, e.g. `['JPEG', 'Heic']` (works, but non-standard) |
| non-empty whenever `type == FileType.custom` | empty list with `FileType.custom` (throws) |

Sources: [file_pick_options.dart](packages/zuraffa_file_picker/lib/src/domain/entities/file_pick_options/file_pick_options.dart#L18-L22), [pick_files_card.dart](packages/zuraffa_file_picker/example/lib/src/pick_files_card.dart#L25-L45)

## How Your Filter Reaches the Operating System

Your `type` and `allowedExtensions` do not talk to the OS directly. They travel as data across a method channel to the native side, which turns them into a real platform filter. The journey has three stages, and understanding it explains why the same request can behave slightly differently depending on which native picker ends up serving it.

```mermaid
flowchart TD
    A["FilePickOptions<br/>type + allowedExtensions"] --> B{"PickerSourceRouter.resolve<br/>type + host"}
    B -->|"media / image / video on iOS"| C["photoLibrary<br/>(PHPicker)"]
    B -->|"everything else"| D["document<br/>(system document picker)"]
    C --> E["Filter by KIND<br/>extensions are advisory"]
    D --> F["Filter by EXTENSION<br/>extensions honored exactly"]
    E --> G["Picked files"]
    F --> G
```

The routing step is the key insight for beginners: on iOS, the types `media`, `image`, and `video` are served by the **photo library**, while `any`, `audio`, `custom`, and any explicit `document` request go to the **document picker**. This decision is made once, in Dart, by `PickerSourceRouter.resolve`, and the resolved source travels on the wire so the native code never re-derives the rule — it only switches on an explicit `document` or `photoLibrary` value.

Sources: [picker_source_router.dart](packages/zuraffa_file_picker/lib/src/domain/picker_source_router.dart#L60-L98), [method_channel_file_picker_adapter.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_file_picker_adapter.dart#L35-L52)

### The Native Translation Table

Once the request reaches native code, each platform maps the `type` string onto its own filter primitive — `UTType` on iOS and macOS, MIME types on Android. The `custom` case is where your extension list is finally consumed: each extension is converted to a native content type (or MIME type), and if the list somehow arrives empty the native side falls back to a permissive default rather than crashing.

| `type` | iOS / macOS `contentTypes(for:)` | Android `mimeFilterFor(type:)` |
| --- | --- | --- |
| `image` | `[.image]` | `image/*` |
| `video` | `[.movie, .video]` | `video/*` |
| `audio` | `[.audio]` | `audio/*` |
| `media` | `[.audiovisualContent, .image]` | `*/*` + extras `image/*`, `video/*`, `audio/*` |
| `custom` | each extension → `UTType(filenameExtension:)`, else `[.data]` | each extension → MIME via `MimeTypeMap`, else `*/*` |
| `any` / default | `[.item]` | `*/*` |

Sources: [SwiftZuraffaFilePickerPlugin.swift (iOS)](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L392-L411), [ZuraffaFilePickerPlugin.kt (Android)](packages/zuraffa_file_picker_android/android/src/main/kotlin/com/zuraffa/file_picker/ZuraffaFilePickerPlugin.kt#L167-L182), [SwiftZuraffaFilePickerPlugin.swift (macOS)](packages/zuraffa_file_picker_macos/macos/Classes/SwiftZuraffaFilePickerPlugin.swift#L132-L148)

## The Photo Library Caveat: Extensions Are Advisory There

There is one asymmetry every beginner should internalize: **the document picker honors your `allowedExtensions` exactly, but the iOS photo library does not.** The photo library (PHPicker) filters by *kind* — images, videos, live photos — and serves everything of that kind the library holds, HEIC included. Your extension list is treated as advisory in that path, mirroring how the popular `file_picker` package's `FileType.media` behaves.

This is why `custom`, `any`, and `audio` always route to the document picker on iOS: the photo library cannot serve standalone audio or arbitrary documents, so sending those requests there would open an unfiltered or wrong surface. The router even exposes helpers — `isPhotoLibraryExtension` and `supportsPhotoLibraryExtensions` — so you can check whether a given extension list is fully producible by a photo pick (for example, `['jpg', 'jpeg', 'png', 'heic']` is, while `['pdf']` is not).

| Source that serves the request | `allowedExtensions` behavior |
| --- | --- |
| Document picker (`document`) | Honored exactly — only matching files appear |
| Photo library (`photoLibrary`, iOS only) | Advisory — filters by kind, extensions ignored |

Sources: [SwiftZuraffaFilePickerPlugin.swift (iOS photo)](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L126-L158), [picker_source_router.dart](packages/zuraffa_file_picker/lib/src/domain/picker_source_router.dart#L29-L58), [media_source_test.dart](packages/zuraffa_file_picker/test/media_source_test.dart#L105-L131)

## Putting It Together: A Worked Example

Suppose you are building an invoice-upload flow and want the user to pick a single image, accepting the formats an iPhone camera actually produces. You would choose `FileType.image` (or `FileType.media` if you also want videos) and, because that resolves to the photo library on iOS, the extensions you list are honored as a producible-set check rather than a hard filter. If instead you need *only* PDF documents, you choose `FileType.custom` with `allowedExtensions: ['pdf']`, which routes to the document picker and is enforced exactly.

```dart
// Images from the photo library on iOS (extensions advisory there).
final images = await picker.pickFiles(
  const FilePickOptions(type: FileType.image, multiple: true),
);

// Exactly PDFs, enforced by the document picker everywhere.
final pdfs = await picker.pickFiles(
  const FilePickOptions(type: FileType.custom, allowedExtensions: ['pdf']),
);
```

The mental model to carry forward: **pick the broadest `type` that fits, add `allowedExtensions` only for `custom`, and remember that the photo-library path filters by kind rather than by your list.**

Sources: [README.md](packages/zuraffa_file_picker/README.md#L13-L24), [file_pick_options.dart](packages/zuraffa_file_picker/lib/src/domain/entities/file_pick_options/file_pick_options.dart#L30-L36)

## Where to Go Next

Now that you can choose a filter and an extension list, continue building your day-one mental model:

- [The Three Picker Operations and Their Typed Option Objects](3-the-three-picker-operations-and-their-typed-option-objects) — see how `type` and `allowedExtensions` sit alongside `multiple` and `initialDirectory` in the full options object.
- [Cancellation Is a Value: Empty Results and Null Paths](4-cancellation-is-a-value-empty-results-and-null-paths) — learn what comes back when the user dismisses the dialog you just filtered.
- [Extension Filter Parity Between Document and Photo Sources](22-extension-filter-parity-between-document-and-photo-sources) — a deeper look at why the two sources treat your extension list differently.

For the complete reference of every option field, see [The FilePickerPort Contract and FilePickerService Facade](14-the-filepickerport-contract-and-filepickerservice-facade).