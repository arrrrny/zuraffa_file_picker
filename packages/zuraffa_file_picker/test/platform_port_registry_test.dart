// Registry lifecycle regressions for the platform port (PR #11 review).
//
// `filePickerPorts` is process-wide, so every case resets it; the terminal
// dispose case runs last and closes it for this isolate.
import 'package:test/test.dart';
import 'package:zuraffa_core/zuraffa_core.dart';
import 'package:zuraffa_file_picker/zuraffa_file_picker.dart';

/// A platform stand-in that counts the releases the registry performs.
class _PlatformPort extends FilePickerPort {
  int disposeCalls = 0;

  @override
  Future<void> dispose() async {
    disposeCalls++;
  }

  @override
  Future<Result<FilePickResult, AppFailure>> pickFiles(
    FilePickOptions options,
    ZfaContext context,
  ) async => Ok(FilePickResult.canceled);

  @override
  Future<Result<String?, AppFailure>> saveFile(
    FileSaveOptions options,
    ZfaContext context,
  ) async => const Ok(null);

  @override
  Future<Result<String?, AppFailure>> pickDirectory(
    ZfaContext context, {
    String? initialDirectory,
  }) async => const Ok(null);
}

void main() {
  final context = ZfaContext.root();

  tearDown(() async {
    try {
      await filePickerPorts.resetForTesting();
    } on StateError {
      // The last case closed the registry for this isolate.
    }
  });

  test('a reset rebuilds the registered platform port', () async {
    registerFilePickerPlatformPort(_PlatformPort.new);
    final first = filePickerPorts.port;
    expect(first, isA<_PlatformPort>());

    await filePickerPorts.resetForTesting();

    // The registry forgot the cached port, but the registered factory
    // survives: the next read rebuilds the platform port instead of
    // silently downgrading to the in-memory default.
    expect(filePickerPorts.port, isA<_PlatformPort>());
    expect(filePickerPorts.port, isNot(same(first)));
  });

  test('re-registering releases the port it replaces', () async {
    registerFilePickerPlatformPort(_PlatformPort.new);
    final first = filePickerPorts.port as _PlatformPort;

    registerFilePickerPlatformPort(_PlatformPort.new);

    expect(first.disposeCalls, 1);
    expect(filePickerPorts.port, isNot(same(first)));
  });

  test('module stop keeps the platform port for later consumers', () async {
    registerFilePickerPlatformPort(_PlatformPort.new);
    final module = FilePickerModule();
    await module.start(context);
    final before = module.service.port;
    expect(before, isA<_PlatformPort>());

    await module.stop();

    expect(filePickerPorts.port, isA<_PlatformPort>());
    // The service is rebuilt over the restored port, never left holding the
    // disposed one.
    expect(module.service.port, isNot(same(before)));
    expect(module.service.port, isA<_PlatformPort>());
  });

  test('module stop never throws after the registry was disposed', () async {
    final module = FilePickerModule();
    await module.start(context);
    await filePickerPorts.dispose();

    await expectLater(module.stop(), completes);
    await expectLater(module.stop(), completes);
  });
}
