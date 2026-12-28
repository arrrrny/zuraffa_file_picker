import 'package:material_ui/material_ui.dart';
import 'package:zuraffa_file_picker_method_channel/zuraffa_file_picker_method_channel.dart';
import 'package:zuraffa_file_picker_platform_interface/zuraffa_file_picker_platform_interface.dart';

void main() {
  runApp(const MethodChannelFilePickerExampleApp());
}

/// Minimal host app demonstrating the shared [MethodChannelZuraffaFilePicker]
/// client and its wire channel name.
class MethodChannelFilePickerExampleApp extends StatelessWidget {
  const MethodChannelFilePickerExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'zuraffa_file_picker_method_channel',
      home: Scaffold(
        appBar: AppBar(title: const Text('MethodChannelZuraffaFilePicker')),
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Channel: ${MethodChannelZuraffaFilePicker.channel.name}'),
              const SizedBox(height: 8),
              const Text(
                'Methods: ${FilePickerWire.pickFiles}, '
                '${FilePickerWire.saveFile}, ${FilePickerWire.pickDirectory}',
              ),
              const SizedBox(height: 16),
              const Text(
                'Run test/example_verification_test.dart for offline '
                'deterministic verification using fake BinaryMessenger handlers.',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
