import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zuraffa_core/zuraffa_core.dart';
import 'package:zuraffa_file_picker/zuraffa_file_picker.dart';
import 'package:zuraffa_file_picker_android/zuraffa_file_picker_android.dart';
import 'package:zuraffa_file_picker_method_channel/zuraffa_file_picker_method_channel.dart';
import 'package:zuraffa_file_picker_platform_interface/zuraffa_file_picker_platform_interface.dart';

import 'package:zuraffa_file_picker_android_example/main.dart';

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
        '[PASS] REQ-09 (android): ZuraffaFilePickerAndroid registerWith and offline channel round-trip',
      );
      // ignore: avoid_print
      print('ALL CHECKS PASSED');
    }
  });

  test('registerWith wires platform instance and android-hosted port', () {
    try {
      ZuraffaFilePickerAndroid.registerWith();

      expect(
        ZuraffaFilePickerPlatform.instance,
        isA<MethodChannelZuraffaFilePicker>(),
      );
      final port = FilePickerService().port;
      expect(port, isA<MethodChannelFilePickerAdapter>());
      expect((port as MethodChannelFilePickerAdapter).host, PickerHost.android);
      expect(identical(filePickerPorts.port, port), isTrue);
    } catch (_) {
      failed = true;
      rethrow;
    }
  });

  test(
    'android channel round-trip routes pick/save/directory offline',
    () async {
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
                    FilePickerWire.path: '/data/user/0/app/cache/invoice.pdf',
                    FilePickerWire.name: 'invoice.pdf',
                    FilePickerWire.size: 1024,
                    FilePickerWire.mimeType: 'application/pdf',
                  },
                ];
              case FilePickerWire.saveFile:
                return '/data/user/0/app/cache/export.txt';
              case FilePickerWire.pickDirectory:
                return '/storage/emulated/0/Documents';
            }
            return null;
          },
        );

        ZuraffaFilePickerAndroid.registerWith();
        final service = FilePickerService();

        // Android always resolves media/image/video to the document source.
        final picked = await service.pickFiles(
          const FilePickOptions(type: FileType.image),
          ZfaContext.root(),
        );
        expect(picked.isOk, isTrue);
        expect(picked.valueOrNull!.files.single.name, 'invoice.pdf');
        final pickArgs = calls.first.arguments as Map<Object?, Object?>;
        expect(pickArgs[FilePickerWire.source], 'document');

        final saved = await service.saveFile(
          const FileSaveOptions(fileName: 'export.txt'),
          ZfaContext.root(),
        );
        expect(saved.valueOrNull, '/data/user/0/app/cache/export.txt');

        final dir = await service.pickDirectory(context: ZfaContext.root());
        expect(dir.valueOrNull, '/storage/emulated/0/Documents');
      } catch (_) {
        failed = true;
        rethrow;
      }
    },
  );

  test('android unresolved_directory error maps to typed AppFailure', () async {
    try {
      messenger.setMockMethodCallHandler(
        MethodChannelZuraffaFilePicker.channel,
        (call) async => throw PlatformException(
          code: 'unresolved_directory',
          message: 'Non-primary storage tree',
        ),
      );

      ZuraffaFilePickerAndroid.registerWith();
      final result = await FilePickerService().pickDirectory(
        context: ZfaContext.root(),
      );
      expect(result.isErr, isTrue);
      expect(result.errorOrNull!.code, 'unresolved_directory');
    } catch (_) {
      failed = true;
      rethrow;
    }
  });

  testWidgets('example widget builds cleanly', (tester) async {
    try {
      await tester.pumpWidget(const AndroidFilePickerExampleApp());
      expect(find.text('ZuraffaFilePickerAndroid'), findsOneWidget);
    } catch (_) {
      failed = true;
      rethrow;
    }
  });
}
