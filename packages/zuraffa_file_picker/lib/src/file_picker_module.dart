import 'package:zuraffa_core/zuraffa_core.dart';

import 'domain/entities/picked_file/picked_file.dart';
import 'file_picker_service.dart';

/// The Zuraffa v8 composition module for the file picker (issue #8).
///
/// A [ZfaModule] is a DESCRIPTOR, not a service locator: it registers the
/// package's entity descriptors, contributes nothing cross-cutting to the
/// bootstrap, and drives the ordered lifecycle. Capabilities arrive as
/// constructor-injected ports ([FilePickerPort]) instead of `GetIt`
/// registrations.
///
/// ```dart
/// final module = FilePickerModule(port: InMemoryFilePickerAdapter());
/// final result = await module.service.pickFiles(
///   const FilePickOptions(),
///   ZfaContext.root(),
/// );
/// ```
class FilePickerModule extends ZfaModule {
  /// Creates the module over [port] (the registered platform port, or the
  /// in-memory default, when omitted).
  FilePickerModule({FilePickerPort? port}) : _injectedPort = port;

  final FilePickerPort? _injectedPort;
  FilePickerService? _service;
  bool _started = false;

  /// The capability port this module owns: the injected one, or the
  /// process-wide platform registry's port resolved lazily.
  FilePickerPort get port => _injectedPort ?? filePickerPorts.port;

  /// The service built over [port].
  FilePickerService get service => _service ??= FilePickerService(port: port);

  /// Stable unique module identifier.
  @override
  String get id => 'zuraffa_file_picker';

  /// The file picker is a leaf capability: it needs no other module
  /// started before it.
  @override
  Set<String> get dependsOn => const <String>{};

  /// Registers the package's entity descriptors so a [ZfaStore] can
  /// resolve [PickedFile] generically (principal key, fields, wire codec).
  @override
  void registerDescriptors(ZfaTypeRegistry registry) {
    registry.register(PickedFile.descriptor);
  }

  /// No cross-cutting contributions: the picker registers no store
  /// adapter, failure classifier or reaction. Ports are injected through
  /// the constructor.
  @override
  void configure(ZfaBootstrapBuilder builder) {}

  /// Phase 3: the picker holds no resources to acquire; it only records
  /// that the lifecycle reached it.
  @override
  Future<Result<void, AppFailure>> start(ZfaContext context) async {
    _started = true;
    return const Ok<void, AppFailure>(null);
  }

  /// Reverse-order teardown. Idempotent and safe after a partial
  /// [start]: it releases nothing twice and never throws.
  ///
  /// The module owns the port only when none was injected, so stopping it
  /// releases the platform contract through the registry. The registry keeps
  /// the registered factory, so the next `port` read rebuilds the platform
  /// adapter instead of the in-memory default; a caller-injected port is the
  /// caller's to release.
  @override
  Future<void> stop() async {
    if (!_started) return;
    _started = false;
    _service = null;
    if (_injectedPort == null) {
      try {
        await filePickerPorts.resetForTesting();
      } on StateError {
        // The registry was already disposed (the terminal `dispose()` ran
        // before this teardown): there is nothing left to release.
      }
    }
  }
}
