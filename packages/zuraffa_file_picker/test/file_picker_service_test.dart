import 'package:test/test.dart';
import 'package:zuraffa_core/zuraffa_core.dart';
import 'package:zuraffa_file_picker/zuraffa_file_picker.dart';

/// Dedicated tests for [FilePickerService] (the app-facing service), pinned
/// to its ZFA006 contract: every operation takes a required non-nullable
/// [ZfaContext] last and answers a typed [Result].
///
/// The service was realigned with its port/adapters/usecases (required
/// non-nullable ZfaContext, no silent root default); callers pass an explicit
/// context, and `ZfaContext.root()` reproduces the previous convenience.
void main() {
  group('FilePickerService (ZFA006 contract)', () {
    test('pickFiles routes options and context through the port', () async {
      final adapter = InMemoryFilePickerAdapter()
        ..setNextPickResult(FilePickResult(files: [_file('a.png')]));
      final service = FilePickerService(port: adapter);

      final result = await service.pickFiles(
        const FilePickOptions(type: FileType.image),
        ZfaContext.root(),
      );

      expect(result.isOk, isTrue);
      expect(
        adapter.lastPickOptions,
        const FilePickOptions(type: FileType.image),
      );
    });

    test('saveFile routes options and context through the port', () async {
      final adapter = InMemoryFilePickerAdapter()
        ..setNextSavePath('/tmp/out.pdf');
      final service = FilePickerService(port: adapter);

      final result = await service.saveFile(
        const FileSaveOptions(fileName: 'out.pdf'),
        ZfaContext.root(),
      );

      expect(result.valueOrNull, '/tmp/out.pdf');
    });

    test(
      'pickDirectory routes initialDirectory and context through the port',
      () async {
        final adapter = InMemoryFilePickerAdapter()
          ..setNextDirectory('/tmp/dir');
        final service = FilePickerService(port: adapter);

        final result = await service.pickDirectory(
          initialDirectory: '/tmp/start',
          context: ZfaContext.root(),
        );

        expect(result.valueOrNull, '/tmp/dir');
        expect(adapter.lastDirectoryInitial, '/tmp/start');
      },
    );

    test('custom type without allowedExtensions is a typed Err', () async {
      final service = FilePickerService(port: InMemoryFilePickerAdapter());

      final result = await service.pickFiles(
        const FilePickOptions(type: FileType.custom),
        ZfaContext.root(),
      );

      expect(result.isErr, isTrue);
      expect(result.errorOrNull?.code, 'missing_allowed_extensions');
    });

    test(
      'a cancelled context surfaces a CancelledFailure from the port',
      () async {
        final adapter = InMemoryFilePickerAdapter()
          ..setNextPickResult(FilePickResult(files: [_file('a.png')]))
          ..setNextSavePath('/tmp/out.pdf')
          ..setNextDirectory('/tmp/dir');
        final service = FilePickerService(port: adapter);
        final cancelled = ZfaContext.root(
          cancellation: CancellationToken()..cancel('canceled'),
        );

        // The service forwards the cancelled context; the port answers
        // CancelledFailure (mirrors the adapter-level contract).
        expect(
          (await service.pickFiles(
            const FilePickOptions(),
            cancelled,
          )).errorOrNull,
          isA<CancelledFailure>(),
        );
        expect(
          (await service.saveFile(
            const FileSaveOptions(),
            cancelled,
          )).errorOrNull,
          isA<CancelledFailure>(),
        );
        expect(
          (await service.pickDirectory(context: cancelled)).errorOrNull,
          isA<CancelledFailure>(),
        );
        expect(adapter.lastPickOptions, isNotNull);
      },
    );

    test('propagates a port failure unchanged', () async {
      final failure = AppFailure.timeout(message: 'picker timed out');
      final adapter = InMemoryFilePickerAdapter()..setNextFailure(failure);
      final service = FilePickerService(port: adapter);

      final result = await service.saveFile(
        const FileSaveOptions(),
        ZfaContext.root(),
      );

      expect(result.errorOrNull, same(failure));
    });
  });
}

PickedFile _file(String name) => PickedFile.fromTrusted(
  path: '/tmp/$name',
  name: name,
  size: 128,
  mimeType: 'application/octet-stream',
);
