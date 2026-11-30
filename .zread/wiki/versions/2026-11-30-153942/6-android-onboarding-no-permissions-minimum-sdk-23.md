Android is the platform where file picking is genuinely frictionless: the plugin ships an **empty permission surface** and asks only for **Android 6.0 (API 23)** or newer. This page walks a first-time Android integrator from an empty `pubspec.yaml` to a working picker, explains *why* no storage permission is ever requested, and shows exactly what the native side does with the documents the user selects. Everything here is verified against the shipped source — there is no configuration you must add to `AndroidManifest.xml`, and no runtime permission prompt your users will ever see.

Sources: [AndroidManifest.xml](packages/zuraffa_file_picker_android/android/src/main/AndroidManifest.xml#L1-L8), [build.gradle](packages/zuraffa_file_picker_android/android/build.gradle#L26-L42)

## Why There Are No Permissions

The single most surprising fact about this plugin is what is *absent*: the plugin's own manifest declares no `<uses-permission>` entries at all. The file contains only an explanatory comment stating that the system document picker (Storage Access Framework) needs no storage permission, because access to the documents the user picks is granted through the returned URIs. This is the defining architectural property of the Android integration and the reason onboarding is a two-line dependency change rather than a permissions negotiation.

Sources: [AndroidManifest.xml](packages/zuraffa_file_picker_android/android/src/main/AndroidManifest.xml#L1-L8)

The mechanism that makes this possible is the **Storage Access Framework (SAF)**. Instead of requesting broad `READ_EXTERNAL_STORAGE` or `WRITE_EXTERNAL_STORAGE` access, the plugin launches the system picker with `ACTION_OPEN_DOCUMENT`, `ACTION_CREATE_DOCUMENT`, or `ACTION_OPEN_DOCUMENT_TREE`. The operating system itself mediates access: when the user selects a document, Android hands back a content URI that grants the app temporary, scoped read (and, for created documents, write) access to precisely that one item — nothing more. Because the grant is per-document and user-initiated, no manifest permission is required and no runtime dialog is shown.

Sources: [ZuraffaFilePickerPlugin.kt](packages/zuraffa_file_picker_android/android/src/main/kotlin/com/zuraffa/file_picker/ZuraffaFilePickerPlugin.kt#L19-L28), [ZuraffaFilePickerPlugin.kt](packages/zuraffa_file_picker_android/android/src/main/kotlin/com/zuraffa/file_picker/ZuraffaFilePickerPlugin.kt#L107-L165)

A subtle but important consequence is that the plugin never returns a raw content URI to your Dart code. Content URIs are only readable while the granting activity is alive and scoped to that provider; they are not stable filesystem paths. To give you a path that behaves like an ordinary file, the plugin **copies every picked document into the app's cache directory** and returns that snapshot's absolute path instead. This is why the returned descriptor always carries a readable filesystem path with no permission of any kind attached to it.

Sources: [ZuraffaFilePickerPlugin.kt](packages/zuraffa_file_picker_android/android/src/main/kotlin/com/zuraffa/file_picker/ZuraffaFilePickerPlugin.kt#L258-L301), [README.md](packages/zuraffa_file_picker_android/README.md#L19-L22)

The diagram below shows the end-to-end path a picked file takes, from the user's tap to a readable path in your Dart code. Read it top-to-bottom: the Dart call crosses the MethodChannel into Kotlin, the system picker returns a URI, and the plugin copies that URI's content into cache before replying.

```mermaid
flowchart TD
    A["Your Dart code<br/>picker.pickFiles(...)"] --> B["MethodChannel<br/>'zuraffa_file_picker'"]
    B --> C["Kotlin plugin<br/>ACTION_OPEN_DOCUMENT"]
    C --> D["System document picker<br/>(no permission prompt)"]
    D -->|"user selects a document"| E["Content URI<br/>(scoped, temporary grant)"]
    E --> F["Copy into app cache<br/>cacheDir/zuraffa_file_picker"]
    F --> G["Readable file path<br/>+ name, size, mimeType"]
    G --> B
    B --> A
    D -->|"user dismisses"| H["null result<br/>(cancellation is a value)"]
    H --> B
```

Sources: [ZuraffaFilePickerPlugin.kt](packages/zuraffa_file_picker_android/android/src/main/kotlin/com/zuraffa/file_picker/ZuraffaFilePickerPlugin.kt#L184-L210), [ZuraffaFilePickerPlugin.kt](packages/zuraffa_file_picker_android/android/src/main/kotlin/com/zuraffa/file_picker/ZuraffaFilePickerPlugin.kt#L291-L301)

## Minimum SDK and Build Requirements

The Android requirement is deliberately modest. The plugin's `build.gradle` sets `minSdk = 23`, which corresponds to **Android 6.0 Marshmallow**, and compiles against `compileSdk = 35` with Java 17 source/target compatibility and a Kotlin `jvmTarget` of 17. In practice this means any app targeting Android 6.0 or newer can adopt the picker without raising its floor, and the plugin brings its own Kotlin 2.1.0 toolchain so you do not have to configure one.

Sources: [build.gradle](packages/zuraffa_file_picker_android/android/build.gradle#L1-L46)

The Dart-side constraints are equally explicit in the package manifest: the plugin requires a Dart SDK of `^3.11.0` and Flutter `>=3.41.0`. These are the versions the package was resolved and tested against, so aligning your app's Flutter and Dart toolchains to at least these values avoids resolution surprises during your first build.

Sources: [pubspec.yaml](packages/zuraffa_file_picker_android/pubspec.yaml#L9-L11)

The table below summarizes every Android-relevant build and manifest fact in one place, so you can confirm your app is compatible at a glance.

| Concern | Value | Where it is set |
| --- | --- | --- |
| Minimum Android version | API 23 (Android 6.0) | `android/build.gradle` `defaultConfig.minSdk` |
| Compile SDK | API 35 | `android/build.gradle` `android.compileSdk` |
| Java / Kotlin target | Java 17 / JVM 17 | `android/build.gradle` `compileOptions` / `kotlinOptions` |
| Kotlin plugin version | 2.1.0 | `android/build.gradle` `buildscript.ext` |
| Storage permissions | **None** | plugin `AndroidManifest.xml` (empty) |
| Dart SDK | `^3.11.0` | `pubspec.yaml` `environment.sdk` |
| Flutter SDK | `>=3.41.0` | `pubspec.yaml` `environment.flutter` |

Sources: [build.gradle](packages/zuraffa_file_picker_android/android/build.gradle#L1-L46), [pubspec.yaml](packages/zuraffa_file_picker_android/pubspec.yaml#L9-L11), [AndroidManifest.xml](packages/zuraffa_file_picker_android/android/src/main/AndroidManifest.xml#L1-L8)

## Step-by-Step: Wire the Android Picker

Onboarding is a short, linear sequence. Because the Android package is **endorsed** by the app-facing package, adding both to your dependencies causes the real OS picker to be wired automatically at Flutter startup — you do not call a registration method by hand in normal use. The steps below take you from nothing to a live picker.

```mermaid
flowchart LR
    S1["1. Add dependencies<br/>zuraffa_file_picker<br/>+ _android"] --> S2["2. Flutter pub get<br/>(plugin auto-registers)"]
    S2 --> S3["3. Call picker.pickFiles<br/>in your Dart code"]
    S3 --> S4["4. Receive readable<br/>path + metadata"]
    S2 -.->|"no adapter found"| S5["In-memory simulator<br/>answers instead"]
```

Sources: [README.md](packages/zuraffa_file_picker_android/README.md#L9-L17), [zuraffa_file_picker_android.dart](packages/zuraffa_file_picker_android/lib/zuraffa_file_picker_android.dart#L1-L14)

**Step 1 — Add the dependencies.** Declare the app-facing package and the Android implementation together in your app's `pubspec.yaml`. The Android package is endorsed, meaning Flutter's plugin machinery finds and registers it for you; the app-facing package provides the `FilePickerService` facade and typed option objects you will call.

```yaml
dependencies:
  zuraffa_file_picker: ^7.6.1
  zuraffa_file_picker_android: ^7.6.1
```

Sources: [README.md](packages/zuraffa_file_picker_android/README.md#L9-L17), [pubspec.yaml](packages/zuraffa_file_picker_android/pubspec.yaml#L13-L26)

**Step 2 — Run `flutter pub get`.** No manifest edits and no manual registration call are needed. Under the hood, the Android entrypoint's `registerWith()` binds the MethodChannel platform implementation and installs the OS adapter as the default `FilePickerPort`, so any app depending on this package gets the real picker by default.

Sources: [zuraffa_file_picker_android.dart](packages/zuraffa_file_picker_android/lib/zuraffa_file_picker_android.dart#L4-L13)

**Step 3 — Call a picker operation.** With the adapter wired, `FilePickerService` routes straight to the native SAF picker. The call below requests images and returns a typed result whose `files` each carry a `path`, `name`, `size`, and `mimeType`.

```dart
final picker = FilePickerService();
final result = await picker.pickFiles(
  FilePickOptions(type: FileType.image, multiple: true),
);
if (!result.isCanceled) {
  for (final file in result.files) {
    print('${file.name} (${file.size} bytes) at ${file.path}');
  }
}
```

Sources: [README.md](packages/zuraffa_file_picker/README.md#L11-L33)

**Step 4 — Consume the readable path.** Because the plugin copied the document into cache, `file.path` is an ordinary filesystem path you can open, upload, or hash without any permission handling. If the user dismisses the picker, the result is empty (or a `null` path for save/directory) rather than an exception — cancellation is modeled as a value, never an error.

Sources: [ZuraffaFilePickerPlugin.kt](packages/zuraffa_file_picker_android/android/src/main/kotlin/com/zuraffa/file_picker/ZuraffaFilePickerPlugin.kt#L19-L28), [ZuraffaFilePickerPlugin.kt](packages/zuraffa_file_picker_android/android/src/main/kotlin/com/zuraffa/file_picker/ZuraffaFilePickerPlugin.kt#L291-L301)

## What the Native Side Does With Your Selection

Understanding the three SAF intents the plugin launches demystifies the whole flow. Each picker operation maps to exactly one system intent, and each intent's result is normalized into the same readable-path contract before it ever reaches Dart. The `saveFile` operation is the only one that also *writes* the optional bytes you supply into the newly created document before returning a cache snapshot.

| Dart operation | SAF intent | What you get back |
| --- | --- | --- |
| `pickFiles` | `ACTION_OPEN_DOCUMENT` | List of descriptors, each with a cache `path` |
| `saveFile` | `ACTION_CREATE_DOCUMENT` | A single cache snapshot `path` (bytes written first) |
| `pickDirectory` | `ACTION_OPEN_DOCUMENT_TREE` | A filesystem path for `primary:` trees, else an error |

Sources: [ZuraffaFilePickerPlugin.kt](packages/zuraffa_file_picker_android/android/src/main/kotlin/com/zuraffa/file_picker/ZuraffaFilePickerPlugin.kt#L107-L165), [ZuraffaFilePickerPlugin.kt](packages/zuraffa_file_picker_android/android/src/main/kotlin/com/zuraffa/file_picker/ZuraffaFilePickerPlugin.kt#L184-L256)

For `pickDirectory` there is one platform caveat worth knowing up front: directory picking uses `ACTION_OPEN_DOCUMENT_TREE`, which has no initial-directory extra, so any `initialDirectory` argument is accepted and ignored on Android. The plugin then maps the returned tree URI to a filesystem path only for `primary:` document IDs (the common case, mapped onto external storage); providers without a stable path mapping fail with an `unresolved_directory` error rather than returning a bogus path.

Sources: [ZuraffaFilePickerPlugin.kt](packages/zuraffa_file_picker_android/android/src/main/kotlin/com/zuraffa/file_picker/ZuraffaFilePickerPlugin.kt#L154-L165), [ZuraffaFilePickerPlugin.kt](packages/zuraffa_file_picker_android/android/src/main/kotlin/com/zuraffa/file_picker/ZuraffaFilePickerPlugin.kt#L303-L321)

The cache copy itself is defensive by design. The plugin queries the document's display name, opens an input stream on the content URI, and streams the bytes into a uniquely named file (`<UUID>_<name>`) under `cacheDir/zuraffa_file_picker`. Any failure during description or copy yields `null` for that entry rather than crashing, so a single unreadable document never aborts a multi-file pick.

Sources: [ZuraffaFilePickerPlugin.kt](packages/zuraffa_file_picker_android/android/src/main/kotlin/com/zuraffa/file_picker/ZuraffaFilePickerPlugin.kt#L258-L301)

## Troubleshooting and Common Questions

The table below collects the situations a first-time Android integrator is most likely to hit, each paired with its actual cause and resolution drawn from the source. None of these require adding permissions — the fix is almost always about the activity lifecycle, the SDK floor, or a provider that lacks a path mapping.

| Symptom | Likely cause | Resolution |
| --- | --- | --- |
| `no_activity` error | Picker called with no foreground activity (e.g. during a config change) | Invoke the picker from a live, foreground screen |
| `already_active` error | A second picker call while one is in progress | Await the first result before starting another |
| Build fails on old device | App `minSdk` below 23 | Raise app `minSdk` to at least 23 |
| `unresolved_directory` on directory pick | Tree provider is not `primary:` storage | Choose a `primary:` location, or handle the error |
| Returned path stops working later | Cache snapshot can be evicted by the OS | Copy the file to durable storage if you must keep it |
| Picked nothing / empty result | User dismissed the picker | Treat empty result / `null` as normal cancellation |

Sources: [ZuraffaFilePickerPlugin.kt](packages/zuraffa_file_picker_android/android/src/main/kotlin/com/zuraffa/file_picker/ZuraffaFilePickerPlugin.kt#L91-L112), [ZuraffaFilePickerPlugin.kt](packages/zuraffa_file_picker_android/android/src/main/kotlin/com/zuraffa/file_picker/ZuraffaFilePickerPlugin.kt#L237-L256), [build.gradle](packages/zuraffa_file_picker_android/android/build.gradle#L30-L32)

One clarification about the `INTERNET` permission you may notice in an example app: it appears only in the **debug** manifest of the demonstrator app and exists solely so the Flutter tool can attach for hot reload and breakpoints. It is not part of the plugin and is not shipped in release builds, so it has no bearing on your app's permission surface.

Sources: [AndroidManifest.xml](packages/zuraffa_file_picker/example/android/app/src/debug/AndroidManifest.xml#L1-L8)

## Where to Go Next

Now that the Android picker is wired and permission-free, the natural next steps broaden your platform coverage and deepen your understanding of the shared machinery. To bring the same no-friction onboarding to Apple platforms, continue with [iOS Onboarding: iOS 14+ With No Permission Strings](7-ios-onboarding-ios-14-with-no-permission-strings) and [macOS Onboarding: Sandbox Entitlements for User-Selected Files](8-macos-onboarding-sandbox-entitlements-for-user-selected-files). To see the picker running against the real OS or the in-memory simulator, follow [Running the Demonstrator App in Live and Simulator Modes](9-running-the-demonstrator-app-in-live-and-simulator-modes).

Sources: [README.md](README.md#L21-L28), [README.md](README.md#L66-L70)

For the architectural "why" behind the empty manifest and the cache-copy strategy, read [Android Storage Access Framework Internals and Cache Snapshots](23-android-storage-access-framework-internals-and-cache-snapshots), and for how the endorsed package auto-wires the adapter at startup see [Federated Plugin Architecture and Package Responsibilities](11-federated-plugin-architecture-and-package-responsibilities). If you want to build and test your Android integration without a device, [Testing Picker Flows Without a Platform](10-testing-picker-flows-without-a-platform) shows how the in-memory adapter keeps your tests platform-free.