// The published barrel: every contract symbol is reachable from it.
import 'package:test/test.dart';
import 'package:zuraffa_file_picker_platform_interface/zuraffa_file_picker_platform_interface.dart';

void main() {
  test('the barrel exports the contract and its testing surface', () {
    expect(
      DefaultZuraffaFilePickerPlatform(),
      isA<ZuraffaFilePickerPlatform>(),
    );
    expect(FilePickerWire.pickFiles, 'pickFiles');
    expect(
      FilePickerPlatformFailure(code: 'x', message: 'y'),
      isA<Exception>(),
    );
    // The testing surface is re-exported from the same barrel.
    expect(FilePickerPlatformConformanceSubject, isA<Type>());
  });
}
