import 'package:test/test.dart';
import 'package:zuraffa_core/zuraffa_core.dart';
import 'package:zuraffa_file_picker/zuraffa_file_picker.dart';

/// Dedicated tests for [FilePickerModule] (the Zuraffa v8 module), pinned to
/// its composition/lifecycle contract.
void main() {
  group('FilePickerModule', () {
    test(
      'composes with an injected port and exposes a conforming service',
      () async {
        final port = InMemoryFilePickerAdapter()..setNextSavePath('/tmp/m.pdf');
        final module = FilePickerModule(port: port);

        expect(module.id, 'zuraffa_file_picker');
        expect(identical(module.port, port), isTrue);
        expect(module.service, isA<FilePickerService>());
      },
    );

    test(
      'start/stop are idempotent and the service routes through the injected port',
      () async {
        final port = InMemoryFilePickerAdapter()..setNextSavePath('/tmp/m.pdf');
        final module = FilePickerModule(port: port);

        expect(module.id, 'zuraffa_file_picker');
        expect(identical(module.port, port), isTrue);
        expect(module.service, isA<FilePickerService>());

        expect((await module.start(ZfaContext.root())).isOk, isTrue);
        // While running, the module service routes through the injected port.
        final routed = await module.service.saveFile(
          const FileSaveOptions(fileName: 'm.pdf'),
          ZfaContext.root(),
        );
        expect(routed.valueOrNull, '/tmp/m.pdf');

        await module.stop();
        await module.stop(); // idempotent
      },
    );

    test('the module service routes through the injected port', () async {
      final port = InMemoryFilePickerAdapter()
        ..setNextPickResult(FilePickResult(files: [_file('b.png')]));
      final module = FilePickerModule(port: port);

      final result = await module.service.pickFiles(
        const FilePickOptions(type: FileType.image),
        ZfaContext.root(),
      );

      expect(result.isOk, isTrue);
      expect(result.valueOrNull!.files.single.name, 'b.png');
    });
  });
}

PickedFile _file(String name) => PickedFile.fromTrusted(
  path: '/tmp/$name',
  name: name,
  size: 128,
  mimeType: 'application/octet-stream',
);
