// Behavioral suite for the MethodChannel adapter, moved here with the adapter
// (the platform interface is pure Dart now). Wire vocabulary · adapter
// wire-to-domain bridge · source resolution · typed failure mapping.
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:zuraffa_core/zuraffa_core.dart';
import 'package:zuraffa_file_picker/zuraffa_file_picker.dart';
import 'package:zuraffa_file_picker_platform_interface/zuraffa_file_picker_platform_interface.dart';

/// A scripted platform: records every request and replies from fields the
/// tests prepare.
class _ScriptedFilePickerPlatform extends ZuraffaFilePickerPlatform {
  List<Map<Object?, Object?>>? pickReply;
  String? saveReply;
  String? directoryReply;

  final receivedMethods = <String>[];
  final receivedArgs = <Object?>[];

  @override
  Future<List<Map<Object?, Object?>>?> pickFiles(
    Map<Object?, Object?> options,
  ) async {
    receivedMethods.add(FilePickerWire.pickFiles);
    receivedArgs.add(options);
    return pickReply;
  }

  @override
  Future<String?> saveFile(Map<Object?, Object?> options) async {
    receivedMethods.add(FilePickerWire.saveFile);
    receivedArgs.add(options);
    return saveReply;
  }

  @override
  Future<String?> pickDirectory(String? initialDirectory) async {
    receivedMethods.add(FilePickerWire.pickDirectory);
    receivedArgs.add(initialDirectory);
    return directoryReply;
  }
}

/// A platform whose every operation throws [error] at the boundary.
class _ThrowingFilePickerPlatform extends ZuraffaFilePickerPlatform {
  _ThrowingFilePickerPlatform(this.error);

  final Object error;

  @override
  Future<List<Map<Object?, Object?>>?> pickFiles(
    Map<Object?, Object?> options,
  ) async => throw error;

  @override
  Future<String?> saveFile(Map<Object?, Object?> options) async => throw error;

  @override
  Future<String?> pickDirectory(String? initialDirectory) async => throw error;
}

Map<Object?, Object?> _descriptor({
  String path = '/tmp/a.png',
  String name = 'a.png',
  Object? size = 128,
  Object? mimeType = 'image/png',
}) => {
  FilePickerWire.path: path,
  FilePickerWire.name: name,
  FilePickerWire.size: size,
  FilePickerWire.mimeType: mimeType,
};

