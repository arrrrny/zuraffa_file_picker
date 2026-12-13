import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:zuraffa_core/zuraffa_core.dart';
import 'package:zuraffa_file_picker/zuraffa_file_picker.dart';
import 'package:zuraffa_file_picker_platform_interface/zuraffa_file_picker_platform_interface.dart';

/// Real-device characterization of the zuraffa_file_picker federated
/// plugin.
///
/// This runs on a physical OS (macOS / Android / iOS), not the in-memory
/// Dart adapter. Every port operation opens a real picker dialog — which
/// no automated run can dismiss — so this suite stays non-blocking and
/// proves the part that can fail silently: that the federated platform
/// package registered, the platform instance was swapped, and the
/// constructor-injected stack resolves the real method-channel port rather
/// than the in-memory fallback.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  group('zuraffa_file_picker — real native plugin wiring', () {
    testWidgets('the federated adapter is registered and backs the stack', (
      tester,
    ) async {
      final service = FilePickerService();
      final port = service.port;
      expect(port, isA<MethodChannelFilePickerAdapter>());
      expect(
        ZuraffaFilePickerPlatform.instance,
        isA<MethodChannelZuraffaFilePicker>(),
      );

      // The pure-Dart fallback did NOT answer: the default platform
      // instance was replaced at plugin registration time.
      expect(
        ZuraffaFilePickerPlatform.instance,
        isNot(isA<DefaultZuraffaFilePickerPlatform>()),
      );

      // The v8 module composes the same port and registers the entity
      // descriptor with the kernel's type registry.
      final module = FilePickerModule(port: port);
      expect(module.port, same(port));
      final registry = ZfaTypeRegistry();
      module.registerDescriptors(registry);
      expect(registry.contains('PickedFile'), isTrue);

      final started = await module.start(ZfaContext.root());
      expect(started.isOk, isTrue);
      await module.stop();
      await module.stop();
    });
  });
}
