import 'package:zuraffa_core/zuraffa_core.dart';

import '../entities/file_pick_options/file_pick_options.dart';
import '../entities/file_pick_result/file_pick_result.dart';
import '../file_picker_port.dart';

/// File picking as an application use case (FR-003): pick files through
/// the [FilePickerPort], carrying the ambient [ZfaContext] so
/// cancellation, deadlines and budget reach the platform boundary.
/// Pure — no statics, no Flutter, no service locator.
class PickFilesUseCase {
  PickFilesUseCase(this._port);

  final FilePickerPort _port;

  /// Executes the use case for [options] under [context].
  Future<Result<FilePickResult, AppFailure>> call(
    FilePickOptions options,
    ZfaContext context,
  ) => _port.pickFiles(options, context);
}
