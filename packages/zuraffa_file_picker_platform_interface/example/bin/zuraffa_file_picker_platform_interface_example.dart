import 'dart:io';

import 'package:zuraffa_core/zuraffa_core.dart';
import 'package:zuraffa_file_picker_platform_interface/testing.dart'
    as pi_testing;
import 'package:zuraffa_file_picker_platform_interface/zuraffa_file_picker_platform_interface.dart';

void _check(bool condition, String message) {
  if (!condition) {
    throw StateError('Assertion failed: $message');
  }
}

void _checkThrowsAssertionError(void Function() fn, String message) {
  try {
    fn();
  } on AssertionError {
    return;
  }
  throw StateError('Expected AssertionError: $message');
}

class _FakePlatform extends ZuraffaFilePickerPlatform {
  List<Map<Object?, Object?>>? nextPick;
  String? nextSave;
  String? nextDirectory;
  String? lastMethod;
  Object? lastArgs;
  bool disposed = false;

  @override
  Future<List<Map<Object?, Object?>>?> pickFiles(
    Map<Object?, Object?> options,
  ) async {
    lastMethod = FilePickerWire.pickFiles;
    lastArgs = options;
    return nextPick;
  }

  @override
  Future<String?> saveFile(Map<Object?, Object?> options) async {
    lastMethod = FilePickerWire.saveFile;
    lastArgs = options;
    return nextSave;
  }

  @override
  Future<String?> pickDirectory(String? initialDirectory) async {
    lastMethod = FilePickerWire.pickDirectory;
    lastArgs = initialDirectory;
    return nextDirectory;
  }

  @override
  Future<void> dispose() async {
    disposed = true;
  }
}

/// Implements the contract without calling the token-holding base constructor.
class _LookalikePlatform implements ZuraffaFilePickerPlatform {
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

class _FakeModule extends ZfaModule {
  @override
  String get id => 'fake_file_picker_platform_example';

  @override
  Set<String> get dependsOn => const <String>{};

  @override
  void registerDescriptors(ZfaTypeRegistry registry) {}

  @override
  void configure(ZfaBootstrapBuilder builder) {}

  @override
  Future<Result<void, AppFailure>> start(ZfaContext context) async =>
      const Ok<void, AppFailure>(null);

