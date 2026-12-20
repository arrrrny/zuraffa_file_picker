// Behavioral suite for the shared MethodChannel client: what travels over
// the channel and how native errors are typed at the boundary.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zuraffa_file_picker_method_channel/zuraffa_file_picker_method_channel.dart';
import 'package:zuraffa_file_picker_platform_interface/zuraffa_file_picker_platform_interface.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    messenger.setMockMethodCallHandler(
      MethodChannelZuraffaFilePicker.channel,
      null,
    );
  });

  test(
    'pickFiles sends the method and options once and normalizes maps',
    () async {
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(
        MethodChannelZuraffaFilePicker.channel,
        (call) async {
          calls.add(call);
          return [
            {
              FilePickerWire.path: '/tmp/a.png',
              FilePickerWire.name: 'a.png',
              FilePickerWire.size: 128,
              FilePickerWire.mimeType: 'image/png',
            },
          ];
        },
      );

      final raw = await MethodChannelZuraffaFilePicker().pickFiles(const {
        FilePickerWire.type: 'image',
        FilePickerWire.multiple: true,
      });

      expect(calls.single.method, FilePickerWire.pickFiles);
      expect((calls.single.arguments as Map)[FilePickerWire.type], 'image');
      expect(raw!.single[FilePickerWire.name], 'a.png');
      expect(raw.single[FilePickerWire.size], 128);
    },
  );

  test('saveFile and pickDirectory round-trip nullable paths', () async {
    messenger.setMockMethodCallHandler(MethodChannelZuraffaFilePicker.channel, (
      call,
    ) async {
      if (call.method == FilePickerWire.saveFile) return '/tmp/out.pdf';
      if (call.arguments != null) return call.arguments as String;
      return null;
    });
    final client = MethodChannelZuraffaFilePicker();
    expect(await client.saveFile(const {}), '/tmp/out.pdf');
    expect(await client.pickDirectory('/tmp/docs'), '/tmp/docs');
    expect(await client.pickDirectory(null), isNull);
  });

  test('a native PlatformException becomes a typed platform failure', () async {
    messenger.setMockMethodCallHandler(MethodChannelZuraffaFilePicker.channel, (
      call,
    ) async {
      throw PlatformException(code: 'permission_denied', message: 'no access');
    });

    await expectLater(
      MethodChannelZuraffaFilePicker().pickFiles(const {}),
      throwsA(
        isA<FilePickerPlatformFailure>()
            .having((failure) => failure.code, 'code', 'permission_denied')
            .having((failure) => failure.message, 'message', 'no access'),
      ),
    );
  });

  test('a missing plugin becomes an unavailable platform failure', () async {
    messenger.setMockMethodCallHandler(MethodChannelZuraffaFilePicker.channel, (
      call,
    ) async {
      throw MissingPluginException('no implementation');
    });

    await expectLater(
      MethodChannelZuraffaFilePicker().saveFile(const {}),
      throwsA(
        isA<FilePickerPlatformFailure>().having(
          (failure) => failure.code,
          'code',
          'unavailable',
        ),
      ),
    );
  });
}
