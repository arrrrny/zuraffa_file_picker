Every file-picking app you build with this plugin does one of three things: **open a file**, **save a file**, or **choose a folder**. The plugin models exactly these three actions as three methods on a single contract, and it wraps the two most configurable actions in small, immutable **typed option objects** so your intent is explicit and the compiler can check it. This page is your first map of that surface — what each operation is called, what you hand it, and what it hands back — before you dive into cancellation, filters, or the platform wiring behind the scenes.

The design goal is *predictability*: three verbs, two option objects, and a consistent "cancellation is a value, not an error" return shape. Once you internalize this small surface, the rest of the plugin is detail layered on top of a stable core.

Sources: [file_picker_port.dart](packages/zuraffa_file_picker/lib/src/domain/file_picker_port.dart#L15-L33), [zuraffa_file_picker.dart](packages/zuraffa_file_picker/lib/zuraffa_file_picker.dart#L1-L21)

## The Contract at a Glance

The three operations live on one abstract class, `FilePickerPort`. Think of it as a **contract** — a promise about *what* the picker can do, written without any reference to Android, iOS, or macOS. The real platform code (and a pure-Dart test double) both fulfill this same promise, which is why your app code never changes between a real device and a test.

The diagram below shows the three operations, the option object each one accepts (or doesn't), and the value each one returns. Read it left to right: **operation → input → output**.

```mermaid
flowchart LR
    subgraph Ops["FilePickerPort — three operations"]
        A["pickFiles(FilePickOptions)"]
        B["saveFile(FileSaveOptions)"]
        C["pickDirectory({initialDirectory})"]
    end
    A -->|input| A1["FilePickOptions\n type · allowedExtensions\n multiple · initialDirectory · source"]
    B -->|input| B1["FileSaveOptions\n fileName · initialDirectory · bytes"]
    C -->|input| C1["String? initialDirectory\n (a bare named parameter)"]
    A -->|output| A2["FilePickResult\n files + isCanceled"]
    B -->|output| B2["String? saved path"]
    C -->|output| C2["String? directory path"]
```

Notice two shapes right away. First, `pickFiles` is the *rich* operation: it takes a five-field option object and returns a structured result. Second, `saveFile` and `pickDirectory` are the *lean* operations: they return a simple nullable path where `null` means "the user canceled." That difference is intentional and is the thread that runs through the rest of this page.

Sources: [file_picker_port.dart](packages/zuraffa_file_picker/lib/src/domain/file_picker_port.dart#L15-L33), [file_pick_result.dart](packages/zuraffa_file_picker/lib/src/domain/entities/file_pick_result/file_pick_result.dart#L8-L19)

## Operation 1 — `pickFiles`: Open Files and Get Them Back

`pickFiles` is the plugin's primary operation and the one you will call most. You give it a `FilePickOptions` object describing *what kind of files* you want, and it resolves to a `FilePickResult` — a small container holding the list of picked files. If the user dismissed the dialog, you get an **empty** result whose `isCanceled` is `true`, never a thrown exception.

Here is the whole surface of `FilePickOptions`. Every field has a sensible default, so `const FilePickOptions()` alone is valid and means "any file, single selection."

| Field | Type | Default | What it controls |
| --- | --- | --- | --- |
| `type` | `FileType` | `FileType.any` | The filter applied to the dialog (any, media, image, video, audio, custom). |
| `allowedExtensions` | `List<String>` | `const []` | Extensions for `FileType.custom`, without the dot (e.g. `['pdf', 'png']`). |
| `multiple` | `bool` | `false` | Whether the user may select more than one file. |
| `initialDirectory` | `String?` | `null` | Where the dialog should open, when the platform supports it. |
| `source` | `PickerSource` | `PickerSource.auto` | Which native source serves the request; `auto` routes per platform. |

The `type` field is a small enum with six values, and it is the single most important knob because it decides what the user is allowed to see. The `source` field is almost always left at `auto` — the plugin resolves the correct native picker for you, so you rarely set it by hand.

Sources: [file_pick_options.dart](packages/zuraffa_file_picker/lib/src/domain/entities/file_pick_options/file_pick_options.dart#L5-L43), [file_type.dart](packages/zuraffa_file_picker/lib/src/domain/entities/enums/file_type.dart#L2-L22), [picker_source.dart](packages/zuraffa_file_picker/lib/src/domain/entities/enums/picker_source.dart#L9-L21)

A minimal, real call looks like this — the same call the demonstrator app makes when you tap **Pick files**:

```dart
final result = await picker.pickFiles(
  FilePickOptions(type: FileType.image, multiple: true),
);
if (!result.isCanceled) {
  for (final file in result.files) {
    print(file.path); // a readable filesystem path
  }
}
```

Each entry in `result.files` is a `PickedFile` — a typed entity carrying a readable `path`, the `name` shown in the picker, the `size` in bytes, and a best-effort `mimeType`. The bytes are always readable from `path`; the plugin copies picked documents into app-accessible storage so no platform-specific bookkeeping leaks into your code.

Sources: [pick_files_card.dart](packages/zuraffa_file_picker/example/lib/src/pick_files_card.dart#L38-L45), [picked_file.dart](packages/zuraffa_file_picker/lib/src/domain/entities/picked_file/picked_file.dart#L11-L24)

## Operation 2 — `saveFile`: Save a Document and Get Its Path

`saveFile` opens a save dialog (or a create-document flow) and resolves to the **path of the saved document** — a readable snapshot of what was written — or `null` if the user canceled. Where `pickFiles` returns a rich result object, `saveFile` returns a single nullable `String`, because a save operation produces exactly one artifact: one path.

Its option object, `FileSaveOptions`, is deliberately smaller than `FilePickOptions`:

| Field | Type | Default | What it controls |
| --- | --- | --- | --- |
| `fileName` | `String?` | `null` | The suggested file name (the user can still edit it in the dialog). |
| `initialDirectory` | `String?` | `null` | Where the dialog should open, when the platform supports it. |
| `bytes` | `Uint8List?` | `null` | Content to write into the created document. |

The `bytes` field is the interesting one for beginners. If you supply bytes, the plugin writes them into the document the user creates. If you omit `bytes`, an **empty** document is created and its path is still returned — so `saveFile` is useful even when you only want a destination path to write to later yourself.

Sources: [file_save_options.dart](packages/zuraffa_file_picker/lib/src/domain/entities/file_save_options/file_save_options.dart#L4-L21), [file_picker_port.dart](packages/zuraffa_file_picker/lib/src/domain/file_picker_port.dart#L22-L26)

A real call, mirroring the demonstrator's **Save file** panel:

```dart
final path = await picker.saveFile(
  FileSaveOptions(
    fileName: 'zuraffa-report.txt',
    bytes: Uint8List.fromList(utf8.encode('hello from zuraffa')),
  ),
);
if (path != null) {
  print('Saved to $path'); // a readable snapshot path
}
```

Sources: [save_file_card.dart](packages/zuraffa_file_picker/example/lib/src/save_file_card.dart#L33-L43)

## Operation 3 — `pickDirectory`: Choose a Folder

The third operation, `pickDirectory`, is the simplest of the three. It opens a directory picker and resolves to the selected folder's path, or `null` if the user canceled. Crucially, **it has no typed option object at all** — it takes a single optional named parameter, `initialDirectory`, directly:

```dart
final path = await picker.pickDirectory(initialDirectory: '/Users/me/Documents');
if (path != null) {
  print('Chose folder $path');
}
```

This is the asymmetry that trips up newcomers, so it is worth stating plainly: two operations take a typed option object, and one does not. That is not an oversight — it is a deliberate reflection of how much configuration each operation actually needs.

Sources: [file_picker_port.dart](packages/zuraffa_file_picker/lib/src/domain/file_picker_port.dart#L28-L32), [pick_directory_card.dart](packages/zuraffa_file_picker/example/lib/src/pick_directory_card.dart#L36-L61)

## Why the Asymmetry? A Design Note

Beginners often ask why `pickDirectory` doesn't get its own `FilePickDirectoryOptions` class to match the other two. The answer is **proportional design**: an option object earns its existence only when it carries multiple independent knobs. `pickFiles` needs five (type, extensions, multiple, initial directory, source) and `saveFile` needs three (name, initial directory, bytes). `pickDirectory` needs exactly one — where to start — so wrapping it in a class would add ceremony without adding clarity.

The table below makes the contrast explicit and is a useful mental model to carry forward.

| Operation | Input shape | Number of inputs | Return type | Cancellation signal |
| --- | --- | --- | --- | --- |
| `pickFiles` | `FilePickOptions` (typed object) | 5 fields | `FilePickResult` | `result.isCanceled == true` (empty files) |
| `saveFile` | `FileSaveOptions` (typed object) | 3 fields | `String?` | `null` path |
| `pickDirectory` | bare `String? initialDirectory` | 1 named parameter | `String?` | `null` path |

The return types follow the same proportional logic: a single-file save and a single-folder pick each produce one thing, so a nullable `String` suffices; a multi-file pick produces a *list* of rich entities, so it needs a dedicated `FilePickResult` wrapper.

Sources: [file_picker_port.dart](packages/zuraffa_file_picker/lib/src/domain/file_picker_port.dart#L15-L33), [file_pick_options.dart](packages/zuraffa_file_picker/lib/src/domain/entities/file_pick_options/file_pick_options.dart#L5-L12), [file_save_options.dart](packages/zuraffa_file_picker/lib/src/domain/entities/file_save_options/file_save_options.dart#L4-L5)

## How the Service Wraps the Three Operations

In practice you rarely call `FilePickerPort` directly. You call `FilePickerService`, a thin **facade** that forwards all three operations to the port and adds one guardrail. The service exposes the identical three-method shape, so everything on this page applies to it unchanged:

```dart
final picker = FilePickerService(); // defaults to the in-memory adapter
final result = await picker.pickFiles(FilePickOptions(type: FileType.image));
final saved  = await picker.saveFile(FileSaveOptions(fileName: 'a.txt'));
final dir    = await picker.pickDirectory(initialDirectory: '/tmp');
```

The one behavior the service adds is **fail-fast validation** on `pickFiles`: a `FileType.custom` with an empty `allowedExtensions` list is almost certainly a mistake in *your own* wiring, so the service throws a typed error instead of silently opening an unfiltered dialog. `saveFile` and `pickDirectory` carry no such precondition and forward straight through. The mechanics of that typed error are covered in [Typed Validation Errors and Fail-Fast Wiring Mistakes](15-typed-validation-errors-and-fail-fast-wiring-mistakes); the full facade is dissected in [The FilePickerPort Contract and FilePickerService Facade](14-the-filepickerport-contract-and-filepickerservice-facade).

Sources: [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L19-L55), [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L31-L43)

## How Your Options Travel to the Native Side

You do not need the plumbing to use the three operations, but a one-paragraph mental model helps everything click later. Your typed option object is handed to the port, which is fulfilled by an **adapter**. In tests that adapter is the pure-Dart `InMemoryFilePickerAdapter`; on a real device it is a `MethodChannelFilePickerAdapter` that translates each typed field into a stable string key and sends it over a platform channel to the native picker.

That translation is a near one-to-one mapping, which is why the option objects feel so predictable:

| Option field | Wire key | Notes |
| --- | --- | --- |
| `FilePickOptions.type` | `type` | Sent as the enum name. |
| `FilePickOptions.allowedExtensions` | `allowedExtensions` | Copied as a list. |
| `FilePickOptions.multiple` | `multiple` | Boolean. |
| `FilePickOptions.source` | `source` | Sent as the **resolved** source, not `auto`. |
| `FilePickOptions.initialDirectory` | `initialDirectory` | Only sent when non-null. |
| `FileSaveOptions.fileName` / `.bytes` | `fileName` / `bytes` | Only sent when non-null. |
| `pickDirectory` initial dir | `initialDirectory` | Passed straight through. |

The full wire vocabulary and the channel contract are documented in [Wire Vocabulary, MethodChannel Contract, and Safe Fallbacks](18-wire-vocabulary-methodchannel-contract-and-safe-fallbacks); the source-resolution step that turns `auto` into a concrete `document` or `photoLibrary` value is explained in [PickerSourceRouter: The Single Routing Authority](20-pickersourcerouter-the-single-routing-authority).

Sources: [method_channel_file_picker_adapter.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_file_picker_adapter.dart#L36-L69), [file_picker_platform_interface.dart](packages/zuraffa_file_picker_platform_interface/lib/src/file_picker_platform_interface.dart#L6-L42)

## Quick Reference

Use this table as a cheat sheet while you write your first integration. Every row is a complete, valid call.

| I want to… | Call | Typical input | I get back |
| --- | --- | --- | --- |
| Pick one or more files | `pickFiles(FilePickOptions(...))` | `FilePickOptions(type: FileType.image, multiple: true)` | `FilePickResult` (check `isCanceled`, read `files`) |
| Save / create a document | `saveFile(FileSaveOptions(...))` | `FileSaveOptions(fileName: 'a.txt', bytes: ...)` | `String?` path (`null` = canceled) |
| Choose a folder | `pickDirectory(...)` | `initialDirectory: '/tmp'` (optional) | `String?` path (`null` = canceled) |

Sources: [file_picker_port.dart](packages/zuraffa_file_picker/lib/src/domain/file_picker_port.dart#L15-L33), [file_pick_options.dart](packages/zuraffa_file_picker/lib/src/domain/entities/file_pick_options/file_pick_options.dart#L5-L12), [file_save_options.dart](packages/zuraffa_file_picker/lib/src/domain/entities/file_save_options/file_save_options.dart#L4-L15)

## Where to Go Next

You now know the three operations and their inputs. The natural next step is to understand what happens when the user changes their mind — how an empty result and a `null` path let you handle cancellation as an ordinary branch rather than an error. Continue to [Cancellation Is a Value: Empty Results and Null Paths](4-cancellation-is-a-value-empty-results-and-null-paths).

From there, the `type` and `allowedExtensions` fields on `FilePickOptions` deserve their own focused treatment, because choosing them well is what makes a picker feel right to your users: read [Choosing a File Type Filter and Extension List](5-choosing-a-file-type-filter-and-extension-list). When you are ready to see how the three operations are fulfilled behind the contract, jump to [The FilePickerPort Contract and FilePickerService Facade](14-the-filepickerport-contract-and-filepickerservice-facade).