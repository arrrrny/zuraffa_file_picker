This page takes a developer from an empty `pubspec.yaml` to a working `pickFiles` call in three verifiable steps: add the dependencies, register the picker stack onto GetIt, and invoke the `FilePickerService` facade. It deliberately stops at the first successful pick — the deeper mechanics of each operation, the platform channel protocol, and native internals live on their own catalog pages linked at the end. Every snippet here is drawn verbatim from the shipped source and the demonstrator app, so you can copy it and expect it to compile against the current fleet version, **7.6.1**.

## What You Are Installing
`zuraffa_file_picker` is a **federated plugin family**, not a single package. The app-facing package (`zuraffa_file_picker`) is pure Dart and always present; the platform siblings (`_android`, `_ios`, `_macos`) are optional and only needed for the platforms you actually ship. This design has one important consequence for beginners: if you add only the app-facing package, the picker still works — it just answers with the in-memory simulator instead of a real OS dialog, which is exactly what you want in unit tests.

The mental model is a contract-and-adapters split. You program against `FilePickerPort` and its typed entities; a platform package, when present, silently swaps in the real implementation at startup. The diagram below shows how the pieces you install relate, with the app-facing package at the center and the optional federated siblings feeding the port factory.

```mermaid
graph TD
    App["Your Flutter App"] -->|depends on| Core["zuraffa_file_picker<br/>(pure Dart, always)"]
    Core --> Port["FilePickerPort<br/>pickFiles / saveFile / pickDirectory"]
    Core --> Service["FilePickerService<br/>facade + validation"]
    Android["zuraffa_file_picker_android<br/>(optional)"] -.->|registerWith sets factory| Port
    IOS["zuraffa_file_picker_ios<br/>(optional)"] -.->|registerWith sets factory| Port
    MacOS["zuraffa_file_picker_macos<br/>(optional)"] -.->|registerWith sets factory| Port
    Port -.->|no sibling registered| Sim["InMemoryFilePickerAdapter<br/>(default fallback)"]
```

