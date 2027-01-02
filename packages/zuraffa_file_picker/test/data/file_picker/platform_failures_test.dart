// Typed boundary failure mapping: the pure-Dart platform failure (and any
// other boundary error) becomes a kernel AppFailure with its vendor code.
import 'package:test/test.dart';
import 'package:zuraffa_core/zuraffa_core.dart';
import 'package:zuraffa_file_picker/zuraffa_file_picker.dart';
import 'package:zuraffa_file_picker_platform_interface/zuraffa_file_picker_platform_interface.dart';

/// A platform whose every operation throws [error] at the boundary.
class _ThrowingFilePickerPlatform extends ZuraffaFilePickerPlatform {
  _ThrowingFilePickerPlatform(this.error);

  final Object error;

  @override
  Future<List<Map<Object?, Object?>>?> pickFiles(
    Map<Object?, Object?> options,
  ) async => throw error;

  @override
  Future<String?> saveFile(Map<Object?, Object?> options) async => throw error;

  @override
  Future<String?> pickDirectory(String? initialDirectory) async => throw error;
}

void main() {
  final context = ZfaContext.root();

  tearDown(() {
    ZuraffaFilePickerPlatform.instance = DefaultZuraffaFilePickerPlatform();
  });

  group('boundary failure mapping (v8 typed failures)', () {
    Future<Result<FilePickResult, AppFailure>> pickWithError(Object error) =>
        MethodChannelFilePickerAdapter(
          platform: _ThrowingFilePickerPlatform(error),
        ).pickFiles(const FilePickOptions(), context);

    test('a permission denial becomes PolicyDeniedFailure', () async {
      final result = await pickWithError(
        const FilePickerPlatformFailure(
          code: 'permission_denied',
          message: 'no access',
        ),
      );
      expect(result.errorOrNull, isA<PolicyDeniedFailure>());
      expect(result.errorOrNull!.code, 'permission_denied');
    });

    test('a deadline becomes TimeoutFailure', () async {
      final result = await pickWithError(
        const FilePickerPlatformFailure(code: 'timeout', message: 'late'),
      );
      expect(result.errorOrNull, isA<TimeoutFailure>());
    });

    test(
      'a transport error becomes NetworkFailure with its vendor code',
      () async {
        final result = await pickWithError(
          const FilePickerPlatformFailure(
            code: 'network_reset',
            message: 'socket closed',
          ),
        );
        final failure = result.errorOrNull;
        expect(failure, isA<NetworkFailure>());
        expect(failure!.code, 'network_reset');
        expect((failure as NetworkFailure).vendorCode, 'network_reset');
      },
    );

    test('expired credentials become UnauthenticatedFailure', () async {
      final result = await pickWithError(
        const FilePickerPlatformFailure(code: 'auth_expired', message: 'exp'),
      );
      expect(result.errorOrNull, isA<UnauthenticatedFailure>());
    });

    test('a missing plugin is an unavailable UnexpectedFailure', () async {
      final result = await pickWithError(
        const FilePickerPlatformFailure(
          code: 'unavailable',
          message: 'no implementation',
        ),
      );
      expect(result.errorOrNull, isA<UnexpectedFailure>());
      expect(result.errorOrNull!.code, 'unavailable');
    });

    test(
      'an unknown platform code is preserved on UnexpectedFailure',
      () async {
        final result = await pickWithError(
          const FilePickerPlatformFailure(
            code: 'weird_native_error',
            message: 'boom',
          ),
        );
        expect(result.errorOrNull, isA<UnexpectedFailure>());
        expect(result.errorOrNull!.code, 'weird_native_error');
        expect(result.errorOrNull!.message, 'boom');
      },
    );

    test('an arbitrary thrown error still becomes a typed failure', () async {
      final result = await pickWithError(StateError('bad state'));
      expect(result.errorOrNull, isNotNull);
    });

    test('mapPlatformError is idempotent on an AppFailure', () {
      const failure = TimeoutFailure(message: 'late');
      expect(mapPlatformError(failure), same(failure));
    });

    test(
      'missing_allowed_extensions is preserved on UnexpectedFailure (issue 40)',
      () {
        final failure = mapPlatformError(
          const FilePickerPlatformFailure(
            code: 'missing_allowed_extensions',
            message: 'missing',
          ),
        );
        expect(failure, isA<UnexpectedFailure>());
        expect(failure.code, 'missing_allowed_extensions');
      },
    );

    test('missing_plugin / missingplugin map to unavailable', () {
      for (final code in ['missing_plugin', 'missingplugin']) {
        final failure = mapPlatformError(
          FilePickerPlatformFailure(code: code, message: 'missing'),
        );
        expect(failure, isA<UnexpectedFailure>(), reason: code);
        expect(failure.code, 'unavailable', reason: code);
      }
    });
  });
}
