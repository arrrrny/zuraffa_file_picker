This page gives macOS beginners the smallest verified setup path for `zuraffa_file_picker`: register the federated macOS package, keep the example app’s current entitlement posture, and understand why user-selected file access is handled by native panels rather than by a custom permission string. The repository does not show a custom App Sandbox entitlement for this plugin, so this page documents the actual project setup and avoids inventing a required entitlement that is not present in the codebase.

## What macOS Needs
macOS support is provided by `zuraffa_file_picker_macos`, a federated package that registers `MacOSFilePicker` with the Dart platform interface. The app-facing package remains `zuraffa_file_picker`, and the generated macOS registrant calls the native plugin registration entrypoint. For a beginner, the important mental model is that the picker is a native macOS panel flow, not a permission-prompt flow.

```mermaid
flowchart TD
    App[Dart App] --> Facade[FilePickerService]
    Facade --> Router[PickerSourceRouter]
    Router --> Port[FilePickerPort]
    Port --> Channel[MethodChannel]
    Channel --> Swift[MacOSFilePicker.swift]
    Swift --> Open[NSOpenPanel]
    Swift --> Save[NSSavePanel]
```

The native implementation uses `NSOpenPanel` for open-style operations and `NSSavePanel` for save-style operations. It does not declare or read an App Sandbox entitlement in Swift, and the repository has no plugin-owned entitlements file to copy into an app.

