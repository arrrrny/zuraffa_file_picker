import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zuraffa_core/zuraffa_core.dart';
import 'package:zuraffa_file_picker/zuraffa_file_picker.dart';
import 'package:zuraffa_file_picker_macos/zuraffa_file_picker_macos.dart';
import 'package:zuraffa_file_picker_method_channel/zuraffa_file_picker_method_channel.dart';
import 'package:zuraffa_file_picker_platform_interface/zuraffa_file_picker_platform_interface.dart';

import 'package:zuraffa_file_picker_macos_example/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  var failed = false;

  tearDown(() async {
    ZuraffaFilePickerPlatform.instance = DefaultZuraffaFilePickerPlatform();
    messenger.setMockMethodCallHandler(
      MethodChannelZuraffaFilePicker.channel,
      null,
    );
    await filePickerPorts.resetForTesting();
  });

  tearDownAll(() {
    if (!failed) {
      // ignore: avoid_print
      print(
        '[PASS] REQ-09 (macos): ZuraffaFilePickerMacOS registerWith and offline channel round-trip',
      );
      // ignore: avoid_print
      print('ALL CHECKS PASSED');
    }
  });

  test('registerWith wires platform instance and macos-hosted port', () {
    try {
      ZuraffaFilePickerMacOS.registerWith();

      expect(
        ZuraffaFilePickerPlatform.instance,
        isA<MethodChannelZuraffaFilePicker>(),
      );
      final port = FilePickerService().port;
      expect(port, isA<MethodChannelFilePickerAdapter>());
      expect((port as MethodChannelFilePickerAdapter).host, PickerHost.macos);
      expect(identical(filePickerPorts.port, port), isTrue);
    } catch (_) {
      failed = true;
      rethrow;
    }
  });

  test('macos channel round-trip routes pick/save/directory offline', () async {
    try {
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(
        MethodChannelZuraffaFilePicker.channel,
        (call) async {
          calls.add(call);
          switch (call.method) {
            case FilePickerWire.pickFiles:
              return [
                {
                  FilePickerWire.path: '/Users/demo/Documents/notes.md',
                  FilePickerWire.name: 'notes.md',
                  FilePickerWire.size: 512,
                  FilePickerWire.mimeType: 'text/markdown',
                },
              ];
            case FilePickerWire.saveFile:
              return '/Users/demo/Documents/saved.md';
            case FilePickerWire.pickDirectory:
              return '/Users/demo/Documents';
          }
          return null;
        },
      );

      ZuraffaFilePickerMacOS.registerWith();
      final service = FilePickerService();

      // macOS resolves video/image/media to the document source.
      final picked = await service.pickFiles(
        const FilePickOptions(type: FileType.video),
        ZfaContext.root(),
      );
      expect(picked.isOk, isTrue);
      expect(picked.valueOrNull!.files.single.name, 'notes.md');
      expect(
        (calls.first.arguments as Map<Object?, Object?>)[FilePickerWire.source],
        'document',
      );

      final saved = await service.saveFile(
        const FileSaveOptions(fileName: 'saved.md'),
        ZfaContext.root(),
      );
      expect(saved.valueOrNull, '/Users/demo/Documents/saved.md');

      final dir = await service.pickDirectory(context: ZfaContext.root());
      expect(dir.valueOrNull, '/Users/demo/Documents');
    } catch (_) {
      failed = true;
      rethrow;
    }
  });

  testWidgets('example widget builds cleanly', (tester) async {
    try {
      await tester.pumpWidget(const MacOSFilePickerExampleApp());
      expect(find.text('ZuraffaFilePickerMacOS'), findsOneWidget);
    } catch (_) {
      failed = true;
      rethrow;
    }
  });
}
