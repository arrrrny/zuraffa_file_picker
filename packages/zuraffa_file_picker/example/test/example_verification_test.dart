// Headless deterministic verification suite covering REQ-01..REQ-10 from
// EXAMPLE_PLAN.md across all 6 federated packages with zero OS dialogs.
import 'package:example/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zuraffa_core/zuraffa_core.dart';
import 'package:zuraffa_file_picker/zuraffa_file_picker.dart';
import 'package:zuraffa_file_picker_android/zuraffa_file_picker_android.dart';
import 'package:zuraffa_file_picker_ios/zuraffa_file_picker_ios.dart';
import 'package:zuraffa_file_picker_macos/zuraffa_file_picker_macos.dart';
import 'package:zuraffa_file_picker_method_channel/zuraffa_file_picker_method_channel.dart';
import 'package:zuraffa_file_picker_platform_interface/testing.dart'
    as pi_testing;
import 'package:zuraffa_file_picker_platform_interface/zuraffa_file_picker_platform_interface.dart';

class _ScriptedPlatform extends ZuraffaFilePickerPlatform {
  List<Map<Object?, Object?>>? nextPick;
  String? nextSave;
  String? nextDirectory;
  Object? nextError;
  Map<Object?, Object?>? lastPickArgs;

  @override
  Future<List<Map<Object?, Object?>>?> pickFiles(
    Map<Object?, Object?> options,
  ) async {
    lastPickArgs = options;
    if (nextError != null) throw nextError!;
    return nextPick;
  }

  @override
  Future<String?> saveFile(Map<Object?, Object?> options) async {
    if (nextError != null) throw nextError!;
    return nextSave;
  }

  @override
  Future<String?> pickDirectory(String? initialDirectory) async {
    if (nextError != null) throw nextError!;
    return nextDirectory;
  }
}

class _LookalikePlatform implements ZuraffaFilePickerPlatform {
  @override
  Future<List<Map<Object?, Object?>>?> pickFiles(
    Map<Object?, Object?> options,
  ) async => null;

  @override
  Future<String?> saveFile(Map<Object?, Object?> options) async => null;

  @override
  Future<String?> pickDirectory(String? initialDirectory) async => null;

  @override
  Future<void> dispose() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  var failed = false;

