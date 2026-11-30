This page gives macOS beginners the smallest verified setup path for `zuraffa_file_picker`: register the federated macOS package, keep the macOS deployment target at the package’s declared floor, and understand how user-selected file access works for a sandboxed app. The macOS member is a thin native panel flow backed by `NSOpenPanel` and `NSSavePanel`; the package README documents the entitlement a sandboxed app needs, so this page follows the README rather than inventing a permission string the code does not use.

## What macOS Needs
macOS support is provided by `zuraffa_file_picker_macos`, a federated package that registers `ZuraffaFilePickerPlugin` (the native `pluginClass`) and `ZuraffaFilePickerMacOS` (the `dartPluginClass`) with the Dart platform interface. The app-facing package remains `zuraffa_file_picker`, and the generated macOS registrant calls the native plugin registration entrypoint. For a beginner, the important mental model is that the picker is a native macOS panel flow, not a permission-prompt flow.

```mermaid
flowchart TD
    App[Dart App] --> Facade[FilePickerService]
    Facade --> Router[PickerSourceRouter]
    Router --> Port[FilePickerPort]
    Port --> Channel[MethodChannel]
    Channel --> Swift[SwiftZuraffaFilePickerPlugin.swift]
    Swift --> Open[NSOpenPanel]
    Swift --> Save[NSSavePanel]
```

The native implementation uses `NSOpenPanel` for open-style operations and `NSSavePanel` for save-style operations. The Swift source declares no custom App Sandbox entitlement and reads no sandbox flag; user-selected access is granted by the panels themselves (powerbox), while the *app* still declares the user-selected entitlement documented in the README so a sandboxed target can read and write the chosen files.

