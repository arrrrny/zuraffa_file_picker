`PickedFile` is the only entity in this fleet that crosses the platform boundary as data: four fields — `path`, `name`, `size`, `mimeType` — that a native picker fills in and an app consumes. This page explains how that entity is *declared* rather than hand-written, what the Zorphy generator materializes around it, what the JSON contract actually does at the edges (null mime types, numeric coercion, checked decoding), and which invariants hold for every instance an app will ever hold. It is an explanation page: read [The FilePickerPort Contract and FilePickerService Facade](14-the-filepickerport-contract-and-filepickerservice-facade) first if you have not seen where `PickedFile` appears in the API surface.

## One Declaration, Two Generators, Three Files

The entity you import is not the entity that is written. `picked_file.dart` contains a nine-line abstract class named `$PickedFile` whose members are all getter signatures, and it declares two `part` files. The `$` prefix is the Zorphy convention for "this is the specification, not the artifact": the generator reads the getter list and emits a concrete, immutable, JSON-capable class with the unprefixed name. Because the declaration is getter-only, there is no hand-written implementation to drift out of sync with the generated one — the field list exists exactly once, in a form a reviewer can read in one screen.

Two builders run over that declaration, configured in the package's `build.yaml`: `zorphy:zorphy` produces `picked_file.zorphy.dart` (the class body, `copyWith`, patching, field descriptors, equality, helpers) and `json_serializable` produces `picked_file.g.dart` (only the two `_$PickedFileFromJson` / `_$PickedFileToJson` functions). Both are scoped to `lib/src/**` and `test/**`, and `source_gen:combining_builder` is enabled so the parts combine into the single library. All three files are committed to the repository rather than gitignored, which is why a consumer can read the entity's full generated surface on GitHub without running the toolchain.
Sources: [picked_file.dart](packages/zuraffa_file_picker/lib/src/domain/entities/picked_file/picked_file.dart#L1-L24), [build.yaml](packages/zuraffa_file_picker/build.yaml#L1-L20)

The pipeline below is the prerequisite for everything else on this page: the left column is authored, the right column is generated and must never be edited by hand.

```mermaid
flowchart LR
    A["$PickedFile<br/>getter-only declaration"] --> B["zorphy:zorphy"]
    A --> C["json_serializable"]
    B --> D["picked_file.zorphy.dart<br/>class PickedFile + copyWith<br/>+ patch + fields + equality"]
    C --> E["picked_file.g.dart<br/>_$PickedFileFromJson<br/>_$PickedFileToJson"]
    D --> F["picked_file.dart library"]
    E --> F
    F --> G["export in zuraffa_file_picker.dart"]
```

| File | Produced by | Header marker | What lives there |
| --- | --- | --- | --- |
| `picked_file.dart` | hand-written | — | `@Zorphy(generateJson: true)`, the `$PickedFile` field spec, the two `part` directives |
| `picked_file.zorphy.dart` | `zorphy:zorphy` | `// ZorphyGenerator` | concrete `PickedFile`, `copyWith`, `copyWithField`, `patchWithPickedFile`, `PickedFilePatch`, `PickedFileFields`, property helpers, `toJsonLean`, equality, `toString`, diff |
| `picked_file.g.dart` | `json_serializable` | `// GENERATED CODE - DO NOT MODIFY BY HAND` | `_$PickedFileFromJson`, `_$PickedFileToJson` |

Sources: [picked_file.zorphy.dart](packages/zuraffa_file_picker/lib/src/domain/entities/picked_file/picked_file.zorphy.dart#L1-L29), [picked_file.g.dart](packages/zuraffa_file_picker/lib/src/domain/entities/picked_file/picked_file.g.dart#L1-L27), [zuraffa_file_picker.dart](packages/zuraffa_file_picker/lib/zuraffa_file_picker.dart#L29-L29)

## The Shape of the Generated Class

The generated constructor is a plain, non-`const` factory of four `required`/optional named parameters, and every field is `final`. Two consequences follow immediately and are worth internalizing before writing any code against the type. First, `const PickedFile(...)` does not compile — unlike `FilePickResult`, which does have a `const` constructor, an entity instance is always a fresh heap allocation. Second, the only way to change anything is one of the copy paths described next; there is no setter, no mutable list, no lazy field.

| Concern | Generated member | Notes |
| --- | --- | --- |
| Construction | `PickedFile({required path, required name, required size, mimeType})` | not `const`; `mimeType` is the only nullable field |
| Construction | `PickedFile.fromJson(Map<String, dynamic>)` | factory delegating to `_$PickedFileFromJson` |
| Copy | `copyWith`, `copyWithPickedFile` | field-wise, null means "keep current" |
| Copy | `copyWithField(Field<PickedFile, T>, T)` | string-dispatched, throws on unknown field |
| Copy | `patchWithPickedFile([PickedFilePatch?])` | the only path that can write a null |
| Value | `operator ==`, `hashCode`, `toString` | field-wise, `Object.hash` over all four |
| JSON | `toJson()` (extension), `toJsonLean()` (member) | lean strips `__typename` recursively |
| Introspection | `PickedFileFields`, `PickedFile$` | typed descriptors and an enum of field keys |
| Diff | `compareToPickedFile(other)` | map of deferred setters for changed fields |

Sources: [picked_file.zorphy.dart](packages/zuraffa_file_picker/lib/src/domain/entities/picked_file/picked_file.zorphy.dart#L11-L43), [picked_file.zorphy.dart](packages/zuraffa_file_picker/lib/src/domain/entities/picked_file/picked_file.zorphy.dart#L116-L147), [file_pick_result.dart](packages/zuraffa_file_picker/lib/src/domain/entities/file_pick_result/file_pick_result.dart#L8-L12)

## Three Copy Paths, and the One Field You Cannot Null

`copyWith` is the familiar shape and it uses the `??` idiom on every field, which means passing `null` is indistinguishable from omitting the argument. For `path`, `name` and `size` that is harmless — they are non-nullable, so "clear it" is not a meaningful request. For `mimeType` it is a real limitation: `file.copyWith(mimeType: null)` returns a copy that still carries the old mime type. The generated code makes this explicit, and the same applies to `copyWithField`, which forwards to `copyWith` after casting the value.

The escape hatch is the patch path. `patchWithPickedFile` tests `patchMap.containsKey(...)` rather than the value, so a key present with a `null` value produces a genuine null field. `PickedFilePatch` is a chainable builder over that map (`withMimeType(null)`), and each patched value may be a raw value, a `Patch` object, or a function that receives the current field value — the generated body checks `is Function` first, then `is Patch`, then falls through to the literal.

| Goal | Call | Result |
| --- | --- | --- |
| Change a non-null field | `copyWith(name: 'b.png')` | other fields preserved |
| Attempt to clear the mime type | `copyWith(mimeType: null)` | **mime type unchanged** |
| Clear the mime type | `patchWithPickedFile(PickedFilePatch()..withMimeType(null))` | `mimeType` becomes `null` |
| Compute from the current value | `patchWithPickedFile(PickedFilePatch()..withSize((s) => s * 2))` | function form applied to `this.size` |
| Dispatch on a descriptor | `copyWithField(PickedFileFields.size, 512)` | switches on `field.name` |
| Unknown descriptor name | `copyWithField(…)` with a foreign field | `ArgumentError.value` naming the field |

Sources: [picked_file.zorphy.dart](packages/zuraffa_file_picker/lib/src/domain/entities/picked_file/picked_file.zorphy.dart#L31-L114), [picked_file.zorphy.dart](packages/zuraffa_file_picker/lib/src/domain/entities/picked_file/picked_file.zorphy.dart#L201-L225), [file_picker_test.dart](packages/zuraffa_file_picker/test/file_picker_test.dart#L44-L50)

## The JSON Contract at Its Edges

Serialization is where a flat entity quietly acquires behavior, and three details matter. The generated encoder is not a plain map literal: it is emitted with a conditional-key marker, `'mimeType': ?instance.mimeType`, which is the `include_if_null: false` setting from `build.yaml` made visible — when the mime type is null the key is **absent** from the map, not present with a null value. The decoder is symmetric in the right way, because a missing key simply leaves the nullable field at its default. Round-tripping therefore holds in both directions, which is exactly what the behavioral suite asserts by comparing a decoded entity to the original with `==`.

The decoder is also *checked*. `_$PickedFileFromJson` wraps the construction in `$checkedCreate` and routes every field through `$checkedConvert`, so a type mismatch raises a checked conversion error that names the offending field instead of surfacing later as an opaque cast failure. Note the one deliberate coercion: `size` is decoded as `(v as num).toInt()`, so a JSON number arrives as `int` regardless of how the encoder's numeric literal was rendered, while `path`, `name` and `mimeType` are strict casts.

| Call | Defined as | Null `mimeType` | Failure mode |
| --- | --- | --- | --- |
| `toJson()` | extension `PickedFileSerialization` | key omitted | — |
| `toJsonLean()` | instance method | key omitted, plus recursive `__typename` removal | — |
| `fromJson(map)` | factory constructor | key may be absent | checked error naming the field |
| `toString()` | instance method | prints `mimeType: null` | — |

There is a small asymmetry to keep in mind: `fromJson` is a constructor and therefore always in scope, while `toJson` lives in an extension. The extension is declared inside the same library that exports `PickedFile`, so it travels with the export and callers outside the package use `file.toJson()` without an extra import — but it is an extension method, not an interface member, so it cannot be overridden or passed as a tear-off through a `JsonEncoder` contract that expects a real method. `toJsonLean` exists for payloads bound for a Zuraffa/GraphQL transport, where a stray `__typename` in a nested map would be rejected; for a flat entity like this one it is currently equivalent to `toJson`, and it is kept because the generator emits it uniformly for every Zorphy entity.
Sources: [picked_file.g.dart](packages/zuraffa_file_picker/lib/src/domain/entities/picked_file/picked_file.g.dart#L9-L26), [picked_file.zorphy.dart](packages/zuraffa_file_picker/lib/src/domain/entities/picked_file/picked_file.zorphy.dart#L143-L159), [picked_file.zorphy.dart](packages/zuraffa_file_picker/lib/src/domain/entities/picked_file/picked_file.zorphy.dart#L193-L197), [build.yaml](packages/zuraffa_file_picker/build.yaml#L9-L17), [file_picker_test.dart](packages/zuraffa_file_picker/test/file_picker_test.dart#L61-L70)

## Descriptors, Helpers, and Diffs

Three smaller generated artifacts round out the surface, and all three exist so that entity handling never falls back to strings. `PickedFileFields` holds `Field<PickedFile, T>` constants — a value object pairing a field name with a typed getter — and these are what `copyWithField` switches on. The `PickedFile$` enum is the patch-map key type, which is why patching cannot collide with an unrelated string key. Its one visible oddity is `name_` rather than `name`: the generator renames that single case to avoid the `EnumName.name` extension, and the generated `patchWithPickedFile` body accordingly reads `PickedFile$.name_` for the name field while using the bare identifiers elsewhere. It is cosmetic, but it is the kind of thing that looks like a bug during a first read of the generated file.

The property-helper extension adds `hasPath` / `noPath`, `hasName` / `noName`, `hasMimeType` / `noMimeType` and `mimeTypeRequired`, which throws a `StateError` when the mime type is absent. There is deliberately no `hasSize`: zero is a legitimate size for an empty file, so a presence check on it would encode a false invariant. `compareToPickedFile` returns a diff map keyed by field name whose values are thunks producing the *other* entity's value — a deferred-setter shape intended for change-tracking consumers, not a `PickedFilePatch` you can hand straight to `patchWithPickedFile`, since the two use different key types.
Sources: [picked_file.zorphy.dart](packages/zuraffa_file_picker/lib/src/domain/entities/picked_file/picked_file.zorphy.dart#L162-L199), [picked_file.zorphy.dart](packages/zuraffa_file_picker/lib/src/domain/entities/picked_file/picked_file.zorphy.dart#L227-L275), [file_picker_test.dart](packages/zuraffa_file_picker/test/file_picker_test.dart#L26-L42)

## What Every Instance Can Be Assumed to Mean

The entity's documentation comment carries the contract that makes it safe to hand to application code: the bytes are always readable from `path`, because the platform adapters copy picked documents into app-accessible storage, so no content-URI or security-scoped bookkeeping leaks into the entity. That is the single most important invariant on this type — an app that opens `file.path` with ordinary file APIs will succeed, on every host.

The remaining field-level guarantees are enforced at the point where entities are constructed from the native descriptor map. The bridging adapter coerces each descriptor value with a total function, so a missing or malformed field degrades to a default rather than throwing, and the platform-interface suite pins that behavior with a descriptor whose `size` is the string `'not-a-number'`. The full story of that mapping belongs to [Bridging Native Descriptor Maps onto Typed Entities](19-bridging-native-descriptor-maps-onto-typed-entities); what matters here is the resulting contract on the entity.

| Field | Guarantee | Degradation when the native side is silent |
| --- | --- | --- |
| `path` | readable filesystem path, always non-null | empty string |
| `name` | display name, always non-null | empty string |
| `size` | real byte count, never a zero placeholder for a real file | `0`; numeric strings are parsed, non-numeric strings fall back to `0` |
| `mimeType` | best-effort, advisory | `null` |

Sources: [picked_file.dart](packages/zuraffa_file_picker/lib/src/domain/entities/picked_file/picked_file.dart#L6-L23), [method_channel_file_picker_adapter.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_file_picker_adapter.dart#L71-L98), [method_channel_port_test.dart](packages/zuraffa_file_picker_platform_interface/test/method_channel_port_test.dart#L221-L237), [media_source_test.dart](packages/zuraffa_file_picker/test/media_source_test.dart#L156-L179)

## Working With the Generated Code

The practical rules are short. Treat `picked_file.zorphy.dart` and `picked_file.g.dart` as build output: edit the `$PickedFile` declaration and regenerate, because a hand edit is erased on the next run and the committed generated files will no longer match their source. Regeneration is an ordinary `build_runner` invocation scoped by the `generate_for` globs in `build.yaml`, and since both generated parts are tracked in git, a regeneration that changes them shows up as a reviewable diff rather than as a dirty working tree in CI. CI itself runs only `pub get`, `analyze`, `test` and a publish dry-run per member, so the committed artifacts are what the analyzer and the test suite actually see.
Sources: [build.yaml](packages/zuraffa_file_picker/build.yaml#L1-L20), [picked_file.g.dart](packages/zuraffa_file_picker/lib/src/domain/entities/picked_file/picked_file.g.dart#L1-L1), [test.yml](.github/workflows/test.yml#L64-L75), [pubspec.yaml](packages/zuraffa_file_picker/pubspec.yaml#L12-L22)

## Where to Go Next

With the entity understood, the natural next step is the use case that produces it — [PickFilesUseCase and Cancellation Tokens](17-pickfilesusecase-and-cancellation-tokens) — followed by the wire-side counterpart of the mapping summarized above in [Bridging Native Descriptor Maps onto Typed Entities](19-bridging-native-descriptor-maps-onto-typed-entities). For the surrounding type system, [Typed Validation Errors and Fail-Fast Wiring Mistakes](15-typed-validation-errors-and-fail-fast-wiring-mistakes) covers the failure modes that are *not* values, and [Test Strategy Across the Federated Members](26-test-strategy-across-the-federated-members) shows where the entity's behavioral assertions sit in the fleet's gate.