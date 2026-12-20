import 'package:zuraffa_core/zuraffa_core.dart';

/// The wire vocabulary exchanged over the MethodChannel: method names,
/// request keys and file-descriptor keys (stable strings — the typed
/// options/results live in the app-facing package).
abstract final class FilePickerWire {
  // Method names.
  static const pickFiles = 'pickFiles';
  static const saveFile = 'saveFile';
  static const pickDirectory = 'pickDirectory';

  // Request keys.
  static const type = 'type';
  static const allowedExtensions = 'allowedExtensions';
  static const multiple = 'multiple';
  static const initialDirectory = 'initialDirectory';
  static const source = 'source';
  static const fileName = 'fileName';
  static const bytes = 'bytes';

  // File descriptor keys.
  static const path = 'path';
  static const name = 'name';
  static const size = 'size';
  static const mimeType = 'mimeType';
}

/// The native contract every zuraffa_file_picker platform package
/// implements: pick files, save a file, pick a directory.
///
/// The channel protocol (method → arguments → result), implemented by each
/// platform package's MethodChannel client:
/// - `pickFiles` → `{type, allowedExtensions, multiple, source,
///   initialDirectory?}` → `List<Map>` of file descriptors
///   (`path`/`name`/`size`/`mimeType`), or `null` when the user
///   dismissed the picker. `source` is the **resolved** picker source
///   (`document` / `photoLibrary`) — the Dart side owns the routing so
///   native sides only switch on an explicit value and default to
///   `document` when the key is absent.
/// - `saveFile` → `{fileName?, initialDirectory?, bytes?}` →
///   `String?` saved path, or `null` when dismissed.
/// - `pickDirectory` → `String?` (initial directory) → `String?`
///   directory path, or `null` when dismissed.
///
/// The contract itself stays pure Dart (`zuraffa_core` only): the Flutter
/// MethodChannel half lives in the platform implementation packages, so an
/// app that never loads one still resolves this interface.
abstract class ZuraffaFilePickerPlatform implements ZfaPlatformPort {
  /// Constructs a platform interface.
  ZuraffaFilePickerPlatform() : _token = _familyToken;

  /// The family token every subclass inherits: assigning [instance] verifies
  /// the candidate was constructed through this base class, so a lookalike
  /// object cannot replace the contract.
  static final Object _familyToken = Object();

  final Object _token;

  static ZuraffaFilePickerPlatform _instance =
      DefaultZuraffaFilePickerPlatform();

  /// The default instance (overridden by platform packages at
  /// registration time via [instance = ...]).
  static ZuraffaFilePickerPlatform get instance => _instance;

  /// Platform packages set this to their native implementation.
  static set instance(ZuraffaFilePickerPlatform value) {
    verifyToken(value);
    _instance = value;
  }

  /// Verifies [value] extends this interface through its token-holding base
  /// constructor; throws an [AssertionError] otherwise.
  static void verifyToken(Object? value) {
    if (value is ZuraffaFilePickerPlatform) {
      try {
        if (identical(value._token, _familyToken)) return;
      } on NoSuchMethodError {
        // A lookalike implements the public interface without the private
        // token field; fall through to the rejection below.
      }
    }
    throw AssertionError(
      '$value is not a ZuraffaFilePickerPlatform constructed through '
      'its base class.',
    );
  }

  /// Opens the file picker; returns one descriptor map per picked file,
  /// or `null` when the user dismissed the picker.
  Future<List<Map<Object?, Object?>>?> pickFiles(Map<Object?, Object?> options);

  /// Opens the save flow; returns the saved path, or `null` when the
  /// user dismissed it.
  Future<String?> saveFile(Map<Object?, Object?> options);

  /// Opens the directory picker; returns the path, or `null` when the
  /// user dismissed it.
  Future<String?> pickDirectory(String? initialDirectory);

  /// Releases every native resource this implementation holds (channel
  /// handlers, subscriptions, native handles). Idempotent, never throws.
  @override
  Future<void> dispose() async {}
}

/// The fallback used when no platform package registered — every
/// operation reports "dismissed". This makes the interface safe to
/// depend on before a platform package loads (tests, pure-Dart hosts).
class DefaultZuraffaFilePickerPlatform extends ZuraffaFilePickerPlatform {
  @override
  Future<List<Map<Object?, Object?>>?> pickFiles(
    Map<Object?, Object?> options,
  ) async => null;

  @override
  Future<String?> saveFile(Map<Object?, Object?> options) async => null;

  @override
  Future<String?> pickDirectory(String? initialDirectory) async => null;
}

/// A typed platform-boundary failure raised by an implementation's channel
/// client: the native error code and message, plus the original error for
/// diagnosis.
///
/// It is the pure-Dart shape the interface can define without Flutter: an
/// implementation catches its own `PlatformException` /
/// `MissingPluginException`, wraps it here, and the app-facing adapter maps
/// this onto the kernel's [AppFailure] vocabulary. A raw exception never
/// crosses the platform boundary.
final class FilePickerPlatformFailure implements Exception {
  /// Creates a typed failure carrying the native [code] and [message].
  const FilePickerPlatformFailure({
    required this.code,
    required this.message,
    this.cause,
  });

  /// The native error code (`PlatformException.code`, or a synthetic code
  /// such as `unavailable` for a missing registration).
  final String code;

  /// The human-readable message from the native side.
  final String message;

  /// The original error object, kept for diagnosis.
  final Object? cause;

  @override
  String toString() => 'FilePickerPlatformFailure($code): $message';
}
