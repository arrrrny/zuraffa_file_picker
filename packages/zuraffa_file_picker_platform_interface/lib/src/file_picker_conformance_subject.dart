import 'package:zuraffa_core/testing.dart';
import 'package:zuraffa_core/zuraffa_core.dart';

/// The reusable [ZfaPlatformConformanceSubject] for an OS implementation of
/// zuraffa_file_picker (arrrrny/zuraffa_core#362).
///
/// An `_android` / `_ios` / `_macos` package supplies its `registerWith`
/// entrypoint, the port it binds, the call under test and its own native
/// error shapes; the rest of the contract (which context the suite uses,
/// which module it starts and stops, what counts as a live resource) is the
/// family's, so it lives here once:
///
/// ```dart
/// ZfaPlatformConformanceSuite(
///   harness: harness,
///   subject: FilePickerPlatformConformanceSubject(
///     name: 'zuraffa_file_picker_android',
///     module: FilePickerModule(),
///     register: ZuraffaFilePickerAndroid.registerWith,
///     boundPort: () => filePickerPorts.port,
///     invoke: (context) async =>
///         (await MethodChannelFilePickerAdapter(host: PickerHost.android)
///                 .pickFiles(const FilePickOptions(), context))
///             .map<Object?>((value) => value),
///     platformErrors: {
///       FilePickerPlatformFailure(code: 'channel-error', message: '…'):
///           zfaPlatformChannelErrorCode,
///     },
///     liveResourceCount: () => 1,
///   ),
/// ).run();
/// ```
class FilePickerPlatformConformanceSubject
    implements ZfaPlatformConformanceSubject {
  /// Creates the subject from the implementation's own wiring.
  FilePickerPlatformConformanceSubject({
    required this.name,
    required this.module,
    required void Function() register,
    required ZfaPlatformPort? Function() boundPort,
    required Future<Result<Object?, AppFailure>> Function(ZfaContext context)
    invoke,
    required this.platformErrors,
    required int Function() liveResourceCount,
  }) : _register = register,
       _boundPort = boundPort,
       _invoke = invoke,
       _liveResourceCount = liveResourceCount;

  @override
  final String name;

  @override
  final ZfaModule module;

  @override
  final Map<Object, String> platformErrors;

  final void Function() _register;
  final ZfaPlatformPort? Function() _boundPort;
  final Future<Result<Object?, AppFailure>> Function(ZfaContext context)
  _invoke;
  final int Function() _liveResourceCount;

  @override
  ZfaContext liveContext() => ZfaContext.root();

  @override
  ZfaContext cancelledContext() =>
      ZfaContext.root(cancellation: CancellationToken()..cancel('conformance'));

  @override
  Future<Result<Object?, AppFailure>> invoke(ZfaContext context) =>
      _invoke(context);

  @override
  ZfaPlatformPort? registerWith() {
    _register();
    return _boundPort();
  }

  @override
  int get liveResourceCount => _liveResourceCount();
}