  @override
  Future<void> stop() async {}
}

Future<void> _verifyReq06() async {
  // Wire vocabulary constants.
  _check(FilePickerWire.pickFiles == 'pickFiles', 'pickFiles wire name');
  _check(FilePickerWire.saveFile == 'saveFile', 'saveFile wire name');
  _check(
    FilePickerWire.pickDirectory == 'pickDirectory',
    'pickDirectory wire name',
  );
  _check(FilePickerWire.type == 'type', 'type wire key');
  _check(
    FilePickerWire.allowedExtensions == 'allowedExtensions',
    'allowedExtensions wire key',
  );
  _check(FilePickerWire.multiple == 'multiple', 'multiple wire key');
  _check(
    FilePickerWire.initialDirectory == 'initialDirectory',
    'initialDirectory wire key',
  );
  _check(FilePickerWire.source == 'source', 'source wire key');
  _check(FilePickerWire.fileName == 'fileName', 'fileName wire key');
  _check(FilePickerWire.bytes == 'bytes', 'bytes wire key');
  _check(FilePickerWire.path == 'path', 'path descriptor key');
  _check(FilePickerWire.name == 'name', 'name descriptor key');
  _check(FilePickerWire.size == 'size', 'size descriptor key');
  _check(FilePickerWire.mimeType == 'mimeType', 'mimeType descriptor key');

  // Default fallback behaves safely without a native plugin.
  final fallback = ZuraffaFilePickerPlatform.instance;
  _check(
    fallback is DefaultZuraffaFilePickerPlatform,
    'default instance is DefaultZuraffaFilePickerPlatform',
  );
  _check(await fallback.pickFiles(const {}) == null, 'default pickFiles null');
  _check(await fallback.saveFile(const {}) == null, 'default saveFile null');
  _check(
    await fallback.pickDirectory('/tmp') == null,
    'default pickDirectory null',
  );
  await fallback.dispose();

  // Token verification accepts subclasses and rejects lookalikes.
  final fake = _FakePlatform()
    ..nextPick = [
      {
        FilePickerWire.path: '/tmp/sample.pdf',
        FilePickerWire.name: 'sample.pdf',
        FilePickerWire.size: 4096,
        FilePickerWire.mimeType: 'application/pdf',
      },
    ]
    ..nextSave = '/tmp/out.pdf'
    ..nextDirectory = '/tmp/docs';

  ZuraffaFilePickerPlatform.verifyToken(fake);
  _checkThrowsAssertionError(
    () => ZuraffaFilePickerPlatform.verifyToken(_LookalikePlatform()),
    'verifyToken rejects lookalike',
  );
  _checkThrowsAssertionError(
    () => ZuraffaFilePickerPlatform.instance = _LookalikePlatform(),
    'instance setter rejects lookalike',
  );

  // Swap instance, round-trip wire maps, then reset.
  ZuraffaFilePickerPlatform.instance = fake;
  final picked = await ZuraffaFilePickerPlatform.instance.pickFiles(const {
    FilePickerWire.type: 'custom',
    FilePickerWire.allowedExtensions: ['pdf'],
    FilePickerWire.multiple: false,
    FilePickerWire.source: 'document',
  });
  _check(fake.lastMethod == FilePickerWire.pickFiles, 'recorded pickFiles');
  _check(
    picked != null && picked.single[FilePickerWire.name] == 'sample.pdf',
    'picked descriptor round-trip',
  );
  _check(
    await ZuraffaFilePickerPlatform.instance.saveFile(const {
          FilePickerWire.fileName: 'out.pdf',
        }) ==
        '/tmp/out.pdf',
    'saveFile round-trip',
  );
  _check(
    await ZuraffaFilePickerPlatform.instance.pickDirectory('/tmp') ==
        '/tmp/docs',
    'pickDirectory round-trip',
  );
  await fake.dispose();
  _check(fake.disposed, 'dispose sets flag');

  // Typed platform failure preserves code, message, and cause.
  final rootCause = StateError('native boom');
  final failure = FilePickerPlatformFailure(
    code: 'permission_denied',
    message: 'Access denied',
    cause: rootCause,
  );
  _check(failure.code == 'permission_denied', 'failure code');
  _check(failure.message == 'Access denied', 'failure message');
  _check(identical(failure.cause, rootCause), 'failure cause identity');
  _check(
    failure.toString().contains('permission_denied'),
    'failure toString includes code',
  );

  ZuraffaFilePickerPlatform.instance = DefaultZuraffaFilePickerPlatform();
  stdout.writeln(
    '[PASS] REQ-06: Platform contract, wire vocabulary, token checks, and FilePickerPlatformFailure',
  );
}

Future<void> _verifyReq07() async {
  // Confirm testing.dart and the main barrel export the exact same symbol.
  _check(
    identical(
      FilePickerPlatformConformanceSubject,
      pi_testing.FilePickerPlatformConformanceSubject,
    ),
    'testing.dart re-exports identical FilePickerPlatformConformanceSubject',
  );

  final module = _FakeModule();
  final fakePort = _FakePlatform();
  var registered = false;
  var activeResources = 0;

  final subject = pi_testing.FilePickerPlatformConformanceSubject(
    name: 'fake_file_picker_platform',
    module: module,
    register: () {
      ZuraffaFilePickerPlatform.instance = fakePort;
      registered = true;
      activeResources = 1;
    },
    boundPort: () => ZuraffaFilePickerPlatform.instance,
    invoke: (context) async {
      final aborted = context.abortFailure;
      if (aborted != null) return Err(aborted);
      final files = await ZuraffaFilePickerPlatform.instance.pickFiles(
        const {},
      );
      return Ok<Object?, AppFailure>(files);
    },
    platformErrors: const {
      FilePickerPlatformFailure(
        code: 'unavailable',
        message: 'No plugin registered',
      ): 'unavailable',
    },
    liveResourceCount: () => activeResources,
  );

  _check(subject.name == 'fake_file_picker_platform', 'subject name');
  _check(identical(subject.module, module), 'subject module');
  _check(subject.platformErrors.length == 1, 'subject platformErrors');

  final bound = subject.registerWith();
  _check(registered, 'registerWith invoked callback');
  _check(identical(bound, fakePort), 'registerWith returns bound port');
  _check(subject.liveResourceCount == 1, 'liveResourceCount updated');

  final liveResult = await subject.invoke(subject.liveContext());
  _check(liveResult.isOk, 'live invoke succeeds');

  final cancelledResult = await subject.invoke(subject.cancelledContext());
  _check(cancelledResult.isErr, 'cancelled invoke yields Err');

  // Verify non-conforming platform return shape fails predictably when checked.
  final nonConforming = pi_testing.FilePickerPlatformConformanceSubject(
    name: 'non_conforming_fake',
    module: module,
    register: () {},
    boundPort: () => null,
    invoke: (context) async => const Ok<Object?, AppFailure>(null),
    platformErrors: const {},
    liveResourceCount: () => 0,
  );
  _check(
    nonConforming.registerWith() == null,
    'non-conforming subject reports null boundPort',
  );

  ZuraffaFilePickerPlatform.instance = DefaultZuraffaFilePickerPlatform();
  stdout.writeln(
    '[PASS] REQ-07: Pure-Dart FilePickerPlatformConformanceSubject via testing.dart and main barrel',
  );
}

Future<void> main() async {
  try {
    await _verifyReq06();
    await _verifyReq07();
    stdout.writeln('ALL CHECKS PASSED');
  } catch (error, stackTrace) {
    stderr.writeln('VERIFICATION FAILED: $error\n$stackTrace');
    exitCode = 1;
  }
}
