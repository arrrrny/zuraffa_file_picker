import 'package:flutter/foundation.dart';
import 'package:zuraffa_core/zuraffa_core.dart';
import 'package:zuraffa_file_picker/zuraffa_file_picker.dart';

/// Which adapter backs the service the UI drives.
enum PickerMode { live, simulator }

/// One recorded operation outcome in the flow log.
@immutable
class FlowEntry {
  const FlowEntry(this.text, {required this.isError});

  final String text;
  final bool isError;
}

/// The app's state holder: routes every operation through the active
/// [FilePickerService], records the outcome in the flow log, and surfaces
/// failures verbatim instead of swallowing them.
class PickerController extends ChangeNotifier {
  PickerController({required this.live, required this.simulatorAdapter})
    : simulator = FilePickerService(port: simulatorAdapter);

  /// The platform-registered stack (real method-channel adapters).
  final FilePickerService live;

  /// The scripted pure-Dart adapter.
  final InMemoryFilePickerAdapter simulatorAdapter;

  /// A service bound to the scripted adapter.
  final FilePickerService simulator;

  PickerMode mode = PickerMode.live;

  FilePickerService get service => mode == PickerMode.live ? live : simulator;

  /// Latest outcomes, newest first.
  final List<FlowEntry> log = [];

  /// The verbatim error from the last failed operation, if any.
  String? error;

  /// The last pick result (rendered by the pick panel).
  FilePickResult? lastPickResult;

  /// The last saved path (rendered by the save panel).
  String? lastSavePath;

  /// Whether the last [saveFile] was dismissed.
  bool lastSaveCanceled = false;

  /// The last directory (rendered by the directory panel).
  String? lastDirectory;

  /// Whether the last [pickDirectory] was dismissed.
  bool lastDirectoryCanceled = false;

  void setMode(PickerMode newMode) {
    mode = newMode;
    notifyListeners();
  }

  void _record(String text, {bool isError = false}) {
    log.insert(0, FlowEntry(text, isError: isError));
    if (log.length > 50) log.removeLast();
  }

  Future<void> pickFiles(FilePickOptions options) async {
    final result = await service.pickFiles(options, ZfaContext.root());
    result.fold(
      (picked) {
        lastPickResult = picked;
        error = null;
        _record(
          picked.isCanceled
              ? 'pickFiles → canceled'
              : 'pickFiles → ${picked.files.length} file(s): '
                    '${picked.files.map((f) => f.name).join(", ")}',
        );
      },
      (failure) {
        error = failure.message;
        _record('pickFiles → ${failure.message}', isError: true);
      },
    );
    notifyListeners();
  }

  Future<void> saveFile(FileSaveOptions options) async {
    final result = await service.saveFile(options, ZfaContext.root());
    result.fold(
      (path) {
        lastSavePath = path;
        lastSaveCanceled = path == null;
        error = null;
        _record(path == null ? 'saveFile → canceled' : 'saveFile → $path');
      },
      (failure) {
        error = failure.message;
        _record('saveFile → ${failure.message}', isError: true);
      },
    );
    notifyListeners();
  }

  Future<void> pickDirectory({String? initialDirectory}) async {
    final result = await service.pickDirectory(
      initialDirectory: initialDirectory,
      context: ZfaContext.root(),
    );
    result.fold(
      (path) {
        lastDirectory = path;
        lastDirectoryCanceled = path == null;
        error = null;
        _record(
          path == null ? 'pickDirectory → canceled' : 'pickDirectory → $path',
        );
      },
      (failure) {
        error = failure.message;
        _record('pickDirectory → ${failure.message}', isError: true);
      },
    );
    notifyListeners();
  }

  /// Dismisses the error banner.
  void clearError() {
    error = null;
    notifyListeners();
  }
}