Sources: [zuraffa_file_picker.dart](packages/zuraffa_file_picker/lib/zuraffa_file_picker.dart#L1-L35), [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L57-L98)

## Step 1 — Add the Dependencies
Add the app-facing package to your app's `pubspec.yaml`, then add one federated sibling for each platform you ship. The versions below match the current fleet release; the whole family is mono-versioned, so they always move together.

```yaml
dependencies:
  zuraffa_file_picker: ^7.6.1
  # Register the federated adapter for each platform you ship (these give
  # the real OS picker; omit them and the in-memory simulator answers).
  zuraffa_file_picker_android: ^7.6.1
  zuraffa_file_picker_ios: ^7.6.1
  zuraffa_file_picker_macos: ^7.6.1
```

The table below summarizes what each dependency contributes and whether you can safely omit it. The key insight for a beginner is the last row: the simulator is not a test-only afterthought, it is the **default** that keeps your app (and its tests) platform-free until a real adapter registers.

| Dependency | Role | Omit it when… |
| --- | --- | --- |
| `zuraffa_file_picker` | App-facing API: `FilePickerPort`, `FilePickerService`, typed entities, in-memory default | Never — this is the package you import |
| `zuraffa_file_picker_android` | Storage Access Framework adapter (min SDK 23) | You don't ship Android |
| `zuraffa_file_picker_ios` | `UIDocumentPicker` + `PHPicker` adapter (iOS 14+) | You don't ship iOS |
| `zuraffa_file_picker_macos` | `NSOpenPanel` / `NSSavePanel` adapter (macOS 11+) | You don't ship macOS |
| `InMemoryFilePickerAdapter` (built in) | Scripted pure-Dart default | Never — it is the fallback when no sibling registers |

Sources: [pubspec.yaml](packages/zuraffa_file_picker/pubspec.yaml#L1-L15), [README.md](README.md#L40-L64), [zuraffa_file_picker_android.dart](packages/zuraffa_file_picker_android/lib/zuraffa_file_picker_android.dart#L1-L14)

## Step 2 — Register the Stack on GetIt
Registration is a single function call. `registerFilePickerDependencies` wires three lazy singletons onto your GetIt instance — the `FilePickerPort`, the `FilePickerService`, and the `PickFilesUseCase` — all sharing the same port. Because the registration is lazy, nothing is constructed until you first resolve it, and the port it resolves is the platform adapter if a sibling registered one, or the in-memory default otherwise.

```dart
import 'package:zuraffa/zuraffa.dart' show GetIt;
import 'package:zuraffa_file_picker/zuraffa_file_picker.dart';

void main() {
  final getIt = GetIt.instance;
  registerFilePickerDependencies(getIt);
  final picker = getIt<FilePickerService>();
  // ... use `picker` ...
}
```

What happens under the hood is worth understanding once, because it explains why the same code runs against the real OS picker in production and the simulator in tests without any branching. When a platform sibling's `registerWith()` runs at app startup, it calls `setPlatformFilePickerPortFactory`, installing a factory that builds the real method-channel adapter. Your registration then resolves the port through that factory. The flow below traces that resolution path.

```mermaid
flowchart TD
    Start["registerFilePickerDependencies(getIt)"] --> Reg["Register FilePickerPort (lazy)"]
    Reg --> Resolve{"First getIt<FilePickerService>()"}
    Resolve --> Factory{"Platform factory set?"}
    Factory -->|Yes, sibling registered| Real["MethodChannelFilePickerAdapter<br/>(real OS picker)"]
    Factory -->|No sibling| Sim["InMemoryFilePickerAdapter<br/>(simulator)"]
    Real --> Service["FilePickerService wraps the port"]
    Sim --> Service
```

If you want to bypass the factory entirely — for a test, or to inject a custom port — pass it explicitly and it wins over every default: `registerFilePickerDependencies(getIt, port: myAdapter)`.

Sources: [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L80-L98), [zuraffa_file_picker_android.dart](packages/zuraffa_file_picker_android/lib/zuraffa_file_picker_android.dart#L8-L13), [file_picker_test.dart](packages/zuraffa_file_picker/test/file_picker_test.dart#L224-L253)

## Step 3 — Pick Your First File
With the service resolved, picking a file is one `await`. The `FilePickerService.pickFiles` method takes a typed `FilePickOptions` and returns a `FilePickResult`. The single most important thing to internalize as a beginner is that **cancellation is a value, not an error** — a dismissed dialog resolves to an empty result whose `isCanceled` getter is `true`, so you branch on it rather than wrapping the call in `try/catch`.

```dart
final picker = getIt<FilePickerService>();

final result = await picker.pickFiles(
  FilePickOptions(type: FileType.image),
);

if (result.isCanceled) {
  // The user dismissed the picker — a normal outcome, not a failure.
  return;
}

final file = result.files.first;
print('Picked ${file.name} (${file.size} bytes) at ${file.path}');
```

The `FilePickOptions` constructor is fully defaulted, so `const FilePickOptions()` picks any file with no filter. The most commonly tuned parameters are summarized below; the full surface (including `source` routing and extension semantics) is covered on the dedicated options page linked at the end.

| Parameter | Default | What it does |
| --- | --- | --- |
| `type` | `FileType.any` | The filter: `any`, `media`, `image`, `video`, `audio`, or `custom` |
| `allowedExtensions` | `[]` | Extensions for `custom` (no dot, e.g. `['pdf']`); required non-empty for `custom` |
| `multiple` | `false` | Whether the user may select more than one file |
| `initialDirectory` | `null` | Where the dialog opens, when the platform supports it |
| `source` | `PickerSource.auto` | Which native source serves the request (auto-routed per platform) |

Each returned `PickedFile` carries a readable filesystem `path`, the `name`, the `size` in bytes, and a best-effort `mimeType` that may be `null`. The path is always app-readable — the platform adapters copy picked documents into accessible storage, so no content-URI or security-scoped bookkeeping leaks into your code.

Sources: [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L26-L43), [file_pick_result.dart](packages/zuraffa_file_picker/lib/src/domain/entities/file_pick_result/file_pick_result.dart#L1-L19), [file_pick_options.dart](packages/zuraffa_file_picker/lib/src/domain/entities/file_pick_options/file_pick_options.dart#L1-L44), [picked_file.dart](packages/zuraffa_file_picker/lib/src/domain/entities/picked_file/picked_file.dart#L1-L24)

## One Complete, Copy-Pasteable Example
The snippet below is the entire journey in a single file — the same shape the shipped example app uses in its `main()`. It registers the stack, resolves the service, and picks an image, handling cancellation as a plain branch.

```dart
import 'package:zuraffa/zuraffa.dart' show GetIt;
import 'package:zuraffa_file_picker/zuraffa_file_picker.dart';

Future<void> pickAnImage() async {
  final getIt = GetIt.instance;
  registerFilePickerDependencies(getIt);
  final picker = getIt<FilePickerService>();

  final result = await picker.pickFiles(
    FilePickOptions(type: FileType.image, multiple: true),
  );

  if (result.isCanceled) {
    print('User dismissed the picker.');
    return;
  }

  for (final file in result.files) {
    print('${file.name} · ${file.size} bytes · ${file.mimeType ?? "unknown"}');
  }
}
```

Sources: [main.dart](packages/zuraffa_file_picker/example/lib/main.dart#L1-L20), [zuraffa_file_picker.dart](packages/zuraffa_file_picker/lib/zuraffa_file_picker.dart#L14-L20)

## Verify It Works Without a Platform
You do not need an emulator to confirm your wiring is correct. Because the default port is the in-memory adapter, calling `pickFiles` with no sibling registered resolves to a canceled result — a clean, exception-free outcome that proves the whole stack is wired. To stage a real-looking result in a test, script the adapter before the call:

```dart
final adapter = InMemoryFilePickerAdapter()
  ..setNextPickResult(FilePickResult(files: [
    PickedFile(path: '/tmp/a.png', name: 'a.png', size: 128),
  ]));
final picker = FilePickerService(port: adapter);

final result = await picker.pickFiles(const FilePickOptions());
expect(result.files.single.name, 'a.png'); // passes with no platform
```

This is exactly the pattern the package's own behavioral suite uses, and it is why the demonstrator app can run every flow — including cancellation and files a real dialog would never hand you — in a headless widget test.

Sources: [in_memory_file_picker_adapter.dart](packages/zuraffa_file_picker/lib/src/data/file_picker/in_memory_file_picker_adapter.dart#L6-L62), [file_picker_test.dart](packages/zuraffa_file_picker/test/file_picker_test.dart#L84-L102), [README.md](packages/zuraffa_file_picker/example/README.md#L1-L18)

## Troubleshooting the First Run
The two failures beginners hit first are a missing native half and a mis-typed filter. The table below maps the symptom to its cause and fix; both are surfaced verbatim by the demonstrator's error banner, so you can read the exact failure rather than guessing.

| Symptom | Cause | Fix |
| --- | --- | --- |
| Picker "works" but always returns canceled on a device | No platform sibling in `pubspec.yaml`, so the in-memory default answers | Add the `_android` / `_ios` / `_macos` package for the platform you run |
| `ZuraffaPlatformException: missing_allowed_extensions` | `FileType.custom` with an empty `allowedExtensions` | Supply extensions, e.g. `FilePickOptions(type: FileType.custom, allowedExtensions: ['pdf'])` |
| A `channel-error` / `MissingPluginException` at runtime | The app-facing package is present but the native platform half didn't register | Confirm the sibling is a dependency and the app was rebuilt after adding it |

The `missing_allowed_extensions` guard is a deliberate **fail-fast** design choice: a typo in your own picker wiring should throw immediately rather than open an unfiltered dialog. It is thrown by the service before the port is ever reached.

Sources: [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L31-L43), [file_picker_home.dart](packages/zuraffa_file_picker/example/lib/src/file_picker_home.dart#L118-L149), [README.md](packages/zuraffa_file_picker/example/README.md#L20-L28)

## Where to Go Next
You now have a working pick. The catalog continues outward from here, and the following progression matches how the concepts build on one another:

- [The Three Picker Operations and Their Typed Option Objects](3-the-three-picker-operations-and-their-typed-option-objects) — go beyond `pickFiles` to `saveFile` and `pickDirectory`, and see every option field explained.
- [Cancellation Is a Value: Empty Results and Null Paths](4-cancellation-is-a-value-empty-results-and-null-paths) — deepen the "cancellation is not an error" model you just used.
- [Choosing a File Type Filter and Extension List](5-choosing-a-file-type-filter-and-extension-list) — master `FileType` and `allowedExtensions`, including the `custom` guard.
- [Android Onboarding: No Permissions, Minimum SDK 23](6-android-onboarding-no-permissions-minimum-sdk-23), [iOS Onboarding: iOS 14+ With No Permission Strings](7-ios-onboarding-ios-14-with-no-permission-strings), and [macOS Onboarding: Sandbox Entitlements for User-Selected Files](8-macos-onboarding-sandbox-entitlements-for-user-selected-files) — the per-platform setup so the real OS picker works on device.
- [Running the Demonstrator App in Live and Simulator Modes](9-running-the-demonstrator-app-in-live-and-simulator-modes) — see every operation exercised by the shipped example app.