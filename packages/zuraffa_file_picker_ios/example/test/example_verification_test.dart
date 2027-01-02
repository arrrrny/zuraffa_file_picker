import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zuraffa_core/zuraffa_core.dart';
import 'package:zuraffa_file_picker/zuraffa_file_picker.dart';
import 'package:zuraffa_file_picker_ios/zuraffa_file_picker_ios.dart';
import 'package:zuraffa_file_picker_method_channel/zuraffa_file_picker_method_channel.dart';
import 'package:zuraffa_file_picker_platform_interface/zuraffa_file_picker_platform_interface.dart';

import 'package:zuraffa_file_picker_ios_example/main.dart';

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
        '[PASS] REQ-09 (ios): ZuraffaFilePickerIOS registerWith, PHPicker routing, and offline channel round-trip',
      );
      // ignore: avoid_print
      print('ALL CHECKS PASSED');
    }
  });

  test('registerWith wires platform instance and ios-hosted port', () {
    try {
      ZuraffaFilePickerIOS.registerWith();

      expect(
        ZuraffaFilePickerPlatform.instance,
        isA<MethodChannelZuraffaFilePicker>(),
      );
      final port = FilePickerService().port;
      expect(port, isA<MethodChannelFilePickerAdapter>());
      expect((port as MethodChannelFilePickerAdapter).host, PickerHost.ios);
      expect(identical(filePickerPorts.port, port), isTrue);
    } catch (_) {
      failed = true;
      rethrow;
    }
  });

  test('ios routes media to photoLibrary and custom PDF to document', () async {
    try {
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(
        MethodChannelZuraffaFilePicker.channel,
        (call) async {
          calls.add(call);
          switch (call.method) {
            case FilePickerWire.pickFiles:
              final args = call.arguments as Map<Object?, Object?>;
              if (args[FilePickerWire.source] == 'photoLibrary') {
                return [
                  {
                    FilePickerWire.path: '/tmp/IMG_0001.heic',
                    FilePickerWire.name: 'IMG_0001.heic',
                    FilePickerWire.size: 2048,
                    FilePickerWire.mimeType: 'image/heic',
                  },
                ];
              }
              return null; // canceled document pick
            case FilePickerWire.saveFile:
              return '/tmp/exported.pdf';
            case FilePickerWire.pickDirectory:
              return '/tmp/folder';
          }
          return null;
        },
      );

      ZuraffaFilePickerIOS.registerWith();
      final service = FilePickerService();

      final photo = await service.pickFiles(
        const FilePickOptions(
          type: FileType.media,
          allowedExtensions: ['jpg', 'jpeg', 'png', 'heic'],
        ),
        ZfaContext.root(),
      );
      expect(photo.valueOrNull!.files.single.mimeType, 'image/heic');
      expect(
        (calls[0].arguments as Map<Object?, Object?>)[FilePickerWire.source],
        'photoLibrary',
      );

      final pdf = await service.pickFiles(
        const FilePickOptions(
          type: FileType.custom,
          allowedExtensions: ['pdf'],
        ),
        ZfaContext.root(),
      );
      expect(pdf.valueOrNull!.isCanceled, isTrue);
      expect(
        (calls[1].arguments as Map<Object?, Object?>)[FilePickerWire.source],
        'document',
      );

      expect(
        (await service.saveFile(
          const FileSaveOptions(fileName: 'exported.pdf'),
          ZfaContext.root(),
        )).valueOrNull,
        '/tmp/exported.pdf',
      );
      expect(
        (await service.pickDirectory(context: ZfaContext.root())).valueOrNull,
        '/tmp/folder',
      );
    } catch (_) {
      failed = true;
      rethrow;
    }
  });

  testWidgets('example widget builds cleanly', (tester) async {
    try {
      await tester.pumpWidget(const IOSFilePickerExampleApp());
      expect(find.text('ZuraffaFilePickerIOS'), findsOneWidget);
    } catch (_) {
      failed = true;
      rethrow;
    }
  });
}