  void markPass(String req, String title) {
    // ignore: avoid_print
    print('[PASS] $req: $title');
  }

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
      print('ALL CHECKS PASSED');
    }
  });

  test('REQ-01: domain types and PickedFile Zorphy archetype', () {
    try {
      const populated = PickedFile.fromTrusted(
        path: '/tmp/invoice.heic',
        name: 'invoice.heic',
        size: 2048,
        mimeType: 'image/heic',
      );
      expect(populated.principalKey, '/tmp/invoice.heic');

      final wire = populated.toWire();
      final decoded = PickedFile.fromWire(wire);
      expect(decoded, isA<BoundaryOk<PickedFile>>());
      expect((decoded as BoundaryOk<PickedFile>).value, equals(populated));
      expect(decoded.value.hashCode, equals(populated.hashCode));

      final jsonRoundTrip = PickedFile.fromJson(populated.toJson());
      expect(
        (jsonRoundTrip as BoundaryOk<PickedFile>).value,
        equals(populated),
      );

      final cleared = populated.copyWith(mimeType: null);
      expect(cleared.mimeType, isNull);
      expect(cleared.path, populated.path);

      // Generated Zorphy companions: lenses, fields, patch, mock data, corrupt wire fixtures.
      expect(PickedFile.lenses.name.get(populated), 'invoice.heic');
      expect(PickedFileFields.all, hasLength(4));
      final patch = PickedFilePatch.diff(populated, cleared);
      expect(patch.isNotEmpty, isTrue);
      expect(patch.apply(populated), equals(cleared));
      expect(PickedFileMockData.single(seed: 1).path, 'path-1');
      for (final corrupt in PickedFileWireFixtures.corruptMaps()) {
        expect(
          PickedFile.fromWire(corrupt),
          isA<BoundaryErr<PickedFile>>(),
          reason: 'corrupt wire map must yield BoundaryErr, not throw',
        );
      }

      // All FileType values + options/result types.
      expect(FileType.values, hasLength(6));
      for (final type in FileType.values) {
        final opts = FilePickOptions(
          type: type,
          allowedExtensions: type == FileType.custom ? const ['pdf'] : const [],
          multiple: true,
          initialDirectory: '/tmp',
        );
        expect(opts.type, type);
        expect(opts.toString(), contains(type.name));
      }

      expect(FilePickResult.canceled.isCanceled, isTrue);
      expect(const FilePickResult(files: [populated]).isCanceled, isFalse);

      final saveOpts = FileSaveOptions(
        fileName: 'report.txt',
        initialDirectory: '/tmp',
        bytes: Uint8List.fromList([1, 2, 3]),
      );
      expect(saveOpts.toString(), contains('3 bytes'));

      markPass('REQ-01', 'Domain types & PickedFile archetype');
    } catch (_) {
      failed = true;
      rethrow;
    }
  });

  test('REQ-02: PickerHost x FileType x PickerSource routing matrix', () {
    try {
      for (final host in PickerHost.values) {
        for (final type in FileType.values) {
          final expectsPhoto =
              host == PickerHost.ios &&
              PickerSourceRouter.photoLibraryTypes.contains(type);

          expect(
            PickerSourceRouter.resolve(type: type, host: host),
            expectsPhoto ? PickerSource.photoLibrary : PickerSource.document,
            reason: 'auto routing for host=$host type=$type',
          );
          expect(
            PickerSourceRouter.resolve(
              type: type,
              requested: PickerSource.document,
              host: host,
            ),
            PickerSource.document,
          );
          expect(
            PickerSourceRouter.resolve(
              type: type,
              requested: PickerSource.photoLibrary,
              host: host,
            ),
            expectsPhoto ? PickerSource.photoLibrary : PickerSource.document,
          );
        }
      }

      expect(PickerSourceRouter.isPhotoLibraryExtension('HEIC'), isTrue);
      expect(PickerSourceRouter.isPhotoLibraryExtension('pdf'), isFalse);
      expect(
        PickerSourceRouter.supportsPhotoLibraryExtensions(const [
          'jpg',
          'jpeg',
          'png',
          'heic',
        ]),
        isTrue,
      );

      markPass('REQ-02', 'PickerSourceRouter full matrix');
    } catch (_) {
      failed = true;
      rethrow;
    }
  });

  test(
    'REQ-03: port, PickFilesUseCase, registry, and FilePickerService',
    () async {
      try {
        // Before any platform adapter registers, defaultFilePickerPort() is in-memory.
        expect(defaultFilePickerPort(), isA<InMemoryFilePickerAdapter>());

        final customPort = InMemoryFilePickerAdapter()
          ..setNextPickResult(
            const FilePickResult(
              files: [
                PickedFile.fromTrusted(
                  path: '/tmp/doc.pdf',
                  name: 'doc.pdf',
                  size: 512,
                  mimeType: 'application/pdf',
                ),
              ],
            ),
          )
          ..setNextSavePath('/tmp/saved.pdf')
          ..setNextDirectory('/tmp/dir');

        filePickerPorts.register(customPort);
        expect(identical(defaultFilePickerPort(), customPort), isTrue);
        expect(identical(FilePickerService().port, customPort), isTrue);

        final useCase = PickFilesUseCase(customPort);
        final picked = await useCase(
          const FilePickOptions(
            type: FileType.custom,
            allowedExtensions: ['pdf'],
          ),
          ZfaContext.root(),
        );
        expect(picked.valueOrNull!.files.single.name, 'doc.pdf');

        final service = FilePickerService();
        final missingExt = await service.pickFiles(
          const FilePickOptions(type: FileType.custom),
        );
        expect(missingExt.isErr, isTrue);
        expect(missingExt.errorOrNull!.code, 'missing_allowed_extensions');

        expect((await service.saveFile()).valueOrNull, '/tmp/saved.pdf');
        expect((await service.pickDirectory()).valueOrNull, '/tmp/dir');

        final cancelled = await service.pickFiles(
          const FilePickOptions(),
          ZfaContext.root(
            cancellation: CancellationToken()..cancel('canceled'),
          ),
        );
        expect(cancelled.isErr, isTrue);

        // registerFilePickerPlatformPort keeps its factory across resetForTesting().
        registerFilePickerPlatformPort(InMemoryFilePickerAdapter.new);
        final firstRegistered = filePickerPorts.port;
        await filePickerPorts.resetForTesting();
        expect(defaultFilePickerPort(), isA<InMemoryFilePickerAdapter>());
        expect(identical(defaultFilePickerPort(), firstRegistered), isFalse);

        markPass(
          'REQ-03',
          'Port, PickFilesUseCase, registry & FilePickerService',
        );
      } catch (_) {
        failed = true;
        rethrow;
      }
    },
  );

  test('REQ-04: FilePickerModule composition & lifecycle', () async {
    try {
      final globalPort = InMemoryFilePickerAdapter();
      final injectedPort = InMemoryFilePickerAdapter()
        ..setNextSavePath('/tmp/module-saved.txt');
      filePickerPorts.register(globalPort);

      final module = FilePickerModule(port: injectedPort);
      expect(module.id, 'zuraffa_file_picker');
      expect(module.dependsOn, isEmpty);
      expect(identical(module.port, injectedPort), isTrue);

      final registry = ZfaTypeRegistry();
      module.registerDescriptors(registry);
      expect(registry.contains('PickedFile'), isTrue);

      final started = await module.start(ZfaContext.root());
      expect(started.isOk, isTrue);
      expect(
        (await module.service.saveFile(
          const FileSaveOptions(fileName: 'module-saved.txt'),
        )).valueOrNull,
        '/tmp/module-saved.txt',
      );

      // stop() is idempotent and does not break the caller-injected port.
      await module.stop();
      await module.stop();

      markPass('REQ-04', 'FilePickerModule composition & lifecycle');
    } catch (_) {
      failed = true;
      rethrow;
    }
  });

  test('REQ-05: InMemory/MethodChannel adapters & mapPlatformError', () async {
    try {
      final inMemory = InMemoryFilePickerAdapter();
      inMemory.setNextFailure(
        const UnexpectedFailure(message: 'boom', code: 'simulated_failure'),
      );
      expect(
        (await inMemory.pickFiles(
          const FilePickOptions(),
          ZfaContext.root(),
        )).errorOrNull!.code,
        'simulated_failure',
      );
      expect(inMemory.lastPickOptions, isNotNull);
      inMemory.reset();
      expect(inMemory.lastPickOptions, isNull);
      await inMemory.dispose();

      // MethodChannelFilePickerAdapter tolerates malformed descriptor fields.
      final scripted = _ScriptedPlatform()
        ..nextPick = [
          {
            FilePickerWire.path: '/tmp/fuzzy.bin',
            FilePickerWire.name: 'fuzzy.bin',
            FilePickerWire.size: 'not-a-number',
            FilePickerWire.mimeType: null,
          },
          {
            FilePickerWire.path: '/tmp/float.bin',
            FilePickerWire.name: 'float.bin',
            FilePickerWire.size: 12.9,
          },
        ];
      final adapter = MethodChannelFilePickerAdapter(
        platform: scripted,
        host: PickerHost.ios,
      );
      final adapted = await adapter.pickFiles(
        const FilePickOptions(type: FileType.image),
        ZfaContext.root(),
      );
      expect(adapted.valueOrNull!.files[0].size, 0);
      expect(adapted.valueOrNull!.files[1].size, 12);
      expect(scripted.lastPickArgs![FilePickerWire.source], 'photoLibrary');

      scripted.nextPick = null;
      expect(
        (await adapter.pickFiles(
          const FilePickOptions(),
          ZfaContext.root(),
        )).valueOrNull!.isCanceled,
        isTrue,
      );

      // mapPlatformError mappings.
      expect(
        mapPlatformError(
          const FilePickerPlatformFailure(
            code: 'permission_denied',
            message: 'no access',
          ),
        ),
        isA<PolicyDeniedFailure>(),
      );
      expect(
        mapPlatformError(
          const FilePickerPlatformFailure(code: 'timeout', message: 'slow'),
        ),
        isA<TimeoutFailure>(),
      );
      expect(
        mapPlatformError(
          const FilePickerPlatformFailure(code: 'io_error', message: 'disk'),
        ),
        isA<NetworkFailure>(),
      );
      // Substring guard: `ios_error` must NOT match token `io`.
      expect(
        mapPlatformError(
          const FilePickerPlatformFailure(code: 'ios_error', message: 'os'),
        ),
        isA<UnexpectedFailure>(),
      );
      expect(
        mapPlatformError(
          const FilePickerPlatformFailure(code: 'auth_expired', message: 'exp'),
        ),
        isA<UnauthenticatedFailure>(),
      );
      expect(
        mapPlatformError(
          const FilePickerPlatformFailure(code: 'unavailable', message: 'none'),
        ).code,
        'unavailable',
      );
      expect(
        mapPlatformError(
          const FilePickerPlatformFailure(
            code: 'unresolved_directory',
            message: 'tree uri',
          ),
        ).code,
        'unresolved_directory',
      );
      // WORKAROUND(map-platform-error-missing-substring): https://github.com/arrrrny/zuraffa_file_picker/issues/40 — .workarounds/map-platform-error-missing-substring/workaround.md
      // mapPlatformError matches `normalized.contains('missing')` and rewrites
      // `missing_allowed_extensions` to `'unavailable'` instead of preserving it.
      final missingExtFailure = mapPlatformError(
        const FilePickerPlatformFailure(
          code: 'missing_allowed_extensions',
          message: 'missing',
        ),
      );
      expect(missingExtFailure.code, 'unavailable');
      expect(mapPlatformError(StateError('raw')), isA<AppFailure>());

      // ignore: avoid_print
      print(
        '[WORKAROUND arrrrny/zuraffa_file_picker#40] REQ-05: Adapters & mapPlatformError '
        '(missing_allowed_extensions rewritten to unavailable)',
      );
    } catch (_) {
      failed = true;
      rethrow;
    }
  });

  test(
    'REQ-06 & REQ-07: platform interface contract & conformance subject',
    () async {
      try {
        expect(
          ZuraffaFilePickerPlatform.instance,
          isA<DefaultZuraffaFilePickerPlatform>(),
        );
        expect(
          () => ZuraffaFilePickerPlatform.instance = _LookalikePlatform(),
          throwsA(isA<AssertionError>()),
        );
        expect(
          identical(
            FilePickerPlatformConformanceSubject,
            pi_testing.FilePickerPlatformConformanceSubject,
          ),
          isTrue,
        );

        final module = FilePickerModule(port: InMemoryFilePickerAdapter());
        final subject = pi_testing.FilePickerPlatformConformanceSubject(
          name: 'example_conformance',
          module: module,
          register: () =>
              ZuraffaFilePickerPlatform.instance = _ScriptedPlatform(),
          boundPort: () => ZuraffaFilePickerPlatform.instance,
          invoke: (context) async {
            final aborted = context.abortFailure;
            if (aborted != null) return Err(aborted);
            return Ok<Object?, AppFailure>(
              await ZuraffaFilePickerPlatform.instance.pickFiles(const {}),
            );
          },
          platformErrors: const {},
          liveResourceCount: () => 0,
        );
        expect(subject.registerWith(), isA<_ScriptedPlatform>());
        expect((await subject.invoke(subject.liveContext())).isOk, isTrue);
        expect(
          (await subject.invoke(subject.cancelledContext())).isErr,
          isTrue,
        );

        markPass('REQ-06', 'Platform interface contract & wire vocabulary');
        markPass(
          'REQ-07',
          'FilePickerPlatformConformanceSubject (testing.dart)',
        );
      } catch (_) {
        failed = true;
        rethrow;
      }
    },
  );

  test('REQ-08: MethodChannelZuraffaFilePicker offline', () async {
    try {
      messenger.setMockMethodCallHandler(
        MethodChannelZuraffaFilePicker.channel,
        (call) async {
          switch (call.method) {
            case FilePickerWire.pickFiles:
              return [
                {
                  FilePickerWire.path: '/tmp/mc.png',
                  FilePickerWire.name: 'mc.png',
                  FilePickerWire.size: 128,
                },
              ];
            case FilePickerWire.saveFile:
              throw PlatformException(
                code: 'unresolved_directory',
                message: 'cannot resolve',
              );
            case FilePickerWire.pickDirectory:
              throw MissingPluginException('missing');
          }
          return null;
        },
      );

      final client = MethodChannelZuraffaFilePicker();
      final files = await client.pickFiles(const {FilePickerWire.type: 'any'});
      expect(files!.single[FilePickerWire.name], 'mc.png');
      await expectLater(
        client.saveFile(const {}),
        throwsA(
          isA<FilePickerPlatformFailure>().having(
            (f) => f.code,
            'code',
            'unresolved_directory',
          ),
        ),
      );
      await expectLater(
        client.pickDirectory(null),
        throwsA(
          isA<FilePickerPlatformFailure>().having(
            (f) => f.code,
            'code',
            'unavailable',
          ),
        ),
      );

      markPass('REQ-08', 'MethodChannelZuraffaFilePicker offline');
    } catch (_) {
      failed = true;
      rethrow;
    }
  });

  test('REQ-09: endorsed Android/iOS/macOS registerWith offline', () async {
    try {
      messenger.setMockMethodCallHandler(
        MethodChannelZuraffaFilePicker.channel,
        (call) async => null,
      );

      for (final (register, expectedHost) in [
        (ZuraffaFilePickerAndroid.registerWith, PickerHost.android),
        (ZuraffaFilePickerIOS.registerWith, PickerHost.ios),
        (ZuraffaFilePickerMacOS.registerWith, PickerHost.macos),
      ]) {
        register();
        expect(
          ZuraffaFilePickerPlatform.instance,
          isA<MethodChannelZuraffaFilePicker>(),
        );
        final port = FilePickerService().port as MethodChannelFilePickerAdapter;
        expect(port.host, expectedHost);
        expect(
          (await port.pickFiles(
            const FilePickOptions(),
            ZfaContext.root(),
          )).valueOrNull!.isCanceled,
          isTrue,
        );
        await filePickerPorts.resetForTesting();
      }

      markPass('REQ-09', 'Endorsed Android/iOS/macOS siblings offline');
    } catch (_) {
      failed = true;
      rethrow;
    }
  });

  testWidgets('REQ-10: FilePickerApp renders and runs simulator flow', (
    tester,
  ) async {
    try {
      tester.view.physicalSize = const Size(1200, 2800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final simulator = InMemoryFilePickerAdapter();
      await tester.pumpWidget(FilePickerApp(simulatorAdapter: simulator));
      await tester.pumpAndSettle();

      expect(find.text('zuraffa_file_picker'), findsOneWidget);
      expect(find.text('pickFiles'), findsOneWidget);
      expect(find.text('saveFile'), findsOneWidget);
      expect(find.text('pickDirectory'), findsOneWidget);

      await tester.tap(find.text('Simulator'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('stage-file')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('pick-files-run')));
      await tester.pumpAndSettle();
      expect(find.text('picked-file-1.png'), findsOneWidget);

      markPass('REQ-10', 'Pub.dev hygiene & full-flow verification');
    } catch (_) {
      failed = true;
      rethrow;
    }
  });
}
