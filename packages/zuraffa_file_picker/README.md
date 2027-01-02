# zuraffa_file_picker

Typed file picking for the [Zuraffa](https://pub.dev/packages/zuraffa_core)
v8 ecosystem: a pure-Dart `FilePickerPort` (pick files / save file / pick
directory) with an in-memory default adapter, so picker flows test
without a platform. Platform adapters
(`zuraffa_file_picker_android/ios/macos`) implement the port as
federated siblings — add one and the real OS picker is wired
automatically at startup.

## Usage

```dart
final picker = FilePickerService();

// Pick files (empty result = user canceled). context is required (from
// package:zuraffa_core).
final result = await picker.pickFiles(
  FilePickOptions(type: FileType.image, multiple: true),
  ZfaContext.root(),
);
result.fold(
  (picked) {
    if (!picked.isCanceled) {
      for (final file in picked.files) {
        print('${file.name} (${file.size} bytes) at ${file.path}');
      }
    }
  },
  (failure) => print('picker failed: ${failure.message}'),
);

// Save a file (null = user canceled).
final saved = await picker.saveFile(
  FileSaveOptions(fileName: 'report.pdf', bytes: pdfBytes),
  ZfaContext.root(),
);

// Pick a directory (null = user canceled).
final directory = await picker.pickDirectory(context: ZfaContext.root());
```

Every operation answers the kernel's typed `Result`: an `Ok` with the
picked value, or an `Err` carrying an `AppFailure` the platform boundary
mapped from the native error. Cancellation is never a failure.

## Composition

`FilePickerModule` is the Zuraffa v8 `ZfaModule` for this capability:
constructor-injected ports, entity-descriptor registration, and an
ordered lifecycle. No service locator.

```dart
final module = FilePickerModule(port: InMemoryFilePickerAdapter());
final service = module.service; // the same port, app-facing
```

## Testing

The default `InMemoryFilePickerAdapter` scripts outcomes:

```dart
final adapter = InMemoryFilePickerAdapter()
  ..setNextPickResult(FilePickResult(files: [PickedFile(path: '/tmp/a.png', name: 'a.png', size: 12)]));
final picker = FilePickerService(port: adapter);
```

This package is the foundation layer; see
[`zuraffa_file_picker_platform_interface`](../zuraffa_file_picker_platform_interface/)
for the channel protocol and the platform packages for the native
implementations.
