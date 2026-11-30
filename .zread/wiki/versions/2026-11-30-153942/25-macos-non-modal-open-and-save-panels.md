The macOS member of the fleet is the thinnest native implementation in the repository: a single 155-line Swift file that maps three channel methods onto `NSOpenPanel` and `NSSavePanel`, configures them from the wire arguments, and returns plain values — a descriptor array, a path string, or `nil`. This page dissects that file at the level an advanced integrator needs: the non-modal `begin` loop and its main-queue discipline, the panel configuration matrix, the `UTType` filter translation, the descriptor payload shape, the save-path byte write and its single error code, the macOS 11 / sandbox baseline, and the capabilities macOS deliberately omits relative to its sibling platforms.

Sources: [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_macos/macos/Classes/SwiftZuraffaFilePickerPlugin.swift#L1-L35)

## Position in the Call Chain

macOS is a federated end point, not a fork. The Dart side of the member does exactly two things at registration: it installs the MethodChannel platform implementation and it seeds the platform port factory so the composition root resolves a real adapter instead of the scripted in-memory one. Everything else — routing, validation, entity construction — happens above this boundary in shared Dart code, which is why the Swift file contains no business logic whatsoever.

```mermaid
flowchart LR
    A["App code<br/>FilePickerService"] --> B["MethodChannelFilePickerAdapter<br/>(shared Dart)"]
    B --> C["MethodChannelZuraffaFilePicker<br/>channel: zuraffa_file_picker"]
    C --> D["ZuraffaFilePickerPlugin<br/>(Swift, this page)"]
    D --> E["NSOpenPanel / NSSavePanel"]
    D --> F["descriptor maps / path / nil"]
    A -.-> R["PickerSourceRouter.resolve()<br/>host = PickerHost.macos"]
```

Read the diagram left to right: the adapter is the only component that touches `FilePickerWire` keys, and the Swift plugin is the only component that touches AppKit. The plugin's registration surface is declared in the podspec-adjacent pubspec plugin block (`pluginClass: ZuraffaFilePickerPlugin`, `dartPluginClass: ZuraffaFilePickerMacOS`), which is what makes the two halves load together with no manual wiring in the host app.

Sources: [zuraffa_file_picker_macos.dart](packages/zuraffa_file_picker_macos/lib/zuraffa_file_picker_macos.dart#L1-L14), [pubspec.yaml](packages/zuraffa_file_picker_macos/pubspec.yaml#L1-L25), [method_channel_file_picker_adapter.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_file_picker_adapter.dart#L35-L57)

## The Non-Modal Panel Loop

**Non-modality is the load-bearing decision of this implementation.** Every panel is presented with `begin { response in ... }` rather than the blocking `runModal()`, and every presentation is wrapped in `DispatchQueue.main.async`. The first half keeps the Flutter engine responsive while the sheet is up — a modal run loop on macOS would block the platform thread and freeze animation and input routing in the Flutter view. The second half is a correctness requirement, not a nicety: `handle(_:result:)` may be invoked on a platform thread, and AppKit window presentation is main-thread-only.

The completion handler is where the "cancellation is a value" contract is honored natively. Each of the three flows opens with a `guard` on the response: `response == .OK` proceeds, anything else calls `result(nil)` and returns. No `FlutterError` is constructed for a dismissed panel, so the Dart adapter's `descriptors == null` check converts it into `FilePickResult.canceled` without an exception path anywhere in the stack.

```mermaid
flowchart TD
    S["handle(call, result)"] --> Q["DispatchQueue.main.async"]
    Q --> P["configure NSOpenPanel / NSSavePanel"]
    P --> B["panel.begin { response }"]
    B --> G{"response == .OK ?"}
    G -- no --> N["result(nil)"]
    G -- yes --> W{"flow"}
    W -- pickFiles --> D["map panel.urls → descriptor array"]
    W -- saveFile --> X["write bytes → url.path"]
    W -- pickDirectory --> Y["url.path"]
```

Note the asymmetry the guard introduces in `pickFiles`: it tests only `response == .OK` and then maps `panel.urls`, whereas the directory and save flows additionally bind `let url = panel.url`. That is deliberate — multi-select open panels have no single `url`, so the array form is the only correct source there.

Sources: [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_macos/macos/Classes/SwiftZuraffaFilePickerPlugin.swift#L5-L10), [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_macos/macos/Classes/SwiftZuraffaFilePickerPlugin.swift#L23-L35), [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_macos/macos/Classes/SwiftZuraffaFilePickerPlugin.swift#L53-L67), [file_picker_platform_interface.dart](packages/zuraffa_file_picker_platform_interface/lib/src/file_picker_platform_interface.dart#L31-L42)

## Panel Configuration Matrix

The three flows differ only in which flags they set on which panel class. Because the flags are set inside the main-queue block, they are always applied immediately before presentation, and `initialDirectory` is optional in all three — the adapter omits the key entirely when the Dart option is `null`, so the panel falls back to the system's last-visited directory.

| Flow | Panel class | `canChooseFiles` | `canChooseDirectories` | `allowsMultipleSelection` | Content types | Result |
| --- | --- | --- | --- | --- | --- | --- |
| `pickFiles` | `NSOpenPanel` | `true` | `false` | from `multiple` arg | from `type` + `allowedExtensions` | `[[String: Any?]]` or `nil` |
| `saveFile` | `NSSavePanel` | — | — | — | derived from `fileName` extension | path `String` or `nil` |
| `pickDirectory` | `NSOpenPanel` | `false` | `true` | `false` | none set | path `String` or `nil` |

Two details reward attention. `pickDirectory` never assigns `allowedContentTypes`, which is correct — a directory panel has no file filter to apply, and setting one would risk constraining traversal. And the argument defaults are defensive rather than contractual: `type` falls back to `"any"`, `allowedExtensions` to `[]`, `multiple` to `false`, and `fileName` to `"document"`, so a malformed or partial argument map degrades to the widest sensible panel instead of trapping.

Sources: [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_macos/macos/Classes/SwiftZuraffaFilePickerPlugin.swift#L39-L52), [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_macos/macos/Classes/SwiftZuraffaFilePickerPlugin.swift#L73-L86), [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_macos/macos/Classes/SwiftZuraffaFilePickerPlugin.swift#L111-L119), [method_channel_file_picker_adapter.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_file_picker_adapter.dart#L59-L69)

## Type Filters Translated to UniformTypeIdentifiers

macOS 11 is the floor because the filter mechanism is `allowedContentTypes: [UTType]`, from `UniformTypeIdentifiers`. The Dart `FileType` enum crosses the wire as its `name` string and is translated by a single `switch` in `contentTypes(for:extensions:)`. The mapping is not one-to-one: `video` expands to two types and `media` maps to the union of audiovisual content and still images, mirroring the "images, video and audio" semantics the enum documents while relying on `UTType` conformance to cover audio within `.audiovisualContent`.

The `custom` branch is the only one that consults `allowedExtensions`. Each extension is lowercased and resolved through `UTType(filenameExtension:)`, and unknown extensions are dropped by `compactMap`. **The fallback is the subtle part**: if every extension fails to resolve, the branch returns `[.data]` rather than an empty array — an empty `allowedContentTypes` on macOS means "no filter", which would silently widen a caller's intent from "these specific types" to "anything". The default branch returns `[.item]`, the fully permissive base type, for `any` and any unrecognized string.

| Wire `type` | `UTType` returned | Extensions honored |
| --- | --- | --- |
| `image` | `.image` | no |
| `video` | `.movie`, `.video` | no |
| `audio` | `.audio` | no |
| `media` | `.audiovisualContent`, `.image` | no |
| `custom` | resolved extensions, or `[.data]` if none resolve | yes, lowercased |
| `any` / unknown | `.item` | no |

The practical consequence for integrators: on macOS, extension filtering is available *only* through `FileType.custom`. A `FileType.image` request with `allowedExtensions: ['png']` will not narrow the panel to PNG — the extension list is discarded by the `image` branch. This differs from the iOS document picker behavior and is worth pinning in any cross-platform test expectation.

Sources: [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_macos/macos/Classes/SwiftZuraffaFilePickerPlugin.swift#L132-L148), [file_type.dart](packages/zuraffa_file_picker/lib/src/domain/entities/enums/file_type.dart#L1-L20), [file_picker_platform_interface.dart](packages/zuraffa_file_picker_platform_interface/lib/src/file_picker_platform_interface.dart#L12-L19)

## The Descriptor Payload

On a successful open, each URL in `panel.urls` becomes a four-key dictionary. The keys are the shared `FilePickerWire` descriptor keys, and the values are computed natively rather than trusted from the caller: `path` and `name` come from the URL itself, `size` from `FileManager` attributes with a `0` fallback, and `mimeType` from the URL's content type via `resourceValues(forKeys: [.contentTypeKey])`.

The MIME derivation deserves a note because it is a corrected defect. `UTType(url:)` does not exist in the macOS SDK; the 1.0.2 changelog records the fix to `resourceValues`, alongside the `lowercased()` correction and removal of a redundant `allowedContentTypes` assignment. Both `size` and `mimeType` are computed with `try?`, so an unreadable file yields `size: 0` and `mimeType: nil` rather than an exception — which the Dart side then normalizes again in `_toPickedFile` and `_toInt`, giving two independent layers of safe defaulting between the panel and the `PickedFile` entity.

Sources: [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_macos/macos/Classes/SwiftZuraffaFilePickerPlugin.swift#L58-L66), [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_macos/macos/Classes/SwiftZuraffaFilePickerPlugin.swift#L150-L153), [method_channel_file_picker_adapter.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_file_picker_adapter.dart#L71-L98), [CHANGELOG.md](packages/zuraffa_file_picker_macos/CHANGELOG.md#L14-L20)

## Save Flow: Extension Lock, Byte Write, and the One Error Code

`saveFile` is the only flow that can fail with a `FlutterError`, and the only one that writes to disk. It seeds `nameFieldStringValue` from the `fileName` argument, then derives the allowed content types from that name's own path extension — a `report.pdf` default therefore constrains the panel to PDF, letting the user change the directory but not silently change the format. When `fileName` has no extension, no content types are assigned and the panel is unconstrained.

The write happens **inside** the completion handler, after the user confirms, and only when `bytes` was supplied. A save request without bytes returns the chosen path and writes nothing, which makes the same method serve both "let the user choose a destination" and "write this payload". Any write failure is the single `write_failed` error, carrying `error.localizedDescription` as the message and `nil` details. There is no partial-failure state: the error is returned instead of the path, so a caller never receives a path for a file that does not exist.

| Argument | Type on the wire | Behavior when absent |
| --- | --- | --- |
| `fileName` | `String` | defaults to `"document"`, no type constraint |
| `initialDirectory` | `String` | panel opens at the system default location |
| `bytes` | `FlutterStandardTypedData` | path returned, nothing written |

Sources: [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_macos/macos/Classes/SwiftZuraffaFilePickerPlugin.swift#L73-L107), [file_picker_platform_interface.dart](packages/zuraffa_file_picker_platform_interface/lib/src/file_picker_platform_interface.dart#L18-L19), [method_channel_file_picker_adapter.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_file_picker_adapter.dart#L59-L65)

## Sandbox and Baseline Requirements

The podspec pins `s.platform = :osx, '11.0'`, `s.swift_version = '5.9'`, and `FlutterMacOS` as its only dependency, with sources globbed from `Classes/**/*`. macOS 11 is not an arbitrary choice — it is the version that introduced `UniformTypeIdentifiers`, which the entire filter strategy depends on.

For sandboxed apps, user-selected files require the corresponding entitlements; powerbox access is granted by the panel itself, so no additional file-access entitlement is needed for the read or write to succeed. The demonstrator app ships both variants, and the release entitlements are the minimal pair.

| Entitlement | DebugProfile | Release | Needed for |
| --- | --- | --- | --- |
| `com.apple.security.app-sandbox` | ✓ | ✓ | sandbox enabled at all |
| `com.apple.security.files.user-selected.read-only` | ✓ | ✓ | reading picked files |
| `com.apple.security.files.user-selected.read-write` | ✓ | ✓ | `saveFile` byte writes |
| `com.apple.security.cs.allow-jit` | ✓ | — | debug JIT only |
| `com.apple.security.network.server` | ✓ | — | debug tooling only |

Sources: [zuraffa_file_picker_macos.podspec](packages/zuraffa_file_picker_macos/macos/zuraffa_file_picker_macos.podspec#L1-L17), [README.md](packages/zuraffa_file_picker_macos/README.md#L17-L20), [DebugProfile.entitlements](packages/zuraffa_file_picker/example/macos/Runner/DebugProfile.entitlements#L1-L16), [Release.entitlements](packages/zuraffa_file_picker/example/macos/Runner/Release.entitlements#L1-L12)

## What macOS Deliberately Omits

Three absences are architectural, not incomplete work. First, the plugin **ignores the `source` argument entirely** — `pickFiles` reads only `type`, `allowedExtensions`, `multiple`, and `initialDirectory`. This is consistent with the routing authority: `PickerSourceRouter.resolve` grants the photo library only when `host == PickerHost.ios`, so on macOS every request already resolves to `document` before it reaches the wire, and the native side has nothing to switch on. Second, there are **no cache snapshots** — the panel returns real filesystem URLs, so unlike the Android and iOS implementations there is no app-private copy step and no readability workaround. Third, `pickDirectory` is single-select only; `allowsMultipleSelection` is hard-coded to `false` and no wire key exists to change it.

| Capability | macOS | Reason |
| --- | --- | --- |
| Photo library source | absent | router resolves `document` for every non-iOS host |
| Readable cache copy | absent | panel URLs are directly readable |
| Multiple directory selection | absent | no wire argument; flag hard-coded |
| Extension filter for non-custom types | absent | `UTType` branches ignore the list |
| Save without bytes | supported | returns the chosen path, writes nothing |

Sources: [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_macos/macos/Classes/SwiftZuraffaFilePickerPlugin.swift#L39-L42), [picker_source_router.dart](packages/zuraffa_file_picker/lib/src/domain/picker_source_router.dart#L22-L28), [picker_source_router.dart](packages/zuraffa_file_picker/lib/src/domain/picker_source_router.dart#L65-L84), [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_macos/macos/Classes/SwiftZuraffaFilePickerPlugin.swift#L111-L119)

## Verifying the Member

Because CI runs analyze and test for every federated member, the macOS package carries a Dart-side registration suite even though its substance is Swift. The two tests pin the contract that matters at this boundary: `registerWith()` must bind `MethodChannelZuraffaFilePicker` as the platform instance, and after `registerFilePickerDependencies(getIt)` the resolved `FilePickerPort` must be a `MethodChannelFilePickerAdapter`. The suite resets the platform instance in `tearDown` so the default fallback does not leak between tests. Native compilation is validated out of band by a consumer build, as the 1.0.2 changelog records.

Sources: [registration_test.dart](packages/zuraffa_file_picker_macos/test/registration_test.dart#L10-L35), [CHANGELOG.md](packages/zuraffa_file_picker_macos/CHANGELOG.md#L14-L20)

## Where to Go Next

The native side is now fully described; the natural continuations are the shared contract that constrains it and the sibling implementations that diverge from it. Read [Wire Vocabulary, MethodChannel Contract, and Safe Fallbacks](18-wire-vocabulary-methodchannel-contract-and-safe-fallbacks) for the authoritative key list and fallback semantics, then [Bridging Native Descriptor Maps onto Typed Entities](19-bridging-native-descriptor-maps-onto-typed-entities) for the normalization layer that consumes the payload documented above. For the contrast cases, [Android Storage Access Framework Internals and Cache Snapshots](23-android-storage-access-framework-internals-and-cache-snapshots) and [iOS Document Picker, Export, and Directory Flows](24-ios-document-picker-export-and-directory-flows) show what the cache-copy and photo-source paths add. To set up a host app before running any of this, see [macOS Onboarding: Sandbox Entitlements for User-Selected Files](8-macos-onboarding-sandbox-entitlements-for-user-selected-files).