void main() {
  final context = ZfaContext.root();

  tearDown(() {
    ZuraffaFilePickerPlatform.instance = DefaultZuraffaFilePickerPlatform();
  });

  group('wire vocabulary', () {
    test('the source key carries the resolved PickerSource', () {
      expect(FilePickerWire.source, 'source');
    });

    test('descriptor keys cover every picked-file field', () {
      expect(FilePickerWire.path, 'path');
      expect(FilePickerWire.name, 'name');
      expect(FilePickerWire.size, 'size');
      expect(FilePickerWire.mimeType, 'mimeType');
    });
  });

  group('adapter wire-to-domain bridge', () {
    test('serializes every pick option onto the wire', () async {
      final scripted = _ScriptedFilePickerPlatform();
      await MethodChannelFilePickerAdapter(platform: scripted).pickFiles(
        const FilePickOptions(
          type: FileType.custom,
          allowedExtensions: ['pdf', 'png'],
          multiple: true,
          initialDirectory: '/tmp',
        ),
        context,
      );
      final sent = scripted.receivedArgs.single as Map<Object?, Object?>;
      expect(sent[FilePickerWire.type], 'custom');
      expect(sent[FilePickerWire.allowedExtensions], ['pdf', 'png']);
      expect(sent[FilePickerWire.multiple], isTrue);
      expect(sent[FilePickerWire.initialDirectory], '/tmp');
    });

    test('maps every FileType onto its wire name', () async {
      final scripted = _ScriptedFilePickerPlatform();
      final adapter = MethodChannelFilePickerAdapter(platform: scripted);
      for (final type in FileType.values) {
        await adapter.pickFiles(FilePickOptions(type: type), context);
        expect(
          (scripted.receivedArgs.last as Map)[FilePickerWire.type],
          type.name,
        );
      }
    });

    test('the ios host resolves media to the photo library', () async {
      final scripted = _ScriptedFilePickerPlatform();
      await MethodChannelFilePickerAdapter(
        platform: scripted,
        host: PickerHost.ios,
      ).pickFiles(
        const FilePickOptions(
          type: FileType.media,
          allowedExtensions: ['jpg', 'jpeg', 'png', 'heic'],
        ),
        context,
      );
      final sent = scripted.receivedArgs.single as Map<Object?, Object?>;
      expect(sent[FilePickerWire.source], 'photoLibrary');
      expect(sent[FilePickerWire.type], 'media');
      expect(sent[FilePickerWire.allowedExtensions], [
        'jpg',
        'jpeg',
        'png',
        'heic',
      ]);
    });

    test('the ios host keeps custom+pdf on the document picker', () async {
      final scripted = _ScriptedFilePickerPlatform();
      await MethodChannelFilePickerAdapter(
        platform: scripted,
        host: PickerHost.ios,
      ).pickFiles(
        const FilePickOptions(
          type: FileType.custom,
          allowedExtensions: ['pdf'],
        ),
        context,
      );
      final sent = scripted.receivedArgs.single as Map<Object?, Object?>;
      expect(sent[FilePickerWire.source], 'document');
      expect(sent[FilePickerWire.allowedExtensions], ['pdf']);
    });

    test('an explicit document request overrides the auto routing', () async {
      final scripted = _ScriptedFilePickerPlatform();
      await MethodChannelFilePickerAdapter(
        platform: scripted,
        host: PickerHost.ios,
      ).pickFiles(
        const FilePickOptions(
          type: FileType.media,
          source: PickerSource.document,
        ),
        context,
      );
      final sent = scripted.receivedArgs.single as Map<Object?, Object?>;
      expect(sent[FilePickerWire.source], 'document');
    });

    test('an explicit photoLibrary request travels unresolved', () async {
      final scripted = _ScriptedFilePickerPlatform();
      await MethodChannelFilePickerAdapter(
        platform: scripted,
        host: PickerHost.ios,
      ).pickFiles(
        const FilePickOptions(
          type: FileType.image,
          source: PickerSource.photoLibrary,
        ),
        context,
      );
      final sent = scripted.receivedArgs.single as Map<Object?, Object?>;
      expect(sent[FilePickerWire.source], 'photoLibrary');
    });

    test('non-ios hosts resolve the media shape to document', () async {
      final scripted = _ScriptedFilePickerPlatform();
      await MethodChannelFilePickerAdapter(
        platform: scripted,
        host: PickerHost.android,
      ).pickFiles(const FilePickOptions(type: FileType.media), context);
      final sent = scripted.receivedArgs.single as Map<Object?, Object?>;
      expect(sent[FilePickerWire.source], 'document');
    });

    test('the default host is other, which never photo-routes', () async {
      final scripted = _ScriptedFilePickerPlatform();
      await MethodChannelFilePickerAdapter(
        platform: scripted,
      ).pickFiles(const FilePickOptions(type: FileType.media), context);
      final sent = scripted.receivedArgs.single as Map<Object?, Object?>;
      expect(sent[FilePickerWire.source], 'document');
    });

    test('a dismissed picker becomes the canceled result', () async {
      final result = (await MethodChannelFilePickerAdapter(
        platform: _ScriptedFilePickerPlatform(),
      ).pickFiles(const FilePickOptions(), context)).valueOrNull!;
      expect(result.isCanceled, isTrue);
      expect(result.files, isEmpty);
    });

    test('descriptors become PickedFile entities', () async {
      final scripted = _ScriptedFilePickerPlatform()
        ..pickReply = [_descriptor()];
      final result = (await MethodChannelFilePickerAdapter(
        platform: scripted,
      ).pickFiles(const FilePickOptions(), context)).valueOrNull!;
      final file = result.files.single;
      expect(file.path, '/tmp/a.png');
      expect(file.name, 'a.png');
      expect(file.size, 128);
      expect(file.mimeType, 'image/png');
    });

    test('malformed descriptor fields degrade to safe defaults', () async {
      final scripted = _ScriptedFilePickerPlatform()
        ..pickReply = [
          _descriptor(size: '512', mimeType: null),
          {
            FilePickerWire.path: '/tmp/b.pdf',
            FilePickerWire.size: 'not-a-number',
          },
        ];
      final result = (await MethodChannelFilePickerAdapter(
        platform: scripted,
      ).pickFiles(const FilePickOptions(), context)).valueOrNull!;
      expect(result.files[0].size, 512);
      expect(result.files[0].mimeType, isNull);
      expect(result.files[1].name, '');
      expect(result.files[1].size, 0);
    });

    test('saveFile forwards options and returns the path', () async {
      final scripted = _ScriptedFilePickerPlatform()
        ..saveReply = '/tmp/out.pdf';
      final path =
          (await MethodChannelFilePickerAdapter(platform: scripted).saveFile(
            const FileSaveOptions(
              fileName: 'out.pdf',
              initialDirectory: '/tmp',
            ),
            context,
          )).valueOrNull;
      expect(path, '/tmp/out.pdf');
      final sent = scripted.receivedArgs.single as Map<Object?, Object?>;
      expect(sent[FilePickerWire.fileName], 'out.pdf');
      expect(sent[FilePickerWire.initialDirectory], '/tmp');
      expect(sent.containsKey(FilePickerWire.bytes), isFalse);
    });

    test('saveFile forwards bytes when provided', () async {
      final scripted = _ScriptedFilePickerPlatform()..saveReply = '/tmp/out';
      await MethodChannelFilePickerAdapter(platform: scripted).saveFile(
        FileSaveOptions(fileName: 'out', bytes: Uint8List.fromList([1, 2, 3])),
        context,
      );
      final sent = scripted.receivedArgs.single as Map<Object?, Object?>;
      expect(sent[FilePickerWire.bytes], isA<Uint8List>());
    });

    test('pickDirectory delegates to the platform', () async {
      final scripted = _ScriptedFilePickerPlatform()
        ..directoryReply = '/tmp/docs';
      final path = (await MethodChannelFilePickerAdapter(
        platform: scripted,
      ).pickDirectory(context, initialDirectory: '/tmp')).valueOrNull;
      expect(scripted.receivedMethods.single, FilePickerWire.pickDirectory);
      expect(scripted.receivedArgs.single, '/tmp');
      expect(path, '/tmp/docs');
    });

    test(
      'constructor-supplied platform wins; default reads the registry',
      () async {
        final scripted = _ScriptedFilePickerPlatform();
        final adapter = MethodChannelFilePickerAdapter(platform: scripted);
        expect(identical(adapter.platform, scripted), isTrue);

        final registered = _ScriptedFilePickerPlatform();
        ZuraffaFilePickerPlatform.instance = registered;
        expect(
          identical(MethodChannelFilePickerAdapter().platform, registered),
          isTrue,
        );
      },
    );

    test('a cancelled context answers a typed failure', () async {
      final scripted = _ScriptedFilePickerPlatform();
      final cancelled = ZfaContext.root(
        cancellation: CancellationToken()..cancel(),
      );
      final result = await MethodChannelFilePickerAdapter(
        platform: scripted,
      ).pickFiles(const FilePickOptions(), cancelled);
      expect(result.errorOrNull, isA<CancelledFailure>());
      expect(scripted.receivedMethods, isEmpty);
    });

    test('saveFile and pickDirectory honour a cancelled context', () async {
      final scripted = _ScriptedFilePickerPlatform();
      final adapter = MethodChannelFilePickerAdapter(platform: scripted);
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
      expect(scripted.receivedMethods, isEmpty);
    });

    test('saveFile and pickDirectory map thrown boundary errors', () async {
      final adapter = MethodChannelFilePickerAdapter(
        platform: _ThrowingFilePickerPlatform(
          const FilePickerPlatformFailure(code: 'native', message: 'boom'),
        ),
      );
      expect(
        (await adapter.saveFile(const FileSaveOptions(), context)).errorOrNull,
        isA<UnexpectedFailure>(),
      );
      expect(
        (await adapter.pickDirectory(context)).errorOrNull,
        isA<UnexpectedFailure>(),
      );
    });

    test('dispose is a no-op and idempotent', () async {
      final adapter = MethodChannelFilePickerAdapter(
        platform: _ScriptedFilePickerPlatform(),
      );
      await adapter.dispose();
      await adapter.dispose();
    });
  });
}
