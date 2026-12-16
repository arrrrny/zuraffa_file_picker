// Platform-port conformance (arrrrny/zuraffa_core#362).
//
// The kernel's ZfaPlatformConformanceSuite owns the assertions; this file is
// only the wiring: a package:test harness, and the subject that knows how to
// drive this federated family (registerWith -> registry, invoke -> the real
// port, teardown -> the module lifecycle).
import 'package:test/test.dart';
import 'package:zuraffa_core/testing.dart';
import 'package:zuraffa_core/zuraffa_core.dart';
import 'package:zuraffa_file_picker/zuraffa_file_picker.dart';

const _harness = ZfaConformanceHarness(
  group: group,
  test: test,
  expectEqual: expect,
  fail: fail,
  addTearDown: addTearDown,
);

/// The failure mapper classifies by exact runtime type name, so this
/// pure-Dart stand-in is what a Flutter host's `MissingPluginException`
/// looks like to the kernel.
class MissingPluginException implements Exception {}

class _FilePickerConformanceSubject implements ZfaPlatformConformanceSubject {
  _FilePickerConformanceSubject(this._module);

  final FilePickerModule _module;

  @override
  String get name => 'zuraffa_file_picker';

  @override
  ZfaModule get module => _module;

  @override
  ZfaContext liveContext() => ZfaContext.root();

  @override
  ZfaContext cancelledContext() =>
      ZfaContext.root(cancellation: CancellationToken()..cancel());

  @override
  Future<Result<Object?, AppFailure>> invoke(ZfaContext context) async {
    final result = await filePickerPorts.port.pickFiles(
      const FilePickOptions(),
      context,
    );
    return result.map<Object?>((value) => value);
  }

  @override
  Map<Object, String> get platformErrors => <Object, String>{
    MissingPluginException(): zfaPlatformMissingPluginCode,
    StateError('native call failed'): zfaPlatformNativeErrorCode,
  };

  @override
  ZfaPlatformPort? registerWith() {
    filePickerPorts.register(InMemoryFilePickerAdapter());
    return filePickerPorts.port;
  }

  @override
  int get liveResourceCount => 0;
}

void main() {
  tearDown(() => filePickerPorts.resetForTesting());

  ZfaPlatformConformanceSuite(
    harness: _harness,
    subject: _FilePickerConformanceSubject(FilePickerModule()),
  ).run();
}