Sources: [README.md](packages/zuraffa_file_picker_macos/README.md#L1-L31), [MacOSFilePickerPlugin.swift](packages/zuraffa_file_picker_macos/macos/Classes/MacOSFilePickerPlugin.swift#L1-L13), [MacOSFilePicker.swift](packages/zuraffa_file_picker_macos/macos/Classes/MacOSFilePicker.swift#L260-L328)

## Verified Setup
The verified macOS setup is intentionally small: add the app-facing package, keep the macOS deployment target at or above the package’s declared floor, and let the example registrant wire the macOS implementation. The package declares `macOS: ^10.11`, so a beginner should not lower the app target below that floor.

| Item | Verified repository value | Beginner action |
| --- | --- | --- |
| App dependency | `zuraffa_file_picker` | Add it to the Flutter app. |
| macOS implementation package | `zuraffa_file_picker_macos` | Keep it as the federated implementation; normally you do not edit it. |
| Minimum macOS version | `^10.11` | Keep the app deployment target at 10.11 or higher. |
| Permission strings | None documented for macOS | Do not add Info.plist usage strings for this picker. |
| Plugin entitlements file | None present in repository | Do not assume a plugin-specific `.entitlements` file exists. |

Sources: [pubspec.yaml](packages/zuraffa_file_picker_macos/pubspec.yaml#L1-L27), [MacOSFilePickerPlugin.swift](packages/zuraffa_file_picker_macos/macos/Classes/MacOSFilePickerPlugin.swift#L1-L13), [GeneratedPluginRegistrant.swift](packages/zuraffa_file_picker_macos/example/macos/Flutter/GeneratedPluginRegistrant.swift#L1-L12)

## Entitlement Guidance
The repository does not provide a macOS entitlements file for the plugin or example app. That means the safest documentation is not “add `com.apple.security.files.user-selected.read-only` because the framework requires it”; the safer statement is “this repository’s picker flow does not show a required custom entitlement.” If your own Flutter app enables App Sandbox for distribution, treat sandbox configuration as an app-level decision and validate it against your own Xcode target settings.

```mermaid
flowchart LR
    A[Repository evidence] --> B[No plugin entitlements file]
    A --> C[No Sandbox symbols in macOS Swift]
    A --> D[NSOpenPanel and NSSavePanel]
    B --> E[Do not invent plugin entitlement]
    C --> E
    D --> F[User-selected panel flow]
```

The native code centers on panel presentation and path return. For open flows, it creates `NSOpenPanel`; for save flows, it creates `NSSavePanel`. The code does not branch on sandbox state and does not request a special entitlement before showing a panel.

Sources: [MacOSFilePicker.swift](packages/zuraffa_file_picker_macos/macos/Classes/MacOSFilePicker.swift#L1-L90), [MacOSFilePicker.swift](packages/zuraffa_file_picker_macos/macos/Classes/MacOSFilePicker.swift#L260-L328)

## Minimal App Wiring
The example macOS app shows the generated registration pattern. A beginner normally gets this from Flutter tooling, but it is useful because it proves the native plugin is reached through `MacOSFilePickerPlugin.register(with:)`.

| File | Responsibility |
| --- | --- |
| `AppDelegate.swift` | Generated macOS app delegate; no custom picker permission code. |
| `GeneratedPluginRegistrant.swift` | Calls `MacOSFilePickerPlugin.register(with:)`. |
| `MainFlutterWindow.swift` | Standard Flutter window setup. |

Sources: [AppDelegate.swift](packages/zuraffa_file_picker_macos/example/macos/Runner/AppDelegate.swift#L1-L9), [GeneratedPluginRegistrant.swift](packages/zuraffa_file_picker_macos/example/macos/Flutter/GeneratedPluginRegistrant.swift#L1-L12), [MainFlutterWindow.swift](packages/zuraffa_file_picker_macos/example/macos/Runner/MainFlutterWindow.swift#L1-L11)

## What to Verify in Your Own App
Use this checklist before assuming a macOS entitlement problem is coming from the plugin. The table separates repository facts from app-level checks that a beginner should perform in Xcode.

| Check | Why it matters | Where to verify |
| --- | --- | --- |
| macOS deployment target | The package declares macOS 10.11 as its floor. | App Xcode target and `pubspec.yaml` of the macOS package. |
| Plugin registration | The native plugin must be registered by generated macOS registrant code. | `example/macos/Flutter/GeneratedPluginRegistrant.swift`. |
| App Sandbox setting | Sandbox is an app target setting, not a Dart picker option. | Your app’s Xcode target capabilities. |
| Save dialog behavior | Save operations use `NSSavePanel` and return a chosen path. | Native `saveFile` implementation. |
| Open dialog behavior | Open operations use `NSOpenPanel` and return selected paths. | Native `openFiles` implementation. |

Sources: [pubspec.yaml](packages/zuraffa_file_picker_macos/pubspec.yaml#L1-L27), [GeneratedPluginRegistrant.swift](packages/zuraffa_file_picker_macos/example/macos/Flutter/GeneratedPluginRegistrant.swift#L1-L12), [MacOSFilePicker.swift](packages/zuraffa_file_picker_macos/macos/Classes/MacOSFilePicker.swift#L171-L258)

## Troubleshooting
The codebase does not contain macOS onboarding tests specifically named for Sandbox entitlements. The available macOS package test is a Dart placeholder, so beginners should not expect a repository test that proves entitlement behavior. If your app fails only after enabling sandboxing, inspect your app target and the native panel result path rather than changing the picker API.

| Symptom | Verified clue | Practical next step |
| --- | --- | --- |
| No entitlement guidance found | No `.entitlements` file in the macOS package or example. | Do not copy a nonexistent plugin entitlement file. |
| Build target too low | Package declares `macOS: ^10.11`. | Raise the app target to 10.11 or higher. |
| Native plugin not reached | Generated registrant should call `MacOSFilePickerPlugin.register(with:)`. | Regenerate or inspect macOS plugin registration. |
| Save path is null | Save flow returns `nil` when the panel does not produce a URL. | Treat it as cancellation or no result. |

Sources: [zuraffa_file_picker_macos_test.dart](packages/zuraffa_file_picker_macos/test/zuraffa_file_picker_macos_test.dart#L1-L25), [MacOSFilePicker.swift](packages/zuraffa_file_picker_macos/macos/Classes/MacOSFilePicker.swift#L171-L220), [MacOSFilePicker.swift](packages/zuraffa_file_picker_macos/macos/Classes/MacOSFilePicker.swift#L296-L328)

## Where to Go Next
After this macOS onboarding page, continue with the live demonstrator instructions in [Running the Demonstrator App in Live and Simulator Modes](9-running-the-demonstrator-app-in-live-and-simulator-modes), then read [macOS Non-Modal Open and Save Panels](25-macos-non-modal-open-and-save-panels) for the native implementation details. If you want the broader platform picture first, return to [iOS Onboarding: iOS 14+ With No Permission Strings](7-ios-onboarding-ios-14-with-no-permission-strings) or move forward to [Testing Picker Flows Without a Platform](10-testing-picker-flows-without-a-platform).