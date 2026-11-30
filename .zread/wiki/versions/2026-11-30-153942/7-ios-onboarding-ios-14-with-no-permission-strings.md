This page gets the iOS backend of `zuraffa_file_picker` working in your app with the smallest possible setup: add one package, register it once, and confirm your deployment target is iOS 14. The reassuring part — the reason this page is short — is that iOS requires **no permission strings** in your `Info.plist`. The two system pickers this package uses are designed so the user stays in control of access, which means you never declare camera, photo-library, or microphone usage descriptions. By the end you will have a working iOS file picker and an understanding of *why* the configuration burden is essentially zero.

Sources: [README.md](packages/zuraffa_file_picker_ios/README.md#L33-L36)

## Why iOS Needs Nothing From You
The iOS implementation serves two picker sources behind one channel. The **document** source uses `UIDocumentPickerViewController`, which grants your app access only to the specific files the user selects — the system copies them into your app's temporary storage, so you get a readable path without any broad permission. The **photo-library** source uses `PHPickerViewController`, which runs **out of process**: the system shows the picker in a separate process and hands back only what the user chose, so your app never touches the full photo library and therefore never triggers a privacy permission prompt.

The diagram below shows the single entrypoint (`ZuraffaFilePickerIOS.registerWith()`) wiring the Dart side, and the two native pickers the Swift plugin can present depending on the `source` value the router sends.

```mermaid
flowchart TD
    A["Your App main()"] --> B["ZuraffaFilePickerIOS.registerWith()"]
    B --> C["MethodChannel 'zuraffa_file_picker'"]
    C --> D{"source key"}
    D -->|document| E["UIDocumentPickerViewController"]
    D -->|photoLibrary| F["PHPickerViewController (iOS 14+)"]
    E --> G["User picks → app-readable tmp copy"]
    F --> G
    G --> H["No Info.plist permission strings required"]
```

Sources: [zuraffa_file_picker_ios.dart](packages/zuraffa_file_picker_ios/lib/zuraffa_file_picker_ios.dart#L4-L19), [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L5-L26)

## Prerequisites
Before touching code, confirm your project meets these three conditions. They are the entire "setup" for iOS — everything else is automatic once the package is registered.

| Requirement | Value | Where it comes from |
| --- | --- | --- |
| Minimum iOS version | **iOS 14.0** | The podspec declares `s.platform = :ios, '14.0'` |
| Swift version | 5.9 | The podspec declares `s.swift_version = '5.9'` |
| Permission strings | **None** | No `Info.plist` usage descriptions are needed |

Sources: [zuraffa_file_picker_ios.podspec](packages/zuraffa_file_picker_ios/ios/zuraffa_file_picker_ios.podspec#L14-L16), [README.md](packages/zuraffa_file_picker_ios/README.md#L33-L36)

If your app currently targets an iOS version below 14, raise the deployment target in your app's Xcode project (or the `platform :ios, '14.0'` line in your app's `Podfile`) to at least 14.0. The plugin relies on `UniformTypeIdentifiers` and `PHPicker`, both of which require iOS 14.

Sources: [README.md](packages/zuraffa_file_picker_ios/README.md#L33-L36)

## Step 1 — Add the iOS Package
Add the app-facing package and the iOS adapter to your app's `pubspec.yaml`. The iOS package is **endorsed** by `zuraffa_file_picker`, so once it is present the OS picker is wired automatically at startup — you do not manually select an implementation.

```yaml
dependencies:
  zuraffa_file_picker: ^7.3.2
  zuraffa_file_picker_ios: ^7.3.2
```

Sources: [README.md](packages/zuraffa_file_picker_ios/README.md#L23-L31), [pubspec.yaml](packages/zuraffa_file_picker_ios/pubspec.yaml#L13-L19)

## Step 2 — Register Once at Startup
Call `registerWith()` a single time during app initialization. This binds the MethodChannel implementation to the shared platform interface and pins the host to iOS, so `media`, `image`, and `video` requests route to the photo library.

```dart
import 'package:zuraffa_file_picker_ios/zuraffa_file_picker_ios.dart';

void main() {
  ZuraffaFilePickerIOS.registerWith();
  runApp(MyApp());
}
```

The registration step is intentionally small because it delegates to the shared composition root. The sequence below traces what happens from your `main()` call to a live picker.

```mermaid
sequenceDiagram
    participant App
    participant IOS as ZuraffaFilePickerIOS
    participant Platform as ZuraffaFilePickerPlatform
    participant Swift as Swift Plugin
    App->>IOS: registerWith()
    IOS->>Platform: set MethodChannelZuraffaFilePicker
    IOS->>IOS: pin PickerHost.ios
    App->>Swift: pickFiles(options)
    Swift-->>App: descriptors or nil (dismissed)
```

Sources: [zuraffa_file_picker_ios.dart](packages/zuraffa_file_picker_ios/lib/zuraffa_file_picker_ios.dart#L8-L19), [registration_test.dart](packages/zuraffa_file_picker_ios/test/registration_test.dart#L38-L55)

## Step 3 — Confirm There Are No Permission Strings
This is the step you can skip, and that is the point. A repository-wide search across the iOS package finds **no** `Info.plist`, no `NSCameraUsageDescription`, no `NSPhotoLibraryUsageDescription`, and no microphone description — the only matches for "permission" are in the license text, the changelog, and a source comment explaining the design. You add nothing to `Info.plist`.

The table below contrasts what a developer might expect to configure against what this package actually requires.

| Concern | Typical expectation | This package |
| --- | --- | --- |
| Photo library access | `NSPhotoLibraryUsageDescription` | Not needed — `PHPicker` runs out of process |
| Camera access | `NSCameraUsageDescription` | Not needed — no camera capture |
| Microphone | `NSMicrophoneUsageDescription` | Not needed — no audio recording |
| Broad file access | `UIFileSharingEnabled` / document types | Not needed — the document picker grants per-file access |

Sources: [README.md](packages/zuraffa_file_picker_ios/README.md#L33-L36), [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L11-L15)

## Step 4 — Verify It Works
After registering, resolve the service from your dependency container and pick a file. On a real device or simulator running iOS 14+, the system picker appears; dismissing it returns an empty result rather than throwing.

```dart
final getIt = GetIt.instance;
registerFilePickerDependencies(getIt);
final picker = getIt<FilePickerService>();

final picked = await picker.pickFiles(FilePickOptions(type: FileType.image));
if (picked.isCanceled) {
  // user dismissed — cancellation is a value, not an error
}
```

Sources: [README.md](README.md#L52-L64), [registration_test.dart](packages/zuraffa_file_picker_ios/test/registration_test.dart#L74-L99)

## Troubleshooting
| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Build fails at pod install | App deployment target below iOS 14 | Set `platform :ios, '14.0'` in the app Podfile / Xcode target |
| Picker never appears | `registerWith()` not called | Call `ZuraffaFilePickerIOS.registerWith()` once in `main()` |
| `media` requests open documents instead of photos | Host not pinned to iOS | Ensure the iOS adapter is registered (it pins `PickerHost.ios`) |
| A picked item is missing from results | A single item failed to copy (e.g. iCloud download) | Non-fatal by design; remaining items are still delivered |

Sources: [zuraffa_file_picker_ios.podspec](packages/zuraffa_file_picker_ios/ios/zuraffa_file_picker_ios.podspec#L15-L16), [zuraffa_file_picker_ios.dart](packages/zuraffa_file_picker_ios/lib/zuraffa_file_picker_ios.dart#L11-L18), [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_ios/ios/Classes/SwiftZuraffaFilePickerPlugin.swift#L296-L303)

## Where to Go Next
Now that iOS is wired, continue with the rest of the platform onboarding and the runnable demonstrator:
- [Android Onboarding: No Permissions, Minimum SDK 23](6-android-onboarding-no-permissions-minimum-sdk-23)
- [macOS Onboarding: Sandbox Entitlements for User-Selected Files](8-macos-onboarding-sandbox-entitlements-for-user-selected-files)
- [Running the Demonstrator App in Live and Simulator Modes](9-running-the-demonstrator-app-in-live-and-simulator-modes)
- For the internals of the two native flows, see [iOS Document Picker, Export, and Directory Flows](24-ios-document-picker-export-and-directory-flows) and [The iOS Photo Library Source and App-Readable File Copies](21-the-ios-photo-library-source-and-app-readable-file-copies).