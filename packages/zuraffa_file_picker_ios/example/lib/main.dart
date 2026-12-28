import 'package:material_ui/material_ui.dart';
import 'package:zuraffa_file_picker_ios/zuraffa_file_picker_ios.dart';

void main() {
  ZuraffaFilePickerIOS.registerWith();
  runApp(const IOSFilePickerExampleApp());
}

/// Minimal host app demonstrating [ZuraffaFilePickerIOS.registerWith].
class IOSFilePickerExampleApp extends StatelessWidget {
  const IOSFilePickerExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'zuraffa_file_picker_ios',
      home: Scaffold(
        appBar: AppBar(title: const Text('ZuraffaFilePickerIOS')),
        body: const Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            'Run test/example_verification_test.dart for offline '
            'registration, PHPicker photo-library routing, and document '
            'picker wire verification.',
          ),
        ),
      ),
    );
  }
}
