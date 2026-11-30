The iOS federated member reduces three user-facing operations — **pick files**, **save a file**, and **pick a directory** — onto a single native type, `UIDocumentPickerViewController`, driven through one shared `FlutterMethodChannel`. This page dissects that native surface: how the Swift plugin dispatches an incoming method call to the correct document-picker mode, how each mode configures the system picker, how the shared presentation machinery anchors the modal on the right view controller, and how the `UIDocumentPickerDelegate` turns the system's URL callbacks back into the typed descriptors the Dart side expects. The companion photo-library source (`PHPickerViewController`) is covered separately in [The iOS Photo Library Source and App-Readable File Copies](21-the-ios-photo-library-source-and-app-readable-file-copies); here it appears only where the document flow hands off to it. The wire vocabulary and the Dart-side adapter that feed this native code are documented in [Wire Vocabulary, MethodChannel Contract, and Safe Fallbacks](18-wire-vocabulary-methodchannel-contract-and-safe-fallbacks).

## One Plugin, Three Picker Modes

The plugin is a single `NSObject` conforming to `FlutterPlugin`, `UIDocumentPickerDelegate`, and `PHPickerViewControllerDelegate`, and it models the three operations as a private `PickerMode` enum — `pickFiles`, `saveFile`, and `pickDirectory` — with a parallel `PickerSource` enum (`document` / `photoLibrary`) that only the file-pick path consults. Every incoming call is funneled through `handle(_:result:)`, which first enforces a **single-operation guard**: if a `pendingResult` is already stored, a second concurrent call is rejected with a `FlutterError` code `already_active` rather than being allowed to clobber the in-flight picker's callback. This is the native expression of the "one modal at a time" reality of `UIDocumentPickerViewController`, and it protects the single stored `pendingResult` slot that the delegate later drains.

```mermaid
flowchart TD
    A["handle(call, result)"] --> B{"pendingResult != nil?"}
    B -- yes --> C["FlutterError: already_active"]
    B -- no --> D{"call.method"}
    D -- "pickFiles" --> E["pendingMode = .pickFiles<br/>presentFiles(...)"]
    D -- "saveFile" --> F["pendingMode = .saveFile<br/>presentSave(...)"]
    D -- "pickDirectory" --> G["pendingMode = .pickDirectory<br/>presentDirectory(...)"]
    D -- default --> H["FlutterMethodNotImplemented"]
    E --> I["UIDocumentPickerViewController"]
    F --> I
    G --> I
```

The `pendingMode` is set *before* presentation so that when the system later calls back into the delegate, the plugin already knows which result shape to build — a descriptor array for a file pick, or a single path string for save and directory. The `arguments(_:)` helper defensively coerces the incoming `call.arguments` to a `[String: Any]`, defaulting to an empty dictionary so a malformed call degrades to defaults rather than crashing.

Sources: [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L27-L100)

## The Document Pick Flow and Content-Type Mapping

`presentFiles` reads `type`, `allowedExtensions`, `multiple`, and `source` off the arguments and switches on the resolved source. For the `document` branch it constructs a `UIDocumentPickerViewController(forOpeningContentTypes:asCopy:)` with the content types produced by `contentTypes(for:extensions:)`, sets `allowsMultipleSelection` from the `multiple` flag, and — when an `initialDirectory` was supplied — seeds `picker.directoryURL` so the browser opens at the caller's chosen location. The critical argument is **`asCopy: true`**: the system copies the selected documents into the app's `tmp`, which is what guarantees every returned descriptor carries a real, readable filesystem path rather than a security-scoped URL that is only valid inside the callback.

The `contentTypes` helper is the native half of the extension-filter contract, translating the wire `type` string into `UTType` values. The mapping is deliberately total, with a `.data` / `.item` fallback so no request ever produces an empty content-type list that would present an unfilterable picker.

