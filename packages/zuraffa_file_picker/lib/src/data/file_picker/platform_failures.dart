import 'package:zuraffa_core/zuraffa_core.dart';
import 'package:zuraffa_file_picker_platform_interface/zuraffa_file_picker_platform_interface.dart';

/// Maps a raw platform-boundary error onto the kernel's typed
/// [AppFailure] vocabulary.
///
/// The platform implementations wrap their native errors in a
/// [FilePickerPlatformFailure] (the pure-Dart shape the interface defines), so
/// this boundary never needs Flutter types: a raw exception never crosses it,
/// every branch answers a typed failure, and unknown codes degrade to
/// [AppFailure.unexpected] carrying the vendor code for diagnosis.
///
/// The v8 union has no dedicated "unavailable" or "permission denied"
/// leaf, so the semantic mapping is:
///
/// | native condition | v8 failure |
/// | --- | --- |
/// | permission / access denied | [AppFailure.policyDenied] |
/// | deadline exceeded | [AppFailure.timeout] |
/// | network / IO transport error | [AppFailure.network] (`reason`, `vendorCode`) |
/// | expired credentials | [AppFailure.unauthenticated] |
/// | missing plugin / unavailable surface | [AppFailure.unexpected] (code `unavailable`) |
/// | anything else | [AppFailure.unexpected] (vendor code preserved) |
AppFailure mapPlatformError(Object error) {
  if (error is FilePickerPlatformFailure) {
    final vendorCode = error.code;
    final normalized = vendorCode.toLowerCase();
    final message = error.message;

    if (normalized.contains('permission') || normalized.contains('denied')) {
      return AppFailure.policyDenied(message: message, code: vendorCode);
    }
    if (normalized.contains('timeout') || normalized.contains('deadline')) {
      return AppFailure.timeout(message: message, code: vendorCode);
    }
    if (normalized.contains('network') ||
        _isIoCode(normalized) ||
        normalized.contains('connection')) {
      return AppFailure.network(
        message: message,
        code: vendorCode,
        reason: NetworkFailureReason.unknown,
        vendorCode: vendorCode,
      );
    }
    if (normalized.contains('auth') || normalized.contains('credential')) {
      return AppFailure.unauthenticated(
        message: message,
        code: vendorCode,
        provider: 'zuraffa_file_picker',
      );
    }
    if (normalized.contains('unavailable') ||
        _isMissingPluginCode(normalized)) {
      return AppFailure.unexpected(message: message, code: 'unavailable');
    }
    return AppFailure.unexpected(message: message, code: vendorCode);
  }
  return AppFailure.from(error);
}

/// Matches `io` as a whole token (`io`, `io_error`, `file_io`, `file_io_error`)
/// and never a code that merely contains the letters (`exception`,
/// `authorization`, `serialization_error`, `ios_error`).
final RegExp _ioCode = RegExp(r'(^|_)io($|_)');

bool _isIoCode(String code) => _ioCode.hasMatch(code);

/// Matches missing-plugin codes as whole tokens (`missing_plugin`,
/// `missingplugin`) and never a code that merely contains the letters
/// (`missing_allowed_extensions`, `missing_directory_permission`): the
/// `_plugin`/`plugin` alternative is required, so a bare `missing` prefix does
/// not qualify.
final RegExp _missingPluginCode = RegExp(r'(^|_)missing(_plugin|plugin)($|_)');

bool _isMissingPluginCode(String code) => _missingPluginCode.hasMatch(code);
