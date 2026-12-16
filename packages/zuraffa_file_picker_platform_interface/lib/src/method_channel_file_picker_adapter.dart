import 'package:flutter/foundation.dart';
import 'package:zuraffa_core/zuraffa_core.dart';
import 'package:zuraffa_file_picker/zuraffa_file_picker.dart';

import 'file_picker_platform_interface.dart';
import 'platform_failures.dart';

/// Bridges the [ZuraffaFilePickerPlatform] native implementation onto
/// the package's pure-Dart [FilePickerPort], so apps register the real
/// platform stack with the same constructor-injected seam as the
/// in-memory tests:
///
/// ```dart
/// final port = MethodChannelFilePickerAdapter();
/// final service = FilePickerService(port: port);
/// ```
///
/// A dismissed picker (`null` from the platform) becomes an empty
/// [FilePickResult] — cancellation stays a plain value end to end, never
/// an [Err]. A `PlatformException` (or a missing plugin) is mapped at this
/// boundary onto a typed [AppFailure]; a raw exception never crosses it.
/// A missing or malformed descriptor field degrades to a safe default
/// (size `0`, mime `null`) instead of crashing the flow.
class MethodChannelFilePickerAdapter implements FilePickerPort {
  /// The `ZfaPlatformPort` teardown: the adapter owns no resources of its
  /// own (the platform instance is process-wide), so this is a no-op.
  @override
  Future<void> dispose() async {}

  /// The platform instance backing this adapter (defaults to
  /// [ZuraffaFilePickerPlatform.instance]).
  final ZuraffaFilePickerPlatform platform;

  /// The host this adapter serves. Defaults to the ambient
  /// [defaultTargetPlatform]; the iOS package pins [PickerHost.ios]
  /// explicitly so its routing is testable without the device.
  final PickerHost host;

  MethodChannelFilePickerAdapter({
    ZuraffaFilePickerPlatform? platform,
    PickerHost? host,
  }) : platform = platform ?? ZuraffaFilePickerPlatform.instance,
       host = host ?? _ambientHost();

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

  /// The ambient `defaultTargetPlatform` mapped onto [PickerHost].
  static PickerHost _ambientHost() {
    switch (defaultTargetPlatform) {
      case TargetPlatform.iOS:
        return PickerHost.ios;
      case TargetPlatform.android:
        return PickerHost.android;
      case TargetPlatform.macOS:
        return PickerHost.macos;
      default:
        return PickerHost.other;
    }
  }

  static int _toInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }
}
