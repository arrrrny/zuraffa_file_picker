import 'package:zuraffa_core/zuraffa_core.dart';
import 'package:zuraffa_file_picker_platform_interface/zuraffa_file_picker_platform_interface.dart';

import '../../domain/entities/enums/picker_host.dart';
import '../../domain/entities/file_pick_options/file_pick_options.dart';
import '../../domain/entities/file_pick_result/file_pick_result.dart';
import '../../domain/entities/file_save_options/file_save_options.dart';
import '../../domain/entities/picked_file/picked_file.dart';
import '../../domain/file_picker_port.dart';
import '../../domain/picker_source_router.dart';
import 'platform_failures.dart';

/// Bridges the [ZuraffaFilePickerPlatform] native implementation onto
/// the package's pure-Dart [FilePickerPort], so apps register the real
/// platform stack with the same constructor-injected seam as the
/// in-memory tests:
///
/// ```dart
/// final port = MethodChannelFilePickerAdapter(host: PickerHost.android);
/// final service = FilePickerService(port: port);
/// ```
///
/// A dismissed picker (`null` from the platform) becomes an empty
/// [FilePickResult] — cancellation stays a plain value end to end, never
/// an [Err]. A typed [FilePickerPlatformFailure] (or any other error) is
/// mapped at this boundary onto a typed [AppFailure]; a raw exception
/// never crosses it. A missing or malformed descriptor field degrades to
/// a safe default (size `0`, mime `null`) instead of crashing the flow.
class MethodChannelFilePickerAdapter implements FilePickerPort {
  /// The `ZfaPlatformPort` teardown: the adapter owns no resources of its
  /// own (the platform instance is process-wide), so this is a no-op.
  @override
  Future<void> dispose() async {}

  /// The platform instance backing this adapter (defaults to
  /// [ZuraffaFilePickerPlatform.instance]).
  final ZuraffaFilePickerPlatform platform;

  /// The host this adapter serves. Each OS package pins its own host so
  /// routing is testable without the device; the pure-Dart default is
  /// [PickerHost.other].
  final PickerHost host;

  MethodChannelFilePickerAdapter({
    ZuraffaFilePickerPlatform? platform,
    this.host = PickerHost.other,
  }) : platform = platform ?? ZuraffaFilePickerPlatform.instance;

  @override
  Future<Result<FilePickResult, AppFailure>> pickFiles(
    FilePickOptions options,
    ZfaContext context,
  ) async {
    try {
      final aborted = context.abortFailure;
      if (aborted != null) return Err(aborted);
      final descriptors = await platform.pickFiles({
        FilePickerWire.type: options.type.name,
        FilePickerWire.allowedExtensions: List<String>.of(
          options.allowedExtensions,
        ),
        FilePickerWire.multiple: options.multiple,
        // The resolved source travels on the wire: the native side only
        // switches on an explicit `document` / `photoLibrary` value.
        FilePickerWire.source: PickerSourceRouter.resolve(
          type: options.type,
          requested: options.source,
          host: host,
        ).name,
        if (options.initialDirectory != null)
          FilePickerWire.initialDirectory: options.initialDirectory,
      });
      if (descriptors == null) return const Ok(FilePickResult.canceled);
      return Ok(
        FilePickResult(
          files: [
            for (final descriptor in descriptors) _toPickedFile(descriptor),
          ],
        ),
      );
    } catch (error) {
      return Err(mapPlatformError(error));
    }
  }

  @override
  Future<Result<String?, AppFailure>> saveFile(
    FileSaveOptions options,
    ZfaContext context,
  ) async {
    try {
      final aborted = context.abortFailure;
      if (aborted != null) return Err(aborted);
      return Ok(
        await platform.saveFile({
          if (options.fileName != null)
            FilePickerWire.fileName: options.fileName,
          if (options.initialDirectory != null)
            FilePickerWire.initialDirectory: options.initialDirectory,
          if (options.bytes != null) FilePickerWire.bytes: options.bytes,
        }),
      );
    } catch (error) {
      return Err(mapPlatformError(error));
    }
  }

  @override
  Future<Result<String?, AppFailure>> pickDirectory(
    ZfaContext context, {
    String? initialDirectory,
  }) async {
    try {
      final aborted = context.abortFailure;
      if (aborted != null) return Err(aborted);
      return Ok(await platform.pickDirectory(initialDirectory));
    } catch (error) {
      return Err(mapPlatformError(error));
    }
  }

  static PickedFile _toPickedFile(Map<Object?, Object?> descriptor) =>
      PickedFile.fromTrusted(
        path: '${descriptor[FilePickerWire.path] ?? ''}',
        name: '${descriptor[FilePickerWire.name] ?? ''}',
        size: _toInt(descriptor[FilePickerWire.size]),
        mimeType: descriptor[FilePickerWire.mimeType]?.toString(),
      );

  static int _toInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }
}
