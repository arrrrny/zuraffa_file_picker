import 'package:zuraffa_core/zuraffa_core.dart';

import 'entities/file_pick_options/file_pick_options.dart';
import 'entities/file_pick_result/file_pick_result.dart';
import 'entities/file_save_options/file_save_options.dart';

/// The technology-agnostic file picking contract (FR-001).
///
/// Consumers program against this port; platform adapters
/// (zuraffa_file_picker_android/ios/macos) implement it. The default
/// [InMemoryFilePickerAdapter] is a pure-Dart scripted adapter so the
/// whole package — and every app's picker flow — tests without a
/// platform.
///
/// Every operation takes the ambient [ZfaContext] as its trailing
/// positional argument and answers a typed [Result]: an [Ok] carrying the
/// picked value, or an [Err] carrying an [AppFailure] the adapter mapped
/// from the platform boundary. Cancellation is never an exception and
/// never an [Err]: a dismissed picker resolves to an empty
/// [FilePickResult] (`isCanceled`) or a `null` path.
abstract class FilePickerPort implements ZfaPlatformPort {
  /// Releases every resource this port holds.
  ///
  /// The `ZfaPlatformPort` lifecycle contract
  /// (arrrrny/zuraffa_core#362): idempotent, and it must not throw. The
  /// default implementation releases nothing; an adapter holding native
  /// handles, subscriptions or scripts overrides it.
  @override
  Future<void> dispose() async {}

  /// Opens the system file picker for [options].
  ///
  /// Returns the picked files, or an empty [FilePickResult]
  /// (`isCanceled == true`) when the user dismissed the picker.
  Future<Result<FilePickResult, AppFailure>> pickFiles(
    FilePickOptions options,
    ZfaContext context,
  );

  /// Opens a save dialog (or a create-document flow) for [options].
  ///
  /// Returns the path of the saved document — a readable snapshot of
  /// what was written — or `null` when the user canceled.
  Future<Result<String?, AppFailure>> saveFile(
    FileSaveOptions options,
    ZfaContext context,
  );

  /// Opens a directory picker.
  ///
  /// Returns the selected directory path, or `null` when the user
  /// canceled.
  Future<Result<String?, AppFailure>> pickDirectory(
    ZfaContext context, {
    String? initialDirectory,
  });
}
