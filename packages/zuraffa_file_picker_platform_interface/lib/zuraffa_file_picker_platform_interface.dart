/// zuraffa_file_picker_platform_interface — the pure-Dart contract every
/// `zuraffa_file_picker` platform package implements.
///
/// The contract (`ZuraffaFilePickerPlatform`) is `zuraffa_core`-only: the
/// Flutter MethodChannel half lives in each platform implementation package,
/// so an app that never loads one still resolves this interface. The
/// `testing.dart` surface carries the reusable conformance subject an OS
/// implementation runs through `ZfaPlatformConformanceSuite`.
library;

export 'src/file_picker_platform_interface.dart';
export 'testing.dart';
