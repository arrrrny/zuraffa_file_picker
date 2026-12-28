import 'package:material_ui/material_ui.dart';
import 'package:zuraffa_file_picker_android/zuraffa_file_picker_android.dart';

void main() {
  ZuraffaFilePickerAndroid.registerWith();
  runApp(const AndroidFilePickerExampleApp());
}

/// Minimal host app demonstrating [ZuraffaFilePickerAndroid.registerWith].
class AndroidFilePickerExampleApp extends StatelessWidget {
  const AndroidFilePickerExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'zuraffa_file_picker_android',
      home: Scaffold(
        appBar: AppBar(title: const Text('ZuraffaFilePickerAndroid')),
        body: const Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            'Run test/example_verification_test.dart for offline '
            'registration and Storage Access Framework wire verification.',
          ),
        ),
      ),
    );
  }
}
