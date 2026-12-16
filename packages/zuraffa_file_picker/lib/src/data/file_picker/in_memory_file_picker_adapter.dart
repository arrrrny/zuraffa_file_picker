import 'package:zuraffa_core/zuraffa_core.dart';

import '../../domain/entities/file_pick_options/file_pick_options.dart';
import '../../domain/entities/file_pick_result/file_pick_result.dart';
import '../../domain/entities/file_save_options/file_save_options.dart';
import '../../domain/file_picker_port.dart';

/// Pure-Dart default adapter (FR-005): a scripted file picker. Without a
/// script every operation reports "the user canceled", so production code
/// paths can run headless; tests script the outcomes a real picker would
/// produce and can assert on the options the caller sent.
///
/// ```dart
/// final adapter = InMemoryFilePickerAdapter()
///   ..setNextPickResult(FilePickResult(files: [
///     PickedFile(path: '/tmp/a.png', name: 'a.png', size: 128),
///   ]));
/// final result = await adapter.pickFiles(
///   const FilePickOptions(),
///   ZfaContext.root(),
/// );
/// ```
class InMemoryFilePickerAdapter implements FilePickerPort {
  FilePickResult? _nextPickResult;
  String? _nextSavePath;
  String? _nextDirectory;
  AppFailure? _nextFailure;

  /// The options the last [pickFiles] call received.
  FilePickOptions? lastPickOptions;

  /// The options the last [saveFile] call received.
  FileSaveOptions? lastSaveOptions;

  /// The initial directory the last [pickDirectory] call received.
  String? lastDirectoryInitial;

  /// Scripts the outcome of the next [pickFiles] call (one-shot; further
  /// calls return the canceled result until scripted again).
  void setNextPickResult(FilePickResult result) => _nextPickResult = result;

  /// Scripts the outcome of the next [saveFile] call (one-shot; further
  /// calls return `null` — canceled — until scripted again).
  void setNextSavePath(String? path) => _nextSavePath = path;

  /// Scripts the outcome of the next [pickDirectory] call (one-shot;
  /// further calls return `null` — canceled — until scripted again).
  void setNextDirectory(String? path) => _nextDirectory = path;

  /// Scripts an [Err] for the next call of any operation (one-shot), so a
  /// failure path can be exercised without a platform.
  void setNextFailure(AppFailure failure) => _nextFailure = failure;

  /// Clears every script and recorded call.
  void reset() {
    _nextPickResult = null;
    _nextSavePath = null;
    _nextDirectory = null;
    _nextFailure = null;
    lastPickOptions = null;
    lastSaveOptions = null;
    lastDirectoryInitial = null;
  }

  /// The `ZfaPlatformPort` teardown: releases the scripts this adapter
  /// holds. Idempotent and never throws.
  @override
  Future<void> dispose() async => reset();

  AppFailure? _takeFailure() {
    final failure = _nextFailure;
    _nextFailure = null;
    return failure;
  }

  @override
  Future<Result<FilePickResult, AppFailure>> pickFiles(
    FilePickOptions options,
    ZfaContext context,
  ) async {
    lastPickOptions = options;
    final aborted = context.abortFailure;
    if (aborted != null) return Err(aborted);
    final failure = _takeFailure();
    try {
      if (failure != null) return Err(failure);
      return Ok(_nextPickResult ?? FilePickResult.canceled);
    } finally {
      _nextPickResult = null;
    }
  }

  @override
  Future<Result<String?, AppFailure>> saveFile(
    FileSaveOptions options,
    ZfaContext context,
  ) async {
    lastSaveOptions = options;
    final aborted = context.abortFailure;
    if (aborted != null) return Err(aborted);
    final failure = _takeFailure();
    try {
      if (failure != null) return Err(failure);
      return Ok(_nextSavePath);
    } finally {
      _nextSavePath = null;
    }
  }

  @override
  Future<Result<String?, AppFailure>> pickDirectory(
    ZfaContext context, {
    String? initialDirectory,
  }) async {
    lastDirectoryInitial = initialDirectory;
    final aborted = context.abortFailure;
    if (aborted != null) return Err(aborted);
    final failure = _takeFailure();
    try {
      if (failure != null) return Err(failure);
      return Ok(_nextDirectory);
    } finally {
      _nextDirectory = null;
    }
  }
}
