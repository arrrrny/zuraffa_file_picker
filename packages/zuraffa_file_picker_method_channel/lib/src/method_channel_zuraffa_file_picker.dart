import 'package:flutter/services.dart';
import 'package:zuraffa_file_picker_platform_interface/zuraffa_file_picker_platform_interface.dart';

/// The MethodChannel client half: the wire protocol the native plugins
/// implement (Kotlin on Android, Swift on iOS and macOS).
///
/// The channel name and protocol are shared across every platform package.
/// One client lives here so the platform interface package stays pure Dart
/// (`zuraffa_core` only) and the OS packages cannot drift from each other.
class MethodChannelZuraffaFilePicker extends ZuraffaFilePickerPlatform {
  /// The shared channel — every platform package registers the same
  /// name (`zuraffa_file_picker`).
  static const MethodChannel channel = MethodChannel('zuraffa_file_picker');

  @override
  Future<List<Map<Object?, Object?>>?> pickFiles(
    Map<Object?, Object?> options,
  ) async {
    try {
      final raw = await channel.invokeMethod<List<Object?>?>(
        FilePickerWire.pickFiles,
        options,
      );
      return raw
          ?.map((entry) => Map<Object?, Object?>.from(entry as Map))
          .toList();
    } on PlatformException catch (error) {
      throw _failure(error.code, error.message, error);
    } on MissingPluginException catch (error) {
      throw _failure('unavailable', error.message, error);
    }
  }

  @override
  Future<String?> saveFile(Map<Object?, Object?> options) async {
    try {
      return await channel.invokeMethod<String?>(
        FilePickerWire.saveFile,
        options,
      );
    } on PlatformException catch (error) {
      throw _failure(error.code, error.message, error);
    } on MissingPluginException catch (error) {
      throw _failure('unavailable', error.message, error);
    }
  }

  @override
  Future<String?> pickDirectory(String? initialDirectory) async {
    try {
      return await channel.invokeMethod<String?>(
        FilePickerWire.pickDirectory,
        initialDirectory,
      );
    } on PlatformException catch (error) {
      throw _failure(error.code, error.message, error);
    } on MissingPluginException catch (error) {
      throw _failure('unavailable', error.message, error);
    }
  }

  static FilePickerPlatformFailure _failure(
    String code,
    String? message,
    Object cause,
  ) => FilePickerPlatformFailure(
    code: code,
    message: message ?? code,
    cause: cause,
  );
}
