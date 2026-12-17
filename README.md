<!-- ZURAFFA-LAUNCH-PROMO (valid until Dec 1, 2026) -->
## 🦒 [Zuraffa Browser](https://zuraffa.com) — now live

<div align="center">
  <a href="https://zuraffa.com"><img src="https://zuraffa.com/img/zuraffa-browser-home.jpg" alt="Zuraffa Browser — 10 Browsers. One window." width="800"></a>
</div>

**[Zuraffa Browser](https://zuraffa.com)** — the multi-tasking browser for AI agents & humans — is live on the [Mac App Store](https://apps.apple.com/app/id6811352058).

🎁 **Launch offer: 6 months free with code `ZURAFFA`** — no credit card, no subscription, no payment. Redeem in-app until **Dec 1, 2026**.

---

# zuraffa_file_picker — monorepo

Typed file picking (pick files / save file / pick directory) for the
Zuraffa ecosystem, behind a pure-Dart `FilePickerPort` with federated
platform adapters. Built on the
[Zuraffa v8 kernel](https://pub.dev/packages/zuraffa_core).

## Platform support

| Platform | Status | Implementation |
| -------- | ------ | -------------- |
| Android  | ✅ full | Storage Access Framework — `zuraffa_file_picker_android` |
| iOS      | ✅ full | `UIDocumentPickerViewController` (document source) + `PHPickerViewController` (photo-library source, `media`/`image`/`video`) — `zuraffa_file_picker_ios` (iOS 14+) |
| macOS    | ✅ full | `NSOpenPanel` / `NSSavePanel` — `zuraffa_file_picker_macos` (macOS 11+) |
| Anywhere | ✅ dev/tests | In-memory simulator — `InMemoryFilePickerAdapter`, the pure-Dart default until a platform adapter registers |

## Packages

| Package | Description |
| --- | --- |
| [`packages/zuraffa_file_picker`](packages/zuraffa_file_picker/) | App-facing package: `FilePickerPort`, `FilePickerService`, typed picked-file entities + use case |
| [`packages/zuraffa_file_picker_platform_interface`](packages/zuraffa_file_picker_platform_interface/) | MethodChannel protocol + `FilePickerPort` bridge |
| [`packages/zuraffa_file_picker_android`](packages/zuraffa_file_picker_android/) | Android implementation (Storage Access Framework) |
| [`packages/zuraffa_file_picker_ios`](packages/zuraffa_file_picker_ios/) | iOS implementation (UIDocumentPickerViewController + PHPickerViewController photo library) |
| [`packages/zuraffa_file_picker_macos`](packages/zuraffa_file_picker_macos/) | macOS implementation (NSOpenPanel / NSSavePanel) |

## Getting started

```yaml
dependencies:
  zuraffa_file_picker: ^8.0.0-dev.47
  # Register the federated adapter for each platform you ship (these give
  # the real OS picker; omit them and the in-memory simulator answers).
  zuraffa_file_picker_android: ^8.0.0-dev.47
  zuraffa_file_picker_ios: ^8.0.0-dev.47
  zuraffa_file_picker_macos: ^8.0.0-dev.47
```

```dart
final picker = FilePickerService();

final picked = await picker.pickFiles(FilePickOptions(type: FileType.image));
picked.fold(
  (result) {
    if (!result.isCanceled) print(result.files.first.path);
  },
  (failure) => print('picker failed: ${failure.message}'),
);
final saved = await picker.saveFile(const FileSaveOptions(fileName: 'out.png'));
final directory = await picker.pickDirectory();
```

Every operation answers a typed `Result` (`Ok` value or `Err` `AppFailure`);
dismissal is an empty result / null path, never an exception. `FilePickerModule`
is the `ZfaModule` that composes the capability with constructor-injected ports.

The app-facing package ships a full-featured demonstrator app —
[`packages/zuraffa_file_picker/example`](packages/zuraffa_file_picker/example/):
every port operation against the real OS pickers or the in-memory
simulator, with a flow log, verbatim error banner, and executable-documentation
widget tests. Run it with `flutter run` from that directory.

## Adoption status

Healthy but unconsumed: no app consumes this package today. zik_zak removed
it from its pubspec on 2026-10-11 — it was declared but never imported, so
the app reads none of its API. The package remains first-class in the fleet:
mono-released at the family version (7.3.0), exercised by CI on every push
(analyze + test per federated member), and publish-verified before any
release.

Re-adoption into zik_zak is justified when an app feature needs typed file
picking behind the Zuraffa port/adapter architecture. That is a small move:
add the package (and the platform adapters you ship) back to the app's
pubspec at the current fleet version, construct a `FilePickerService()` (or a
`FilePickerModule` with an injected port), and the in-memory default keeps the
app's own tests platform-free.

Publish from each package directory (`packages/<name>`); the federated
siblings depend on each other via hosted dependencies. Releases ship only
through the fleet mono bump — see [`PUBLISH.md`](PUBLISH.md).

See [`specs/`](specs/) for the spec-driven development records.
