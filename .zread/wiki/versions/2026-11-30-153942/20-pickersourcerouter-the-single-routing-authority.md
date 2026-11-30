A pick request arrives as three orthogonal facts — a `FileType` filter, an optional `PickerSource` preference, and the `PickerHost` that will serve it — and exactly one function in the entire fleet is allowed to combine them. `PickerSourceRouter` is that function: a pure-Dart, side-effect-free static class in the domain layer of the app-facing package that collapses `(type, requested, host)` into a single explicit `document` or `photoLibrary` value, which then travels over the MethodChannel as a resolved wire key. This page dissects the rule itself, the invariants that make it safe to be the only authority, the host-injection seam that makes iOS routing testable from a macOS terminal, and the extension-coverage helpers that document — but deliberately do not enforce — what a photo-library pick can return.

Sources: [picker_source_router.dart](packages/zuraffa_file_picker/lib/src/domain/picker_source_router.dart#L1-L29), [zuraffa_file_picker.dart](packages/zuraffa_file_picker/lib/zuraffa_file_picker.dart#L23-L34)

## One Function, One Call Site

The router is an `abstract final class` with only static members — no instances, no state, no constructor, and no dependency on Flutter, the platform channel, or any I/O boundary. Its imports are three domain enums and nothing else, which is what allows it to execute in a pure `package:test` suite before any binding is initialized. The class doc names its own scope precisely: it is "the single authority for the media-source routing," and the design consequence is stated as a prohibition on the other side of the wire — native code "only switches on an explicit `document` / `photoLibrary` value and never re-derives the rule."

Sources: [picker_source_router.dart](packages/zuraffa_file_picker/lib/src/domain/picker_source_router.dart#L1-L10)

That claim of singularity is structurally verifiable rather than aspirational. Across every non-test Dart source in the monorepo, `PickerSourceRouter.resolve` has exactly one production call site: the `pickFiles` method of `MethodChannelFilePickerAdapter`, which lives in the *platform interface* package and therefore sits downstream of the domain package that owns the router. Neither `FilePickerService`, nor `PickFilesUseCase`, nor the in-memory adapter consults it; the request options pass through those layers untouched, and the decision is materialized only at the port-to-wire boundary. The result is a topology where the routing rule has one definition, one invocation point, and one serialization format.

Sources: [method_channel_file_picker_adapter.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_file_picker_adapter.dart#L35-L57), [media_source_test.dart](packages/zuraffa_file_picker/test/media_source_test.dart#L229-L236)

```mermaid
flowchart TB
    subgraph App["App-Facing Package (pure Dart domain)"]
        OPT["FilePickOptions<br/>type · allowedExtensions · source = auto"]
        RT["PickerSourceRouter<br/>resolve(type, requested, host)<br/>+ extension coverage helpers"]
        OPT -.->|"referenced in docs only"| RT
    end

    subgraph Wire["Platform Interface Package"]
        AD["MethodChannelFilePickerAdapter.pickFiles<br/>host = ambient or pinned"]
        KEY["FilePickerWire.source = 'source'<br/>(resolved value)"]
        AD --> KEY
    end

    subgraph Native["Native Packages"]
        IOS["iOS Swift plugin<br/>PickerSource(raw:) → switch"]
        AND["Android Kotlin plugin<br/>single source, key ignored"]
        MAC["macOS Swift plugin<br/>single source, key ignored"]
    end

    OPT --> AD
    RT -->|"the only call site"| AD
    KEY -->|"StandardMethodCodec"| IOS
    KEY -.->|"present but unread"| AND
    KEY -.->|"present but unread"| MAC
```

The `source` key is serialized on every `pickFiles` call regardless of platform, yet only iOS reads it: the Kotlin plugin and the macOS plugin never reference a `source` argument at all, because each has exactly one native picker surface. The key is therefore best understood as a *forward-compatible discriminant* — the routing vocabulary is uniform across the fleet even where only one member consumes it.

Sources: [file_picker_platform_interface.dart](packages/zuraffa_file_picker_platform_interface/lib/src/file_picker_platform_interface.dart#L12-L26), [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_macos/macos/Classes/SwiftZuraffaFilePickerPlugin.swift#L24-L49)

## The Resolution Rule

`resolve` is a total function over a closed enum domain with a non-nullable return, and its entire body is a single derived predicate plus an exhaustive three-case switch. The predicate — `photoLibraryTypes.contains(type) && host == PickerHost.ios` — is the whole platform capability model in one expression: the photo library exists only on iOS, and it can only serve `media`, `image`, and `video`. Everything else in the function is a policy decision about what to do when a request cannot be honored.

Sources: [picker_source_router.dart](packages/zuraffa_file_picker/lib/src/domain/picker_source_router.dart#L53-L84)

```mermaid
flowchart TD
    A["resolve(type, requested, host)"] --> B{"photoServable?<br/>type ∈ {media,image,video}<br/>AND host == ios"}
    B -->|"no"| C{"requested"}
    B -->|"yes"| C
    C -->|"document"| D["document<br/>(unconditional override)"]
    C -->|"photoLibrary"| E{"photoServable?"}
    C -->|"auto"| E
    E -->|"yes"| F["photoLibrary"]
    E -->|"no"| G["document<br/>(graceful degradation)"]
```

Three properties of this shape deserve explicit naming because they are what the test suite actually pins. First, **`auto` never escapes the function** — it is an input-only sentinel that is always eliminated, so the wire protocol has a two-value vocabulary while the public API has a three-value one. Second, **the switch is exhaustive with no `default` arm**, which means introducing a fourth `PickerSource` value becomes a compile-time error at this exact location rather than a silent fallthrough at runtime. Third, **an explicit `document` request is unconditional**: it returns `document` before `photoServable` is even consulted, making it a hard override that no type or host combination can defeat.

Sources: [picker_source_router.dart](packages/zuraffa_file_picker/lib/src/domain/picker_source_router.dart#L65-L84), [picker_source.dart](packages/zuraffa_file_picker/lib/src/domain/entities/enums/picker_source.dart#L9-L21)

The complete rule, expressed as the matrix the tests enumerate, is small enough to hold in working memory:

| `requested` | iOS + `media` / `image` / `video` | iOS + `any` / `audio` / `custom` | Android / macOS / other (any type) |
| :--- | :--- | :--- | :--- |
| `auto` (default) | `photoLibrary` | `document` | `document` |
| `photoLibrary` | `photoLibrary` | `document` — degraded | `document` — degraded |
| `document` | `document` | `document` | `document` |

Sources: [picker_source_router.dart](packages/zuraffa_file_picker/lib/src/domain/picker_source_router.dart#L12-L28), [media_source_test.dart](packages/zuraffa_file_picker/test/media_source_test.dart#L23-L103)

## Why Degradation Runs in One Direction Only

The single non-trivial branch in the router is the `photoLibrary` request that cannot be served, and the rationale is a filter-fidelity argument rather than a capability argument. The photo source filters by *kind* — `PHPickerConfiguration.filter` is set from the type alone — and treats `allowedExtensions` as advisory, exactly like `file_picker`'s `FileType.media`. A caller who asks for `photoLibrary` with `custom` + `['pdf']` would therefore receive images that ignore the extension list entirely: not an error, but a silently *wider* surface than the request specified. Degrading to the document picker is the only branch that preserves the caller's filter intent, because the document source honors `allowedExtensions` exactly through `UTType(filenameExtension:)`.

Sources: [picker_source_router.dart](packages/zuraffa_file_picker/lib/src/domain/picker_source_router.dart#L22-L28), [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L126-L158)

| Requested but unservable | Naive alternative | Router behavior | Preserved invariant |
| :--- | :--- | :--- | :--- |
| `photoLibrary` + `custom` `['pdf']` | Open PHPicker, ignore extensions | `document` | Extension filter honored exactly |
| `photoLibrary` + `audio` | Open PHPicker `.images` | `document` | Audio remains selectable |
| `photoLibrary` on Android / macOS | Drop the key, hope for the best | `document` | No unhandled native branch |

The asymmetry is the point: there is no reverse degradation path, because a `document` request is always satisfiable on every host. Routing is therefore **monotonic toward the document picker**, and the set of reachable outcomes never includes a state the caller did not sanction.

Sources: [picker_source_router.dart](packages/zuraffa_file_picker/lib/src/domain/picker_source_router.dart#L70-L83), [media_source_test.dart](packages/zuraffa_file_picker/test/media_source_test.dart#L61-L86)

## The Host Seam: Routing Without a Device

`PickerHost` is a four-value enum — `ios`, `android`, `macos`, `other` — deliberately narrower than `TargetPlatform`, so the domain rule never depends on Flutter's platform constants. The adapter supplies the host through its constructor, defaulting to `_ambientHost()`, a total switch over `defaultTargetPlatform` whose `default` arm folds every non-fleet platform into `PickerHost.other` and therefore into the document picker. This is the same fail-safe posture the rest of the interface adopts: an unrecognized environment produces the most conservative behavior rather than an exception.

Sources: [picker_host.dart](packages/zuraffa_file_picker/lib/src/domain/entities/enums/picker_host.dart#L1-L3), [method_channel_file_picker_adapter.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_file_picker_adapter.dart#L26-L33), [method_channel_file_picker_adapter.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_file_picker_adapter.dart#L79-L91)

The consequential move is that the iOS package overrides the ambient value. `ZuraffaFilePickerIOS.registerWith()` constructs its port factory with `MethodChannelFilePickerAdapter(host: PickerHost.ios)` and documents why in-line: the Swift plugin serves *two* pickers, and the port must resolve `media`/`image`/`video` to the photo library "whatever the test host's ambient `defaultTargetPlatform` is." Because the host is an injected field rather than a read of global state, routing becomes a deterministic function of constructor arguments — a test running on a macOS CI agent with `debugDefaultTargetPlatformOverride` set to `TargetPlatform.macOS` can still assert that an injected `PickerHost.ios` yields `photoLibrary` on the wire. Android and macOS registration, by contrast, accept the ambient default, since their single-source native side makes the distinction moot.

Sources: [zuraffa_file_picker_ios.dart](packages/zuraffa_file_picker_ios/lib/zuraffa_file_picker_ios.dart#L1-L20), [media_source_routing_test.dart](packages/zuraffa_file_picker_platform_interface/test/media_source_routing_test.dart#L128-L138)

| Registration site | Host wiring | Consequence |
| :--- | :--- | :--- |
| iOS `registerWith()` | Explicit `PickerHost.ios` | Photo routing is host-independent of the test runner |
| Android `registerWith()` | Ambient default | Always resolves `document` |
| macOS `registerWith()` | Ambient default | Always resolves `document` |
| Bare adapter in tests | Ambient default, overridable | Deterministic per-test routing |

Sources: [zuraffa_file_picker_android.dart](packages/zuraffa_file_picker_android/lib/zuraffa_file_picker_android.dart#L1-L18), [zuraffa_file_picker_macos.dart](packages/zuraffa_file_picker_macos/lib/zuraffa_file_picker_macos.dart#L1-L18)

## Extension Coverage Is Documentation, Not Enforcement

The router also owns `photoLibraryExtensions`, a thirteen-entry set spanning still formats (`jpg`, `jpeg`, `png`, `heic`, `heif`, `gif`, `webp`, `tiff`, `bmp`, `dng`) and video containers (`mov`, `mp4`, `m4v`), plus two pure predicates over it. The critical reading for an advanced consumer is that **none of these members participate in `resolve`**. The routing decision is made from `photoLibraryTypes` alone; the extension set exists to let callers and tests pin the claim that a given extension list is fully producible by a photo pick, and its doc comment says so explicitly by contrasting the two sources' behavior. `supportsPhotoLibraryExtensions` is the shape-level assertion used to guarantee that the invoice flow's `['jpg', 'jpeg', 'png', 'heic']` is honored end to end, with `heic` called out as the load-bearing entry because it is what iOS cameras emit.

Sources: [picker_source_router.dart](packages/zuraffa_file_picker/lib/src/domain/picker_source_router.dart#L30-L51), [picker_source_router.dart](packages/zuraffa_file_picker/lib/src/domain/picker_source_router.dart#L91-L97)

| Member | Signature | Contract detail |
| :--- | :--- | :--- |
| `photoLibraryExtensions` | `Set<String>` const | 13 dot-less, lower-case extensions a photo pick can produce |
| `photoLibraryTypes` | `Set<FileType>` const | `media`, `image`, `video` — the *only* input to routing |
| `isPhotoLibraryExtension` | `String → bool` | Lowercases the argument; the dot-less form is a precondition, not a normalization |
| `supportsPhotoLibraryExtensions` | `Iterable<String> → bool` | `every(isPhotoLibraryExtension)`; vacuously `true` for an empty iterable |

Two edge behaviors follow directly from the implementation and are worth internalizing before relying on the helpers in production code. `isPhotoLibraryExtension` applies `toLowerCase()` and nothing else, so a leading-dot form such as `.heic` fails the membership test — the API contract documented in `FilePickOptions.allowedExtensions` is "without the dot," and the predicate does not silently repair violations of it. And because `supportsPhotoLibraryExtensions` is a universal quantification, an empty extension list returns `true`; the helper answers "is every listed extension producible," not "is this a valid photo request."

Sources: [picker_source_router.dart](packages/zuraffa_file_picker/lib/src/domain/picker_source_router.dart#L86-L97), [file_pick_options.dart](packages/zuraffa_file_picker/lib/src/domain/entities/file_pick_options/file_pick_options.dart#L18-L22), [media_source_test.dart](packages/zuraffa_file_picker/test/media_source_test.dart#L105-L135)

## The Native Edge Is a Switch, Not a Rule

The authority model only holds if the far side of the channel honors it, and the iOS plugin does so with a deliberately minimal decoder. Its private `PickerSource` enum has two cases and a `init(raw: String?)` that maps `"photoLibrary"` to `.photoLibrary`, `nil` to `.document` with the comment "no `source` key → Dart-side default," and *anything else* to `.document` accompanied by an `NSLog` line explaining that an unrecognized wire value must not silently re-route picks. `presentFiles` then switches on that enum with no further inspection of `type` for routing purposes — the type is consumed only later, to build the `PHPickerFilter` or the `UTType` content types.

Sources: [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L37-L54), [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L104-L124)

| Wire value | Swift decode | Native surface | Failure mode |
| :--- | :--- | :--- | :--- |
| `"photoLibrary"` | `.photoLibrary` | `PHPickerViewController` | None |
| `"document"` | `.document` | `UIDocumentPickerViewController` | None |
| absent (`nil`) | `.document` | `UIDocumentPickerViewController` | Older sender assumed |
| unrecognized string | `.document` + `NSLog` | `UIDocumentPickerViewController` | Loud, development-visible |

This is the same layered contract stated from the other direction in the platform interface's own documentation, which describes `source` as "the **resolved** picker source" and attributes the routing to the Dart side by name. The Dart-owns-the-rule / native-switches-on-the-value split is what lets the entire routing table be verified without a simulator, and it is why a typo in the wire vocabulary degrades to the conservative picker instead of an unhandled native branch.

Sources: [file_picker_platform_interface.dart](packages/zuraffa_file_picker_platform_interface/lib/src/file_picker_platform_interface.dart#L28-L42), [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L5-L27)

## What the Router Deliberately Does Not Do

Precision about scope is what keeps a single authority from becoming a god object. The router performs no validation: it does not reject `FileType.custom` with an empty extension list, which remains the service's typed `missing_allowed_extensions` failure. It performs no rewriting: `allowedExtensions` reaches the wire as a copy of the caller's list, unmodified by the routing decision, and the in-memory adapter is asserted to receive the very same options instance. It performs no I/O, no permission reasoning, and no descriptor handling — the app-readable copy strategy and field population belong to the native and bridging layers. And it makes no attempt to reconcile the extension set with the type: `media` + `['pdf']` still resolves to `photoLibrary` on iOS, because the type predicate alone decides servability.

Sources: [picker_source_router.dart](packages/zuraffa_file_picker/lib/src/domain/picker_source_router.dart#L60-L84), [method_channel_file_picker_adapter.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_file_picker_adapter.dart#L37-L52), [media_source_test.dart](packages/zuraffa_file_picker/test/media_source_test.dart#L181-L184)

| Concern | Owner | Router's role |
| :--- | :--- | :--- |
| Type/extension validation | `FilePickerService` + use case | None |
| Source selection | `PickerSourceRouter` | Sole authority |
| Wire serialization | `MethodChannelFilePickerAdapter` | Calls `resolve`, emits `.name` |
| Native surface choice | Platform plugins | Switch on the resolved value |
| Copy / descriptor population | Native + bridge | None |

Sources: [file_picker_platform_interface.dart](packages/zuraffa_file_picker_platform_interface/lib/src/file_picker_platform_interface.dart#L28-L42), [file_pick_options.dart](packages/zuraffa_file_picker/lib/src/domain/entities/file_pick_options/file_pick_options.dart#L30-L36)

## Verifying the Authority

Because the rule is pure, its verification is a truth table rather than an integration scenario, and the suite is organized along exactly the seams described above. The domain suite enumerates the matrix — iOS media routing, iOS document routing, the unconditional `document` override, the conditional `photoLibrary` honor, and the all-types/all-hosts document fallback for non-iOS hosts — then covers the extension helpers and the `FilePickOptions.source` default. The interface suite proves the resolved value actually reaches the wire per host, including the injected-host override. The iOS registration suite closes the loop through the real channel, asserting the registered port is pinned to `PickerHost.ios` and that both invoice shapes serialize their expected `source`.

Sources: [media_source_test.dart](packages/zuraffa_file_picker/test/media_source_test.dart#L23-L153), [media_source_routing_test.dart](packages/zuraffa_file_picker_platform_interface/test/media_source_routing_test.dart#L58-L139), [registration_test.dart](packages/zuraffa_file_picker_ios/test/registration_test.dart#L57-L100)

| Verification layer | File | What it pins |
| :--- | :--- | :--- |
| Pure Dart domain | `media_source_test.dart` | Full resolution matrix + extension coverage |
| Wire serialization | `media_source_routing_test.dart` | `source` key value per host and per explicit request |
| Registration seam | `registration_test.dart` | iOS host pin + both invoice shapes over the real channel |

Sources: [media_source_test.dart](packages/zuraffa_file_picker/test/media_source_test.dart#L1-L6), [media_source_routing_test.dart](packages/zuraffa_file_picker_platform_interface/test/media_source_routing_test.dart#L1-L3), [registration_test.dart](packages/zuraffa_file_picker_ios/test/registration_test.dart#L1-L8)

## Where to Go Next

With the routing rule established, the natural continuation is the surface it selects. [The iOS Photo Library Source and App-Readable File Copies](21-the-ios-photo-library-source-and-app-readable-file-copies) follows the `photoLibrary` branch into `PHPickerViewController` and the load-completion copy that makes every descriptor path readable. [Extension Filter Parity Between Document and Photo Sources](22-extension-filter-parity-between-document-and-photo-sources) contrasts the exact `UTType` mapping of the document branch with the kind-based filtering of the photo branch. For the transport itself, [Wire Vocabulary, MethodChannel Contract, and Safe Fallbacks](18-wire-vocabulary-methodchannel-contract-and-safe-fallbacks) documents the key set the router writes into, while [Dependency Injection and the Platform Port Factory Seam](12-dependency-injection-and-the-platform-port-factory-seam) explains how the pinned `PickerHost.ios` reaches the adapter through `registerFilePickerDependencies`.