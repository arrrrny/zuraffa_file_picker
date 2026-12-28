import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zuraffa_file_picker_method_channel/zuraffa_file_picker_method_channel.dart';
import 'package:zuraffa_file_picker_platform_interface/zuraffa_file_picker_platform_interface.dart';

import 'package:zuraffa_file_picker_method_channel_example/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  var failed = false;

  tearDown(() {
    messenger.setMockMethodCallHandler(
      MethodChannelZuraffaFilePicker.channel,
      null,
    );
  });

  tearDownAll(() {
    if (!failed) {
      // ignore: avoid_print
      print(
        '[PASS] REQ-08: MethodChannelZuraffaFilePicker offline channel & error mapping',
      );
      // ignore: avoid_print
      print('ALL CHECKS PASSED');
    }
  });

  test(
    'pickFiles sends wire options for single, multiple, custom, cancel',
    () async {
      try {
        final calls = <MethodCall>[];
        messenger.setMockMethodCallHandler(
          MethodChannelZuraffaFilePicker.channel,
          (call) async {
            calls.add(call);
            final args = call.arguments as Map<Object?, Object?>;
            if (args[FilePickerWire.type] == 'custom' &&
                args[FilePickerWire.multiple] == false) {
              return null; // canceled
            }
            if (args[FilePickerWire.multiple] == true) {
              return [
                {
                  FilePickerWire.path: '/tmp/a.png',
                  FilePickerWire.name: 'a.png',
                  FilePickerWire.size: 100,
                  FilePickerWire.mimeType: 'image/png',
                },
                {
                  FilePickerWire.path: '/tmp/b.pdf',
                  FilePickerWire.name: 'b.pdf',
                  FilePickerWire.size: 200,
                  FilePickerWire.mimeType: 'application/pdf',
                },
              ];
            }
            return [
              {
                FilePickerWire.path: '/tmp/single.txt',
                FilePickerWire.name: 'single.txt',
                FilePickerWire.size: 42,
              },
            ];
          },
        );

        final client = MethodChannelZuraffaFilePicker();

        final single = await client.pickFiles(const {
          FilePickerWire.type: 'any',
          FilePickerWire.multiple: false,
          FilePickerWire.source: 'document',
        });
        expect(single!.single[FilePickerWire.name], 'single.txt');

        final multiple = await client.pickFiles(const {
          FilePickerWire.type: 'any',
          FilePickerWire.multiple: true,
          FilePickerWire.source: 'document',
        });
        expect(multiple, hasLength(2));

        final canceled = await client.pickFiles(const {
          FilePickerWire.type: 'custom',
          FilePickerWire.allowedExtensions: ['pdf'],
          FilePickerWire.multiple: false,
          FilePickerWire.source: 'document',
        });
        expect(canceled, isNull);
        expect(
          calls.every((c) => c.method == FilePickerWire.pickFiles),
          isTrue,
        );
      } catch (_) {
        failed = true;
        rethrow;
      }
    },
  );

  test(
    'saveFile and pickDirectory round-trip paths and cancellations',
    () async {
      try {
        messenger.setMockMethodCallHandler(
          MethodChannelZuraffaFilePicker.channel,
          (call) async {
            if (call.method == FilePickerWire.saveFile) {
              final args = call.arguments as Map<Object?, Object?>;
              return args[FilePickerWire.fileName] == null
                  ? null
                  : '/tmp/${args[FilePickerWire.fileName]}';
            }
            if (call.method == FilePickerWire.pickDirectory) {
              return call.arguments as String?;
            }
            return null;
          },
        );

        final client = MethodChannelZuraffaFilePicker();
        expect(
          await client.saveFile(const {FilePickerWire.fileName: 'report.pdf'}),
          '/tmp/report.pdf',
        );
        expect(await client.saveFile(const {}), isNull);
        expect(await client.pickDirectory('/tmp/docs'), '/tmp/docs');
        expect(await client.pickDirectory(null), isNull);
      } catch (_) {
        failed = true;
        rethrow;
      }
    },
  );

  test(
    'PlatformException and MissingPluginException map to typed failures',
    () async {
      try {
        messenger.setMockMethodCallHandler(
          MethodChannelZuraffaFilePicker.channel,
          (call) async {
            if (call.method == FilePickerWire.pickDirectory) {
              throw PlatformException(
                code: 'unresolved_directory',
                message: 'Cannot resolve tree URI',
              );
            }
            if (call.method == FilePickerWire.pickFiles) {
              throw PlatformException(code: 'generic_error');
            }
            throw MissingPluginException('No implementation registered');
          },
        );

        final client = MethodChannelZuraffaFilePicker();
        await expectLater(
          client.pickDirectory('/tree/primary'),
          throwsA(
            isA<FilePickerPlatformFailure>()
                .having((f) => f.code, 'code', 'unresolved_directory')
                .having((f) => f.message, 'message', 'Cannot resolve tree URI'),
          ),
        );
        await expectLater(
          client.pickFiles(const {}),
          throwsA(
            isA<FilePickerPlatformFailure>()
                .having((f) => f.code, 'code', 'generic_error')
                .having((f) => f.message, 'message', 'generic_error'),
          ),
        );
        await expectLater(
          client.saveFile(const {}),
          throwsA(
            isA<FilePickerPlatformFailure>()
                .having((f) => f.code, 'code', 'unavailable')
                .having(
                  (f) => f.message,
                  'message',
                  contains('No implementation found for method saveFile'),
                ),
          ),
        );
      } catch (_) {
        failed = true;
        rethrow;
      }
    },
  );

  testWidgets('example widget renders channel metadata', (tester) async {
    try {
      await tester.pumpWidget(const MethodChannelFilePickerExampleApp());
      expect(find.text('Channel: zuraffa_file_picker'), findsOneWidget);
    } catch (_) {
      failed = true;
      rethrow;
    }
  });
}
