When you open a file picker, the user has exactly two ways to leave it: they pick something, or they change their mind and dismiss it. Most libraries treat "changed their mind" as an error you must catch, which forces every caller to wrap a normal interaction in a `try`/`catch`. This package makes a deliberate architectural decision instead: **dismissing the picker is an ordinary return value, not an exception**. This page explains what that value looks like for each of the three picker operations, how to branch on it cleanly, and how that "nothing happened" signal travels safely from the native dialog all the way back to your Dart code. By the end you will know exactly what to check after every picker call and why you never need a `catch` block just to handle a user who backed out.

Sources: [file_pick_result.dart](packages/zuraffa_file_picker/lib/src/domain/entities/file_pick_result/file_pick_result.dart#L3-L19), [spec.md](specs/001-file-picker-port/spec.md#L13-L16)

## The One Rule: Nothing Is Returned, Not Thrown

The entire cancellation model rests on a single value object, `FilePickResult`. It wraps a list of picked files and exposes one boolean, `isCanceled`, which is simply "the list is empty." There is a ready-made constant, `FilePickResult.canceled`, so you never have to construct the empty case yourself. Because an empty result is a perfectly valid object, the picker flow completes normally whether the user picked a file or walked away.

```dart
class FilePickResult {
  const FilePickResult({this.files = const []});

  /// The result of a dismissed picker.
  static const FilePickResult canceled = FilePickResult();

  final List<PickedFile> files;

  /// Whether the user dismissed the picker without picking anything.
  bool get isCanceled => files.isEmpty;
}
```

The two operations that return a single path rather than a list express the same idea with `null`. `saveFile` returns the saved document's path or `null`; `pickDirectory` returns the chosen directory or `null`. In every case the contract is identical: absence of a thing is communicated as an empty value, never as a thrown error.

Sources: [file_pick_result.dart](packages/zuraffa_file_picker/lib/src/domain/entities/file_pick_result/file_pick_result.dart#L8-L19), [file_picker_port.dart](packages/zuraffa_file_picker/lib/src/domain/file_picker_port.dart#L13-L33)

## The Three Operations and Their "Nothing" Shapes

The `FilePickerPort` contract defines three operations, and each has its own representation of "the user did not choose anything." The table below is the complete reference you need after any picker call.

| Operation | Returns on success | Returns on dismissal | How to detect dismissal |
|---|---|---|---|
| `pickFiles` | `FilePickResult` with one or more files | `FilePickResult.canceled` (empty list) | `result.isCanceled` |
| `saveFile` | `String` path of the saved file | `null` | `path == null` |
| `pickDirectory` | `String` directory path | `null` | `path == null` |

Notice the shape follows the return type: a list-returning operation uses an *empty list*, while path-returning operations use *null*. This is not an inconsistency; it is the natural "zero value" of each type, which keeps the API predictable and easy to reason about.

Sources: [file_picker_port.dart](packages/zuraffa_file_picker/lib/src/domain/file_picker_port.dart#L15-L33), [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L45-L54)

## Handling It in Your Code: A Branch, Not a Catch

Because dismissal is a value, your calling code reads as a plain decision. You call the picker, then check the result. There is no exception to intercept, so the "user backed out" path sits right next to the "user picked a file" path in the same function, visually obvious and impossible to forget.

```dart
// The user changed their mind — handled inline, no try/catch.
final result = await picker.pickFiles(
  const FilePickOptions(type: FileType.image),
);
if (result.isCanceled) {
  return; // nothing to do; this is a normal outcome
}
final image = result.files.single;

// Path-returning operations use a null check.
final savedPath = await picker.saveFile(const FileSaveOptions(fileName: 'out.pdf'));
if (savedPath == null) return;
```

The service layer preserves this exactly. `FilePickerService.saveFile` and `pickDirectory` are thin pass-throughs that return `null` on dismissal, so the value semantics survive from the port all the way to your widget code without any translation.

Sources: [file_picker_service.dart](packages/zuraffa_file_picker/lib/src/file_picker_service.dart#L26-L54), [file_pick_result.dart](packages/zuraffa_file_picker/lib/src/domain/entities/file_pick_result/file_pick_result.dart#L11-L18)

## The Journey of a "Nothing" Value, End to End

The reason this works so cleanly is that every layer agrees on the same convention. The diagram below follows a single dismissed picker from the operating system dialog back to your Dart branch. The prerequisite to reading it is simply knowing the four layers: the **native plugin** (Kotlin/Swift) drives the OS dialog, the **MethodChannel** carries the result as a wire value, the **platform adapter** converts wire data into domain objects, and your code consumes the **domain result**.

```mermaid
flowchart TD
    A["User dismisses the OS dialog"] --> B["Native plugin returns null<br/>(result.success(null) / result(nil))"]
    B --> C["MethodChannel carries null<br/>over 'zuraffa_file_picker'"]
    C --> D{"Which operation?"}
    D -->|pickFiles| E["Adapter: null -> FilePickResult.canceled"]
    D -->|saveFile / pickDirectory| F["Adapter passes null straight through"]
    E --> G["Your code: result.isCanceled == true"]
    F --> H["Your code: path == null"]
```

The native side produces the `null`. On Android, a result code other than `RESULT_OK` (or a missing intent) resolves the pending call with `result.success(null)`. On iOS, the delegate method `documentPickerWasCancelled` calls `result?(nil)`, and an empty photo-library result set is treated the same way. On macOS, a dismissed save or open panel resolves `result(nil)`. In every case the native layer speaks one language: dismissal equals null.

Sources: [ZuraffaFilePickerPlugin.kt](packages/zuraffa_file_picker_android/android/src/main/kotlin/com/zuraffa/file_picker/ZuraffaFilePickerPlugin.kt#L184-L216), [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L259-L277), [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_macos/macos/Classes/SwiftZuraffaFilePickerPlugin.swift#L55-L122)

## Where Null Becomes a Domain Value

The conversion from wire `null` to a domain value happens in one place: `MethodChannelFilePickerAdapter`. For `pickFiles`, if the platform returns `null`, the adapter substitutes `FilePickResult.canceled`; otherwise it maps each descriptor into a `PickedFile`. For `saveFile` and `pickDirectory`, the `null` is forwarded unchanged. This single adapter is the seam where the wire protocol's "nothing" becomes the domain's "empty result or null path," so the rest of the app only ever sees values.

```dart
final descriptors = await platform.pickFiles({ /* ...options... */ });
if (descriptors == null) return FilePickResult.canceled;
return FilePickResult(
  files: [for (final descriptor in descriptors) _toPickedFile(descriptor)],
);
```

The platform interface documents this contract explicitly, and even ships a `DefaultZuraffaFilePickerPlatform` whose every method returns `null`. That default is why the whole stack is safe to depend on before any real platform package has loaded — a missing platform simply reads as "the user dismissed everything," never as a crash.

Sources: [method_channel_file_picker_adapter.dart](packages/zuraffa_file_picker_platform_interface/lib/src/method_channel_file_picker_adapter.dart#L35-L69), [file_picker_platform_interface.dart](packages/zuraffa_file_picker_platform_interface/lib/src/file_picker_platform_interface.dart#L28-L91)

## Dismissal Is a Value — Real Failures Still Throw

A subtle but important boundary keeps this model honest: only a *genuine dismissal* becomes the empty value. A real failure is still reported as an error. The clearest example is the iOS photo-library flow, where the code deliberately distinguishes "the user dismissed the picker" from "the user picked items but every file failed to copy." The first resolves `nil` (cancellation as a value); the second throws a `copy_failed` error, because reporting an empty result there would falsely tell Dart the user canceled when they actually chose files.

```swift
// Dismissal and total copy failure are different states: the
// user demonstrably picked items here, so an empty result —
// which Dart reads as `isCanceled` — would lie about that.
if delivered.isEmpty {
    result(FlutterError(code: "copy_failed", /* ... */))
    return
}
result(delivered)
```

This is the guardrail that makes "cancellation is a value" trustworthy rather than sloppy: the empty/null value is reserved exclusively for the user changing their mind, so when you see `isCanceled == true` you can rely on it meaning exactly that. Genuine problems — a detached Android activity, an unmappable directory, a failed copy — still surface as typed errors you can catch and report.

Sources: [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L315-L331), [ZuraffaFilePickerPlugin.kt](packages/zuraffa_file_picker_android/android/src/main/kotlin/com/zuraffa/file_picker/ZuraffaFilePickerPlugin.kt#L237-L253)

## Two Different "Cancellations" — Do Not Confuse Them

Beginners often conflate two things that both use the word "cancel." They live at different layers and behave in opposite ways, so keeping them separate is essential.

| | Picker dismissal | `CancelToken` cancellation |
|---|---|---|
| What it is | The user closed the OS dialog | A programmatic signal to abort an async operation |
| Where it lives | The domain result (`FilePickResult` / `null` path) | The `PickFilesUseCase.execute` call |
| How it behaves | A normal return value | Throws `CancelledException` |
| How you handle it | `if (result.isCanceled)` or `path == null` | `try`/`catch` on `CancelledException` |
| Typical cause | User changed their mind | Your app navigated away, a timeout fired |

The `CancelToken` is checked once, at the very start of the use case, before the picker is even opened. It is the framework-level "abort this work" mechanism, and it is intentionally an exception because it interrupts an in-flight operation rather than reporting a completed one. The picker-dismissal value, by contrast, is the *result* of a completed operation. When in doubt: dismissal is a value you branch on; token cancellation is an exception you catch.

Sources: [pick_files_usecase.dart](packages/zuraffa_file_picker/lib/src/domain/usecases/pick_files_usecase.dart#L15-L22), [file_picker_test.dart](packages/zuraffa_file_picker/test/file_picker_test.dart#L214-L221)

## Seeing It Without a Platform

The in-memory adapter makes the whole cancellation model testable in pure Dart, with no phone or simulator. By default it reports "canceled" for every operation — an empty result for `pickFiles` and `null` for the path operations — which means production code paths run headless and tests start from the dismissed state. You then *script* the outcome you want to simulate, one call at a time, and the next call reverts to canceled.

```dart
final adapter = InMemoryFilePickerAdapter();
// Default: everything is "user canceled".
expect((await adapter.pickFiles(const FilePickOptions())).isCanceled, isTrue);
expect(await adapter.saveFile(const FileSaveOptions()), isNull);

// Script a successful pick, then it cancels again on the next call.
adapter.setNextPickResult(FilePickResult(files: [_file('a.png')]));
expect((await adapter.pickFiles(const FilePickOptions())).files.single.name, 'a.png');
expect((await adapter.pickFiles(const FilePickOptions())).isCanceled, isTrue);
```

The test suites lock this behavior down at both ends: the domain suite asserts the empty-result and null-path semantics, and the platform-interface suite asserts that a wire `null` becomes `FilePickResult.canceled` and that the default fallback returns `null` for all three operations. Together they guarantee the "nothing is a value" contract cannot silently regress.

Sources: [in_memory_file_picker_adapter.dart](packages/zuraffa_file_picker/lib/src/data/file_picker/in_memory_file_picker_adapter.dart#L6-L82), [file_picker_test.dart](packages/zuraffa_file_picker/test/file_picker_test.dart#L84-L102), [method_channel_port_test.dart](packages/zuraffa_file_picker_platform_interface/test/method_channel_port_test.dart#L90-L107)

## Where to Go Next

Now that cancellation holds no fear for you, the natural next step is choosing what the picker should actually let the user select. Continue to [Choosing a File Type Filter and Extension List](5-choosing-a-file-type-filter-and-extension-list) to see how `FileType` and `allowedExtensions` shape the dialog. If you want the complete map of the three operations and their option objects first, revisit [The Three Picker Operations and Their Typed Option Objects](3-the-three-picker-operations-and-their-typed-option-objects). And when you are ready to see how the empty-result convention is enforced by the framework's use-case layer, read [PickFilesUseCase and Cancellation Tokens](17-pickfilesusecase-and-cancellation-tokens).