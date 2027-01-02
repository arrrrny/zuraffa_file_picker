// Behavioral suite for spec 001-file-picker-port — pure Dart, no Flutter.
//
// FR-001 port contract · FR-002 entities · FR-003 use case ·
// FR-004 file type · FR-005 in-memory adapter · FR-006 ZfaModule
// composition (v8: constructor-injected ports, no service locator).
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:zuraffa_core/zuraffa_core.dart';
import 'package:zuraffa_file_picker/zuraffa_file_picker.dart';

PickedFile _file(String name) => PickedFile.fromTrusted(
  path: '/tmp/$name',
  name: name,
  size: 128,
  mimeType: 'application/octet-stream',
);

void main() {
  final context = ZfaContext.root();

  group('file type enum (FR-004)', () {
    test('exposes exactly the six built-in filters', () {
      expect(FileType.values.map((t) => t.name), [
        'any',
        'media',
        'image',
        'video',
        'audio',
        'custom',
      ]);
    });
  });

  group('picked-file entity (FR-002)', () {
    test('carries path, name, size and an optional mime type', () {
      final file = PickedFile.fromTrusted(
        path: '/tmp/a.png',
        name: 'a.png',
        size: 128,
        mimeType: 'image/png',
      );
      expect(file.path, '/tmp/a.png');
      expect(file.name, 'a.png');
      expect(file.size, 128);
      expect(file.mimeType, 'image/png');
      expect(
        PickedFile.fromTrusted(
          path: '/tmp/a.bin',
          name: 'a.bin',
          size: 1,
        ).mimeType,
        isNull,
      );
    });

    test('copyWith replaces only the given fields', () {
      final file = _file('a.png');
      final renamed = file.copyWith(name: 'b.png');
      expect(renamed.name, 'b.png');
      expect(renamed.path, file.path);
      expect(renamed.size, file.size);
    });

    test('equality and hashCode follow the fields', () {
      expect(_file('a.png'), equals(_file('a.png')));
      expect(_file('a.png'), isNot(equals(_file('b.png'))));
      expect(_file('a.png').hashCode, equals(_file('a.png').hashCode));
    });

    test('JSON round-trips', () {
      final file = PickedFile.fromTrusted(
        path: '/tmp/a.png',
        name: 'a.png',
        size: 128,
        mimeType: 'image/png',
      );
      final restored = PickedFile.fromJson(file.toJson()).getOrThrow();
      expect(restored, equals(file));
    });
  });

  group('pick result (FR-001 cancellation semantics)', () {
    test('a dismissed picker is an empty result, not a failure', () {
      expect(FilePickResult.canceled.isCanceled, isTrue);
      expect(FilePickResult().isCanceled, isTrue);
      expect(FilePickResult(files: [_file('a.png')]).isCanceled, isFalse);
    });
  });

  group('in-memory adapter (FR-005)', () {
    test('every operation defaults to "user canceled"', () async {
      final adapter = InMemoryFilePickerAdapter();
      final picked = await adapter.pickFiles(const FilePickOptions(), context);
      expect(
        picked.getOrElse(() => fail('unexpected failure')).isCanceled,
        isTrue,
      );
      expect(
        (await adapter.saveFile(const FileSaveOptions(), context)).valueOrNull,
        isNull,
      );
      expect((await adapter.pickDirectory(context)).valueOrNull, isNull);
    });

    test('scripts a one-shot pick result, then cancels again', () async {
      final adapter = InMemoryFilePickerAdapter()
        ..setNextPickResult(FilePickResult(files: [_file('a.png')]));
      final first = await adapter.pickFiles(const FilePickOptions(), context);
      expect(
        first.getOrElse(() => fail('unexpected failure')).files.single.name,
        'a.png',
      );
      final second = await adapter.pickFiles(const FilePickOptions(), context);
      expect(
        second.getOrElse(() => fail('unexpected failure')).isCanceled,
        isTrue,
      );
    });

    test('scripts one-shot save and directory outcomes', () async {
      final adapter = InMemoryFilePickerAdapter()
        ..setNextSavePath('/tmp/out.pdf')
        ..setNextDirectory('/tmp/docs');
      expect(
        (await adapter.saveFile(const FileSaveOptions(), context)).valueOrNull,
        '/tmp/out.pdf',
      );
      expect(
        (await adapter.saveFile(const FileSaveOptions(), context)).valueOrNull,
        isNull,
      );
      expect((await adapter.pickDirectory(context)).valueOrNull, '/tmp/docs');
      expect((await adapter.pickDirectory(context)).valueOrNull, isNull);
    });

    test('scripts a typed failure for the next call', () async {
      final adapter = InMemoryFilePickerAdapter()
        ..setNextFailure(
          AppFailure.policyDenied(message: 'no access', code: 'permission'),
        );
      final result = await adapter.pickFiles(const FilePickOptions(), context);
      expect(result.errorOrNull, isA<PolicyDeniedFailure>());
      // One-shot: the next call is canceled, not failed.
      final next = await adapter.pickFiles(const FilePickOptions(), context);
      expect(next.errorOrNull, isNull);
      expect(
        next.getOrElse(() => fail('unexpected failure')).isCanceled,
        isTrue,
      );
    });

    test('records the options each call received', () async {
      const options = FilePickOptions(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
        multiple: true,
      );
      final adapter = InMemoryFilePickerAdapter();
      await adapter.pickFiles(options, context);
      expect(adapter.lastPickOptions, same(options));
      expect(adapter.lastPickOptions!.type, FileType.custom);

      const save = FileSaveOptions(fileName: 'out.pdf');
      await adapter.saveFile(save, context);
      expect(adapter.lastSaveOptions, same(save));

      await adapter.pickDirectory(context, initialDirectory: '/tmp');
      expect(adapter.lastDirectoryInitial, '/tmp');
    });

    test('reset() clears scripts and recorded calls', () async {
      final adapter = InMemoryFilePickerAdapter()
        ..setNextPickResult(FilePickResult(files: [_file('a.png')]));
      await adapter.pickFiles(const FilePickOptions(), context);
      expect(adapter.lastPickOptions, isNotNull);
      adapter.reset();
      expect(adapter.lastPickOptions, isNull);
      final result = await adapter.pickFiles(const FilePickOptions(), context);
      expect(
        result.getOrElse(() => fail('unexpected failure')).isCanceled,
        isTrue,
      );
    });
  });

  group('FilePickerService (FR-001/FR-004)', () {
    test('routes through the injected port', () async {
      final adapter = InMemoryFilePickerAdapter()
        ..setNextPickResult(FilePickResult(files: [_file('a.png')]));
      final picker = FilePickerService(port: adapter);
      final result = await picker.pickFiles(
        const FilePickOptions(),
        ZfaContext.root(),
      );
      expect(
        result.getOrElse(() => fail('unexpected failure')).files.single.name,
        'a.png',
      );
    });

    test('defaults to the in-memory adapter', () async {
      final picker = FilePickerService();
      expect(picker.port, isA<InMemoryFilePickerAdapter>());
      final result = await picker.pickFiles(
        const FilePickOptions(),
        ZfaContext.root(),
      );
      expect(
        result.getOrElse(() => fail('unexpected failure')).isCanceled,
        isTrue,
      );
    });

    test('custom type without extensions is a typed failure', () async {
      final picker = FilePickerService();
      final result = await picker.pickFiles(
        const FilePickOptions(type: FileType.custom),
        ZfaContext.root(),
      );
      expect(result.errorOrNull?.code, 'missing_allowed_extensions');
      expect(result.errorOrNull, isA<UnexpectedFailure>());
    });

    test('custom type with extensions passes through', () async {
      final adapter = InMemoryFilePickerAdapter();
      final picker = FilePickerService(port: adapter);
      await picker.pickFiles(
        const FilePickOptions(
          type: FileType.custom,
          allowedExtensions: ['pdf'],
        ),
        ZfaContext.root(),
      );
      expect(adapter.lastPickOptions!.allowedExtensions, ['pdf']);
    });

    test('propagates a port failure unchanged', () async {
      final failure = AppFailure.timeout(message: 'picker timed out');
      final adapter = InMemoryFilePickerAdapter()..setNextFailure(failure);
      final picker = FilePickerService(port: adapter);
      final result = await picker.saveFile(
        const FileSaveOptions(),
        ZfaContext.root(),
      );
      expect(result.errorOrNull, same(failure));
    });
  });

  group('PickFilesUseCase (FR-003)', () {
    test('returns the port result under the given context', () async {
      final adapter = InMemoryFilePickerAdapter()
        ..setNextPickResult(FilePickResult(files: [_file('a.png')]));
      final useCase = PickFilesUseCase(adapter);
      final result = await useCase(
        const FilePickOptions(type: FileType.image),
        context,
      );
      expect(
        result.getOrElse(() => fail('unexpected failure')).files.single.name,
        'a.png',
      );
      expect(adapter.lastPickOptions!.type, FileType.image);
    });
  });

  group('FilePickerModule (FR-006, ZfaModule)', () {
    tearDown(() async {
      // Restore the pure-Dart default: release whatever port a case
      // registered so the next one starts from the in-memory adapter.
      await filePickerPorts.resetForTesting();
    });

    test('declares its id and no dependencies', () {
      final module = FilePickerModule();
      expect(module.id, 'zuraffa_file_picker');
      expect(module.dependsOn, isEmpty);
      expect(module.port, isA<InMemoryFilePickerAdapter>());
    });

    test('registers the PickedFile descriptor', () {
      final registry = ZfaTypeRegistry();
      FilePickerModule().registerDescriptors(registry);
      expect(registry.contains('PickedFile'), isTrue);
      expect(registry.require('PickedFile').typeName, 'PickedFile');
    });

    test('configure contributes nothing cross-cutting', () {
      final builder = ZfaBootstrapBuilder();
      FilePickerModule().configure(builder);
      expect(builder.storeAdapters, isEmpty);
      expect(builder.failureClassifiers, isEmpty);
      expect(builder.reactionRegistrars, isEmpty);
    });

    test('start is Ok and stop is idempotent', () async {
      final module = FilePickerModule();
      final started = await module.start(context);
      expect(started.isOk, isTrue);
      await module.stop();
      await module.stop();
      // Safe when start() never ran either.
      final fresh = FilePickerModule();
      await fresh.stop();
    });

    test('an injected port wins over every default', () {
      final adapter = InMemoryFilePickerAdapter();
      final module = FilePickerModule(port: adapter);
      expect(module.port, same(adapter));
      expect(module.service.port, same(adapter));
    });

    test('the platform registry supplies the default port', () {
      final adapter = InMemoryFilePickerAdapter();
      filePickerPorts.register(adapter);
      expect(FilePickerModule().port, same(adapter));
    });
  });

  group('port lifecycle and convenience surface', () {
    test(
      'saveFile and pickDirectory accept an explicit root context',
      () async {
        final adapter = InMemoryFilePickerAdapter()
          ..setNextSavePath('/tmp/out.png')
          ..setNextDirectory('/tmp/dir');
        final service = FilePickerService(port: adapter);

        final saved = await service.saveFile(
          const FileSaveOptions(),
          ZfaContext.root(),
        );
        final directory = await service.pickDirectory(
          initialDirectory: '/tmp/start',
          context: ZfaContext.root(),
        );

        expect(saved.valueOrNull, '/tmp/out.png');
        expect(directory.valueOrNull, '/tmp/dir');
        expect(adapter.lastDirectoryInitial, '/tmp/start');
      },
    );

    test('FileSaveOptions.toString names every field', () {
      final options = FileSaveOptions(
        fileName: 'out.txt',
        initialDirectory: '/tmp',
        bytes: Uint8List(3),
      );
      expect(options.toString(), contains('out.txt'));
      expect(options.toString(), contains('/tmp'));
      expect(options.toString(), contains('3 bytes'));
    });

    test('registerFilePickerPlatformPort installs the adapter', () async {
      final adapter = InMemoryFilePickerAdapter();
      registerFilePickerPlatformPort(() => adapter);
      expect(filePickerPorts.port, same(adapter));
      await filePickerPorts.resetForTesting();
    });

    test('a port without its own dispose inherits the no-op default', () async {
      final port = _BarePort();
      await expectLater(port.dispose(), completes);
      // The default is idempotent like every port's dispose contract.
      await expectLater(port.dispose(), completes);
    });

    test('the in-memory adapter dispose releases its scripts', () async {
      final adapter = InMemoryFilePickerAdapter()..setNextSavePath('/tmp/x');
      await adapter.dispose();
      final saved = await adapter.saveFile(const FileSaveOptions(), context);
      expect(saved.valueOrNull, isNull);
    });

    test('a scripted failure maps on pickDirectory too', () async {
      final adapter = InMemoryFilePickerAdapter()
        ..setNextFailure(AppFailure.policyDenied(message: 'no access'));
      final result = await adapter.pickDirectory(context);
      expect(result.errorOrNull, isA<PolicyDeniedFailure>());
    });

    test('a cancelled context short-circuits every operation', () async {
      final adapter = InMemoryFilePickerAdapter()
        ..setNextSavePath('/tmp/x')
        ..setNextDirectory('/tmp/d');
      final cancelled = ZfaContext.root(
        cancellation: CancellationToken()..cancel(),
      );

      expect(
        (await adapter.saveFile(
          const FileSaveOptions(),
          cancelled,
        )).errorOrNull,
        isA<CancelledFailure>(),
      );
      expect(
        (await adapter.pickDirectory(cancelled)).errorOrNull,
        isA<CancelledFailure>(),
      );
    });
  });
}

/// A minimal port that relies on the interface's default [dispose].
class _BarePort extends FilePickerPort {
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
