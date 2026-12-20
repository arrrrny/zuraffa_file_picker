# zuraffa_file_picker_method_channel

The shared Flutter-side `MethodChannel` client for the
`zuraffa_file_picker` federated OS implementations.

It carries the wire protocol and the typed error mapping between the
pure-Dart platform interface and the native plugins (Kotlin on Android,
Swift on iOS and macOS). The platform interface stays `zuraffa_core`-only;
the Android, iOS and macOS packages each register this one client.
