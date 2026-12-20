// Contract suite for the pure-Dart platform interface.
//
// Wire vocabulary · default fallback · instance registry · family token ·
// the reusable conformance subject.
import 'package:test/test.dart';
import 'package:zuraffa_file_picker_platform_interface/zuraffa_file_picker_platform_interface.dart';

/// A scripted platform: records every request and replies from fields the
/// tests prepare.
class _ScriptedFilePickerPlatform extends ZuraffaFilePickerPlatform {
  List<Map<Object?, Object?>>? pickReply;
  String? saveReply;
  String? directoryReply;

  final receivedMethods = <String>[];
  final receivedArgs = <Object?>[];

  @override
  Future<List<Map<Object?, Object?>>?> pickFiles(
    Map<Object?, Object?> options,
  ) async {
    receivedMethods.add(FilePickerWire.pickFiles);
    receivedArgs.add(options);
    return pickReply;
  }

  @override
  Future<String?> saveFile(Map<Object?, Object?> options) async {
    receivedMethods.add(FilePickerWire.saveFile);
    receivedArgs.add(options);
    return saveReply;
  }

  @override
  Future<String?> pickDirectory(String? initialDirectory) async {
    receivedMethods.add(FilePickerWire.pickDirectory);
    receivedArgs.add(initialDirectory);
    return directoryReply;
  }
}

/// A lookalike that implements the contract without going through its
/// token-holding constructor.
class _Lookalike implements ZuraffaFilePickerPlatform {
  @override
  Future<List<Map<Object?, Object?>>?> pickFiles(
    Map<Object?, Object?> options,
  ) async => null;

  @override
  Future<String?> saveFile(Map<Object?, Object?> options) async => null;

  @override
  Future<String?> pickDirectory(String? initialDirectory) async => null;

  @override
  Future<void> dispose() async {}
}

void main() {
  tearDown(() {
    ZuraffaFilePickerPlatform.instance = DefaultZuraffaFilePickerPlatform();
  });

  group('wire vocabulary', () {
    test('method names are the three picker operations', () {
      expect(FilePickerWire.pickFiles, 'pickFiles');
      expect(FilePickerWire.saveFile, 'saveFile');
      expect(FilePickerWire.pickDirectory, 'pickDirectory');
    });

    test('request keys cover every option field', () {
      expect(FilePickerWire.type, 'type');
      expect(FilePickerWire.allowedExtensions, 'allowedExtensions');
      expect(FilePickerWire.multiple, 'multiple');
      expect(FilePickerWire.initialDirectory, 'initialDirectory');
      expect(FilePickerWire.source, 'source');
      expect(FilePickerWire.fileName, 'fileName');
      expect(FilePickerWire.bytes, 'bytes');
    });

    test('descriptor keys cover every picked-file field', () {
      expect(FilePickerWire.path, 'path');
      expect(FilePickerWire.name, 'name');
      expect(FilePickerWire.size, 'size');
      expect(FilePickerWire.mimeType, 'mimeType');
    });
  });

  group('platform instance registry', () {
    test('defaults to the dismissed fallback', () async {
      expect(
        ZuraffaFilePickerPlatform.instance,
        isA<DefaultZuraffaFilePickerPlatform>(),
      );
      expect(
        await ZuraffaFilePickerPlatform.instance.pickFiles(const {}),
        isNull,
      );
      expect(
        await ZuraffaFilePickerPlatform.instance.saveFile(const {}),
        isNull,
      );
      expect(
        await ZuraffaFilePickerPlatform.instance.pickDirectory(null),
        isNull,
      );
      await ZuraffaFilePickerPlatform.instance.dispose();
    });

    test('platform packages swap the instance at registration', () async {
      final scripted = _ScriptedFilePickerPlatform();
      ZuraffaFilePickerPlatform.instance = scripted;
      expect(identical(ZuraffaFilePickerPlatform.instance, scripted), isTrue);
      expect(
        await ZuraffaFilePickerPlatform.instance.pickDirectory('/x'),
        isNull,
      );
    });

    test('a lookalike cannot replace the contract', () {
      expect(
        () => ZuraffaFilePickerPlatform.instance = _Lookalike(),
        throwsA(isA<AssertionError>()),
      );
      expect(
        ZuraffaFilePickerPlatform.instance,
        isA<DefaultZuraffaFilePickerPlatform>(),
      );
    });

    test('verifyToken accepts a subclass and rejects a lookalike', () {
      expect(
        () => ZuraffaFilePickerPlatform.verifyToken(
          _ScriptedFilePickerPlatform(),
        ),
        returnsNormally,
      );
      expect(
        () => ZuraffaFilePickerPlatform.verifyToken(_Lookalike()),
        throwsA(isA<AssertionError>()),
      );
    });
  });

  group('typed platform failure', () {
    test('carries the native code, message and cause', () {
      final cause = StateError('boom');
      final failure = FilePickerPlatformFailure(
        code: 'permission_denied',
        message: 'no access',
        cause: cause,
      );
      expect(failure.code, 'permission_denied');
      expect(failure.message, 'no access');
      expect(failure.cause, same(cause));
      expect(failure.toString(), contains('permission_denied'));
    });
  });
}