Sources: [README.md](packages/zuraffa_file_picker_macos/README.md#L1-L20), [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_macos/macos/Classes/SwiftZuraffaFilePickerPlugin.swift#L1-L35)

## Verified Setup
The verified macOS setup is intentionally small: add the app-facing package, keep the macOS deployment target at or above the package’s declared floor, and let the example registrant wire the macOS implementation. The package declares `macOS: 11.0` (podspec `s.platform = :osx, '11.0'`; README “Requires macOS 11+”), so a beginner should not lower the app target below that floor — the filter strategy depends on `allowedContentTypes: [UTType]` from `UniformTypeIdentifiers`, which is macOS 11+.

| Item | Verified repository value | Beginner action |
| --- | --- | --- |
| App dependency | `zuraffa_file_picker` | Add it to your Flutter app. |
| macOS implementation package | `zuraffa_file_picker_macos` | Keep it as the federated implementation; normally you do not edit it. |
| Minimum macOS version | `11.0` | Keep the app deployment target at macOS 11 or higher. |
| Permission strings | None (panels are not Info.plist-gated) | Do not add Info.plist usage strings for this picker. |
| Sandbox entitlement | `com.apple.security.files.user-selected.read-only` (`.read-write` for save) | Add it to your app’s entitlements plist when App Sandbox is on. |

Sources: [pubspec.yaml](packages/zuraffa_file_picker_macos/pubspec.yaml#L13-L19), [zuraffa_file_picker_macos.podspec](packages/zuraffa_file_picker_macos/macos/zuraffa_file_picker_macos.podspec#L13-L16), [README.md](packages/zuraffa_file_picker_macos/README.md#L17-L20)

## Entitlement Guidance
The package README (`packages/zuraffa_file_picker_macos/README.md:17-20`) states that sandboxed apps work out of the box for user-selected files by adding the `com.apple.security.files.user-selected.read-only` entitlement (and `.read-write` for save flows) to the app’s entitlements plist. The repository does not ship a plugin-owned `.entitlements` file to copy — the entitlement is an app-level setting on your own Xcode target, not a Dart picker option — but for a sandboxed, App-Store-distributed app, omitting it breaks user-selected file access. Enable App Sandbox and add the user-selected pair in your app target; the native panels then grant powerbox access to the chosen files.

```mermaid
flowchart LR
    A[Package README] --> B[Add user-selected entitlement]
    A --> C[.read-write for save flows]
    B --> D[Sandboxed app reads picked files]
    C --> E[saveFile byte writes succeed]
    D --> F[Panel grants powerbox access]
    E --> F
```

The native code centers on panel presentation and path return. For open flows it creates `NSOpenPanel`; for save flows it creates `NSSavePanel`. The code does not branch on sandbox state and does not request an entitlement before showing a panel — the entitlement lives in the app target, and the panel grants the access.

Sources: [README.md](packages/zuraffa_file_picker_macos/README.md#L17-L20), [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_macos/macos/Classes/SwiftZuraffaFilePickerPlugin.swift#L39-L107)

## Minimal App Wiring
The macOS example ships a `README.md` rather than a full `Runner` project, so the registration pattern is best shown by the package’s Dart entrypoint. A beginner normally gets the generated registrant from Flutter tooling, but the entrypoint proves how the native plugin is reached: `ZuraffaFilePickerMacOS.registerWith()` binds the MethodChannel implementation and seeds the platform port factory.

| File | Responsibility |
| --- | --- |
| `lib/zuraffa_file_picker_macos.dart` | Defines `ZuraffaFilePickerMacOS.registerWith()`, which installs `MethodChannelZuraffaFilePicker` and the real `FilePickerPort`. |
| `macos/Classes/SwiftZuraffaFilePickerPlugin.swift` | The native `ZuraffaFilePickerPlugin` that handles the three channel methods. |
| `test/registration_test.dart` | Dart-side suite proving registration binds the platform implementation and the OS adapter. |

Sources: [zuraffa_file_picker_macos.dart](packages/zuraffa_file_picker_macos/lib/zuraffa_file_picker_macos.dart#L1-L13), [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_macos/macos/Classes/SwiftZuraffaFilePickerPlugin.swift#L11-L21), [registration_test.dart](packages/zuraffa_file_picker_macos/test/registration_test.dart#L10-L35)

## What to Verify in Your Own App
Use this checklist before assuming a macOS entitlement problem is coming from the plugin. The table separates repository facts from app-level checks that a beginner should perform in Xcode.

| Check | Why it matters | Where to verify |
| --- | --- | --- |
| macOS deployment target | The package declares macOS 11.0 as its floor. | App Xcode target and the macOS package `pubspec.yaml` / podspec. |
| Plugin registration | The native plugin must be registered by generated macOS registrant code. | `ZuraffaFilePickerMacOS.registerWith()` in `lib/zuraffa_file_picker_macos.dart`. |
| App Sandbox setting | Sandbox is an app target setting, not a Dart picker option. | Your app’s Xcode target capabilities. |
| Save dialog behavior | Save operations use `NSSavePanel` and return a chosen path. | Native `saveFile` implementation. |
| Open dialog behavior | Open operations use `NSOpenPanel` and return selected paths. | Native `openFiles`/`pickFiles` implementation. |

Sources: [pubspec.yaml](packages/zuraffa_file_picker_macos/pubspec.yaml#L13-L19), [zuraffa_file_picker_macos.dart](packages/zuraffa_file_picker_macos/lib/zuraffa_file_picker_macos.dart#L1-L13), [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_macos/macos/Classes/SwiftZuraffaFilePickerPlugin.swift#L111-L128)

## Troubleshooting
The macOS package’s Dart test is a registration suite (`test/registration_test.dart`), not a sandbox-entitlement test, so beginners should not expect a repository test that proves entitlement behavior. If your app fails only after enabling sandboxing, add the user-selected entitlement from the README and inspect your app target and the native panel result path rather than changing the picker API.

| Symptom | Verified clue | Practical next step |
| --- | --- | --- |
| No entitlement guidance found | No `.entitlements` file ships in the macOS package or its example. | Add the user-selected entitlement from the README to your own app target. |
| Build target too low | Podspec pins `s.platform = :osx, '11.0'`. | Raise the app target to macOS 11 or higher. |
| Native plugin not reached | Generated registrant should call `ZuraffaFilePickerMacOS.registerWith()`. | Regenerate or inspect macOS plugin registration. |
| Save path is null | Save flow returns `nil` when the panel does not produce a URL. | Treat it as cancellation or no result. |

Sources: [registration_test.dart](packages/zuraffa_file_picker_macos/test/registration_test.dart#L10-L35), [SwiftZuraffaFilePickerPlugin.swift](packages/zuraffa_file_picker_macos/macos/Classes/SwiftZuraffaFilePickerPlugin.swift#L73-L107)

## Where to Go Next
After this macOS onboarding page, continue with the live demonstrator instructions in [Running the Demonstrator App in Live and Simulator Modes](9-running-the-demonstrator-app-in-live-and-simulator-modes), then read [macOS Non-Modal Open and Save Panels](25-macos-non-modal-open-and-save-panels) for the native implementation details. If you want the broader platform picture first, return to [iOS Onboarding: iOS 14+ With No Permission Strings](7-ios-onboarding-ios-14-with-no-permission-strings) or move forward to [Testing Picker Flows Without a Platform](10-testing-picker-flows-without-a-platform).