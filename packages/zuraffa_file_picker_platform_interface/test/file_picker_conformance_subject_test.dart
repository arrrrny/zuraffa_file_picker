// The reusable conformance subject: it must let the kernel's
// ZfaPlatformConformanceSuite drive a family implementation end to end.
import 'package:test/test.dart';
import 'package:zuraffa_core/testing.dart';
import 'package:zuraffa_core/zuraffa_core.dart';
import 'package:zuraffa_file_picker_platform_interface/zuraffa_file_picker_platform_interface.dart';

/// A platform port that answers the suite's calls.
class _ScriptedFilePickerPlatform extends ZuraffaFilePickerPlatform {
  @override
  Future<List<Map<Object?, Object?>>?> pickFiles(
    Map<Object?, Object?> options,
  ) async => null;

  @override
  Future<String?> saveFile(Map<Object?, Object?> options) async => null;

  @override
  Future<String?> pickDirectory(String? initialDirectory) async => null;
}

/// The smallest startable module the suite can drive.
class _TestModule extends ZfaModule {
  @override
  String get id => 'file_picker_conformance';
}

const _harness = ZfaConformanceHarness(
  group: group,
  test: test,
  expectEqual: expect,
  fail: fail,
  addTearDown: addTearDown,
);

void main() {
  tearDown(() {
    ZuraffaFilePickerPlatform.instance = DefaultZuraffaFilePickerPlatform();
  });

  test('the subject exposes the implementation wiring it was given', () {
    final platform = _ScriptedFilePickerPlatform();
    final module = _TestModule();
    final subject = FilePickerPlatformConformanceSubject(
      name: 'zuraffa_file_picker_test',
      module: module,
      register: () => ZuraffaFilePickerPlatform.instance = platform,
      boundPort: () => ZuraffaFilePickerPlatform.instance,
      invoke: (context) async => const Ok<Object?, AppFailure>(null),
      platformErrors: const <Object, String>{},
      liveResourceCount: () => 0,
    );

    expect(subject.name, 'zuraffa_file_picker_test');
    expect(subject.module, same(module));
    expect(subject.liveContext(), isA<ZfaContext>());
    expect(subject.cancelledContext().abortFailure, isA<CancelledFailure>());
    expect(subject.registerWith(), same(platform));
    expect(subject.liveResourceCount, 0);
  });

  // The suite registers its own group/tests, so it runs at declaration time.
  ZfaPlatformConformanceSuite(
    harness: _harness,
    subject: FilePickerPlatformConformanceSubject(
      name: 'zuraffa_file_picker_test',
      module: _TestModule(),
      register: () =>
          ZuraffaFilePickerPlatform.instance = _ScriptedFilePickerPlatform(),
      boundPort: () => ZuraffaFilePickerPlatform.instance,
      invoke: (context) async {
        final aborted = context.abortFailure;
        if (aborted != null) return Err(aborted);
        return Ok<Object?, AppFailure>(
          await ZuraffaFilePickerPlatform.instance.pickFiles(const {}),
        );
      },
      platformErrors: {
        FilePickerPlatformFailure(code: 'native', message: 'failed'):
            zfaPlatformNativeErrorCode,
      },
      liveResourceCount: () => 0,
    ),
  ).run();
}
