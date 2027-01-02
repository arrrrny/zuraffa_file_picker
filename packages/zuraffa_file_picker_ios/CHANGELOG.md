## 8.0.0-dev.82 - 2027-01-02

- Lockstep 8.0.0-dev.82 release: `zorphy`/`zorphy_annotation ^5.0.1`, `zuraffa_core ^8.0.0-dev.82`, `zuraffa_ci ^1.5.16`, `zuraffa_mutation_gate ^0.20.7`, `zuraffa_mutation_test ^2.0.13`, Dart `^3.14.0`.

## 8.0.0-dev.72 - 2026-12-30

Release 8.0.0-dev.72: core/codegen 8.0.0-dev.72, zorphy 3.11.8, zuraffa_ci 1.5.13, mutation_test 2.0.11, mutation_gate 0.20.2

## 8.0.0-dev.70 - 2026-12-28

Mono-version alignment to 8.0.0-dev.70 (zuraffa_core ^8.0.0-dev.70, zorphy 3.11.7, zuraffa_ci 1.5.12, mutation_gate 0.20.1, mutation_test 2.0.9).

## 8.0.0-dev.66 - 2026-12-25

8.0.0-dev.66 train line (core/codegen/zuraffa/flutter dev.66), zorphy 3.11.4, mutation_gate 0.19.0, mutation_test 2.0.7, zuraffa_ci 1.5.8.

## 8.0.0-dev.63 - 2026-12-23

dev.63 release: zorphy 3.11.2, zuraffa_ci 1.5.7, mutation_test 2.0.5, mutation_gate 0.18.7

## 8.0.0-dev.61 - 2026-12-23

dev.61 release: zorphy 3.11.1, zuraffa_ci 1.5.5, mutation_test 2.0.4, mutation_gate 0.18.6

## 8.0.0-dev.60 - 2026-12-22

dev.60 release: zorphy 3.11.0, zuraffa_ci 1.5.4, mutation_test 2.0.3, mutation_gate 0.18.5

## 8.0.0-dev.59 - 2026-12-22

dev.59 release: zorphy 3.11.0, zuraffa_ci 1.5.4, mutation_test 2.0.3, mutation_gate 0.18.5

## 8.0.0-dev.58 - 2026-12-21

- Mono-version fleet alignment to 8.0.0-dev.58; internal dependencies refreshed; xml override 7.1.0.

## 8.0.0-dev.51 - 2026-12-20

8.0.0-dev.51: federated family lockstep; kernel and member constraints floored at 8.0.0-dev.51

## 8.0.0-dev.47 - 2026-12-17

8.0.0-dev.47: zorphy 3.9.6 line alignment

## 8.0.0-dev.46 - 2026-12-17

8.0.0-dev.46: carry the closed-upstream fix #2156 so locked consumers can proceed

## 8.0.0-dev.45 - 2026-12-17

Zuraffa 8.0.0-dev.45: zorphy ^3.9.5, zuraffa_core ^8.0.0-dev.45

## 8.0.0-dev.41 - 2026-12-16

- Federated v8 launch: lockstep 8.0.0-dev.41 across all members on `zuraffa_core` 8.0.0-dev.41 and `zorphy_annotation` ^3.9.1, endorsed `default_package` platform registration, hardened launch CI (`permissions:`, SHA pins, `--fatal-infos`, native builds), `api.txt` golden and the `zuraffa_mutation_gate`.

## 7.6.1 - 2026-11-20

- Fleet alignment to 7.6.1 and pub.dev 160/160 pana compliance.

## 7.3.2 - 2026-10-31

Mono-version fleet alignment to 7.3.2: outbound send port lands in zuraffa_intents (shareText/shareFiles behind ShareIntentService); the whole family ships at one version.

## Unreleased

- The photo-library pick source on iOS (spec 002, issue #2):
  `PHPickerViewController` serves `media`/`image`/`video` (whole library,
  HEIC included, no permission string), `UIDocumentPickerViewController`
  keeps the document source with exact `allowedExtensions`. `registerWith`
  pins `PickerHost.ios`; both invoice shapes verified over the channel in
  `test/registration_test.dart`.

## 7.3.0 - 2026-10-28

- Mono-version fleet alignment: the whole zuraffa family ships at 7.3.0 together with the core.
- `zuraffa` dependency constraints unified to ^7.3.0; cross-family constraints move with the release.
- Fleet-wide `dependency_overrides: xml: 7.1.0`; README install guides refreshed to 7.3.0.

## 1.0.0

- First published release: typed file picking for the Zuraffa ecosystem,
  built on zuraffa ^6.2.2.
- Pure-Dart `FilePickerPort` (`pickFiles` / `saveFile` / `pickDirectory`)
  with a scripted in-memory default adapter so picker flows test without a
  platform; dismissal is an empty result / null path, never an exception.
- `FilePickerService` facade (typed `missing_allowed_extensions` error),
  `PickFilesUseCase` (Zuraffa use case with cancellation), and a
  `registerFilePickerDependencies(GetIt)` composition root with a
  platform port factory wired by the adapters at startup.
- Zorphy `PickedFile` entity (copyWith, equality, JSON).
- Federated platform adapters: `zuraffa_file_picker_android` (Storage
  Access Framework, cached copies for readable paths),
  `zuraffa_file_picker_ios` (UIDocumentPickerViewController, iOS 14+),
  `zuraffa_file_picker_macos` (NSOpenPanel / NSSavePanel, macOS 11+).

# Changelog

## 1.0.2

- Fix native compilation errors: derive the MIME type from the picked
  file's content type (`URL.resourceValues(.contentTypeKey)` —
  `UTType(url:)` does not exist), correct `lowercased()`, and drop the
  redundant `allowedContentTypes` assignment (iOS export picker types are
  fixed by the `forExporting` initializer). Compile-validated via a
  consumer app build on iOS simulator and macOS.

## 1.0.1

- Fix the in-family `zuraffa_file_picker_platform_interface` constraint to
  `^1.0.0` — the published 1.0.0 (`^0.1.0` admitted no released version)
  made this package unresolvable for consumers.

## 0.1.0

- Initial release: platform implementation of `zuraffa_file_picker`
  behind the shared `zuraffa_file_picker_platform_interface` protocol.