| Wire `type` | Returned `UTType`(s) | Notes |
| ----------- | ------------------- | ----- |
| `image` | `.image` | Single still-image surface |
| `video` | `.movie`, `.video` | Both movie and video conformers |
| `audio` | `.audio` | Audio-only surface |
| `media` | `.audiovisualContent`, `.image` | Only reached with an explicit `document` source |
| `custom` | mapped from `allowedExtensions` via `UTType(filenameExtension:)`, else `.data` | The PDF-invoice shape (`custom` + `['pdf']`) |
| any other / `any` | `.item` | The unfiltered catch-all |

For the `custom` case, each extension is lowercased and mapped through `UTType(filenameExtension:)`; if none resolve, the code falls back to `.data`. This is where the document source honors `allowedExtensions` **exactly**, in contrast to the photo source which filters by kind — a parity distinction explored in [Extension Filter Parity Between Document and Photo Sources](22-extension-filter-parity-between-document-and-photo-sources). The routing decision that lands a request in this `document` branch at all is made in Dart by `PickerSourceRouter.resolve`, which the adapter sends as the explicit `source` key; the Swift side defaults an absent key to `.document` and only logs an unrecognized value rather than silently re-routing.

Sources: [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L104-L158) · [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L392-L411) · [picker_source_router.dart](packages/zuraffa_file_picker/lib/src/domain/picker_source_router.dart#L60-L84)

## The Export (Save File) Flow

The save flow is the one place where the native side must *manufacture* a file before the picker can open, because `UIDocumentPickerViewController(forExporting:)` requires existing URLs to export. `presentSave` reads `fileName` (defaulting to `"document"`) and an optional `bytes` payload (`FlutterStandardTypedData`), then **stages** the content into the app's temporary directory under that file name. If `bytes` are present they are written; if absent and no file already exists at the staged path, an empty `Data()` is written so the export target is always a real file. Any staging failure short-circuits with a `FlutterError` code `staging_failed` carrying the underlying `localizedDescription`, so the caller learns the export never opened rather than seeing a silent dismissal.

```mermaid
sequenceDiagram
    participant Dart
    participant Swift as Swift Plugin
    participant TMP as tmp/ (staging)
    participant Sys as UIDocumentPicker (export)
    participant User

    Dart->>Swift: saveFile {fileName, bytes?, initialDirectory?}
    Swift->>TMP: write bytes (or empty Data) to staged file
    alt staging throws
        Swift-->>Dart: FlutterError(staging_failed)
    else staged ok
        Swift->>Sys: UIDocumentPickerViewController(forExporting:[staged], asCopy:false)
        Swift->>Sys: present on topmost VC (main queue)
        User->>Sys: choose destination / cancel
        Sys-->>Swift: didPickDocumentsAt [destinationURL] OR wasCancelled
        Swift-->>Dart: destination path  OR  nil
    end
```

Two configuration details distinguish export from picking. First, the initializer is `forExporting: [staged]` with **`asCopy: false`** — the system moves/copies the staged file to the user-chosen destination rather than importing a copy into the app, so the returned URL is the *destination* the user selected. Second, the export picker's accepted types are fixed by the `forExporting` initializer itself; the changelog records that a redundant `allowedContentTypes` assignment was removed because the export surface does not take a separate content-type list. When the delegate fires, the `.saveFile` branch returns `urls.first?.path` — a single `String?` — which the Dart adapter surfaces directly as the saved path, or `null` on dismissal.

Sources: [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L162-L186) · [CHANGELOG.md](packages/zuraffa_file_picker_ios/CHANGELOG.md#L43-L50)

## The Directory Flow

`presentDirectory` is the simplest of the three: it opens a `UIDocumentPickerViewController(forOpeningContentTypes: [.folder], asCopy: false)`. The `.folder` content type restricts the browser to directories, and `asCopy: false` is essential here — a directory pick must return a *reference* to the chosen folder, not a copy of its contents. As with the other flows, an `initialDirectory` seeds `picker.directoryURL`. On completion the `.pickDirectory` branch of the delegate returns the single selected folder's `path` as a `String?`, and a dismissal resolves `nil`. Because the result is a folder reference rather than an imported copy, the caller receives a path it can enumerate in place, subject to the usual sandbox scope of a user-selected directory.

Sources: [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L190-L199) · [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L252-L256)

## Shared Presentation Machinery

All three document-picker flows converge on the private `present(_:_:)` helper, which centralizes four concerns that would otherwise be duplicated. It assigns `self` as the picker's delegate, dispatches onto the **main queue** (UIKit presentation must run on the main thread), resolves the **topmost** view controller, sets the popover anchor for iPad, stores the `FlutterResult` in `pendingResult`, and calls `root.present(picker, animated: true)`. If no view hierarchy is available it fails with a `FlutterError` code `no_view_controller` instead of hanging.

`topmostViewController()` walks the connected `UIWindowScene`s to find the key window's `rootViewController`, then descends the `presentedViewController` chain to reach whatever modal is currently on screen — so the picker is presented over the correct controller even when the app already has a modal up. The iPad anchor (`popoverPresentationController?.sourceView = root.view`) is required because on iPad a document picker presents as a popover that must be anchored to a view; without it the presentation would have no placement.

```mermaid
flowchart LR
    A["present(picker, result)"] --> B["delegate = self"]
    B --> C["DispatchQueue.main.async"]
    C --> D{"topmostViewController()"}
    D -- nil --> E["FlutterError: no_view_controller"]
    D -- vc --> F["popover.sourceView = root.view<br/>(iPad anchor)"]
    F --> G["pendingResult = result"]
    G --> H["root.present(picker, animated:true)"]
```

Sources: [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L203-L231)

## The Delegate: URLs Back to Descriptors

The `UIDocumentPickerDelegate` is where the three flows diverge one final time. `documentPicker(_:didPickDocumentsAt:)` first drains and clears `pendingResult` (so a late double-callback cannot resolve twice), then switches on `pendingMode` to shape the payload. For `.pickFiles` it maps every URL into a descriptor dictionary carrying `path`, `name` (`lastPathComponent`), `size` (via `fileSize(at:)`, defaulting to `0`), and a `mimeType` derived first from `UTType(filenameExtension:)` and, failing that, from the URL's `.contentTypeKey` resource value. For `.saveFile` and `.pickDirectory` it returns the first URL's `path` as a bare string. `documentPickerWasCancelled` clears the slot and resolves `nil` — the native embodiment of **cancellation as a value**, never an exception.

| Mode | Success result | Cancellation | MIME derivation |
| ---- | -------------- | ------------ | --------------- |
| `pickFiles` | `List<Map>` of `{path, name, size, mimeType}` | `nil` → empty `FilePickResult` | `UTType(filenameExtension:)` → `.contentTypeKey` fallback |
| `saveFile` | `String?` destination path | `nil` | not applicable |
| `pickDirectory` | `String?` folder path | `nil` | not applicable |

The descriptor keys (`path`, `name`, `size`, `mimeType`) are the exact wire vocabulary the Dart adapter reads back through `_toPickedFile`, and a missing or malformed field degrades to a safe default (empty string / `0` / `null`) rather than throwing — the native and Dart halves agree on a forgiving boundary. This is the same descriptor contract the photo-library delegate fulfills, and the bridging of both onto typed `PickedFile` entities is detailed in [Bridging Native Descriptor Maps onto Typed Entities](19-bridging-native-descriptor-maps-onto-typed-entities).

Sources: [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L233-L263) · [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L413-L416) · [method_channel_file_picker_adapter.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_file_picker_adapter.dart#L59-L77)

## The Dart-to-Native Contract for These Flows

The three flows are marshalled by `MethodChannelZuraffaFilePicker`, the client half of the shared channel `zuraffa_file_picker`. `saveFile` and `pickDirectory` return `String?` directly; `pickFiles` returns a `List<Map>?` that is `null` on dismissal. The adapter (`MethodChannelFilePickerAdapter`) builds the argument maps and translates results, and the iOS package pins the adapter's `host` to `PickerHost.ios` at registration so media routing resolves to the photo library regardless of the test host's ambient platform.

| Method | Request keys | Success payload | Dismissed |
| ------ | ------------ | --------------- | --------- |
| `pickFiles` | `type`, `allowedExtensions`, `multiple`, `source`, `initialDirectory?` | `List<Map>` of descriptors | `null` → `FilePickResult.canceled` |
| `saveFile` | `fileName?`, `initialDirectory?`, `bytes?` | `String?` saved path | `null` |
| `pickDirectory` | `initialDirectory` (bare string) | `String?` folder path | `null` |

Note the asymmetry the native side must honor: `pickDirectory` receives its `initialDirectory` as a **bare string argument**, not a keyed map, whereas `saveFile` and `pickFiles` receive a dictionary. The Swift `presentDirectory` reads `initialDirectory` from a map, which is reconciled by the adapter passing the string through `platform.pickDirectory(initialDirectory)` — the wire shape is defined end to end in [Wire Vocabulary, MethodChannel Contract, and Safe Fallbacks](18-wire-vocabulary-methodchannel-contract-and-safe-fallbacks).

Sources: [method_channel_zuraffa_file_picker.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_zuraffa_file_picker.dart#L14-L37) · [method_channel_file_picker_adapter.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_file_picker_adapter.dart#L35-L69) · [zuraffa_file_picker_ios.dart](packages/zuraffa_file_picker_ios/lib/zuraffa_file_picker_ios.dart#L8-L20)

## Platform Requirements and Registration

The iOS pod declares `s.platform = :ios, '14.0'` and `s.swift_version = '5.9'`, reflecting the two API floors the code depends on: `UniformTypeIdentifiers` (the `UTType` content-type mapping) and `PHPickerViewController` (the photo source). No permission strings are required — the document picker grants access to the selected files, and the photo source runs out-of-process. Registration is a single static call: `ZuraffaFilePickerIOS.registerWith()` binds the `MethodChannelZuraffaFilePicker` as the platform instance and pins the `MethodChannelFilePickerAdapter(host: PickerHost.ios)` as the default `FilePickerPort`, which the registration test verifies for both the platform binding and the port wiring. The end-to-end setup is covered in [iOS Onboarding: iOS 14+ With No Permission Strings](7-ios-onboarding-ios-14-with-no-permission-strings) and the DI seam in [Dependency Injection and the Platform Port Factory Seam](12-dependency-injection-and-the-platform-port-factory-seam).

Sources: [zuraffa_file_picker_ios.podspec](packages/zuraffa_file_picker_ios/ios/zuraffa_file_picker_ios.podspec#L4-L17) · [registration_test.dart](packages/zuraffa_file_picker_ios/test/registration_test.dart#L38-L72) · [README.md](packages/zuraffa_file_picker_ios/README.md#L33-L36)

## Where to Go Next

Having traced how the document picker, export, and directory flows share one native type and one delegate, continue with the sibling native surfaces and the cross-cutting contracts: [The iOS Photo Library Source and App-Readable File Copies](21-the-ios-photo-library-source-and-app-readable-file-copies) for the `PHPickerViewController` branch that the file-pick path hands off to; [macOS Non-Modal Open and Save Panels](25-macos-non-modal-open-and-save-panels) for how the desktop member solves the same three operations with `NSOpenPanel` / `NSSavePanel`; and [Bridging Native Descriptor Maps onto Typed Entities](19-bridging-native-descriptor-maps-onto-typed-entities) for how these descriptor dictionaries become `PickedFile` values on the Dart side.