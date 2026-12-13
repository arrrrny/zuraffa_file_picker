import 'package:flutter/services.dart';
import 'package:zuraffa_core/zuraffa_core.dart';

/// Maps a raw platform-boundary error onto the kernel's typed
/// [AppFailure] vocabulary.
///
/// The native side speaks `PlatformException` (Kotlin/Swift throws), and a
/// missing plugin registration speaks [MissingPluginException]. A raw
/// exception never crosses this boundary: every branch answers a typed
/// failure, and unknown codes degrade to [AppFailure.unexpected] carrying
/// the vendor code for diagnosis.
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
  if (error is MissingPluginException) {
    return AppFailure.unexpected(
      message:
          'No file picker implementation is registered for this platform: '
          '${error.message}',
      code: 'unavailable',
    );
  }
  if (error is PlatformException) {
    final vendorCode = error.code;
    final normalized = vendorCode.toLowerCase();
    final message = error.message ?? vendorCode;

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
        normalized.contains('missing')) {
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
