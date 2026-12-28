import 'package:material_ui/material_ui.dart';
import 'package:zuraffa_file_picker_macos/zuraffa_file_picker_macos.dart';

void main() {
  ZuraffaFilePickerMacOS.registerWith();
  runApp(const MacOSFilePickerExampleApp());
}

/// Minimal host app demonstrating [ZuraffaFilePickerMacOS.registerWith].
class MacOSFilePickerExampleApp extends StatelessWidget {
  const MacOSFilePickerExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'zuraffa_file_picker_macos',
      home: Scaffold(
        appBar: AppBar(title: const Text('ZuraffaFilePickerMacOS')),
        body: const Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            'Run test/example_verification_test.dart for offline '
            'registration and NSOpenPanel/NSSavePanel wire verification.',
          ),
        ),
      ),
    );
  }
}
