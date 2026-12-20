// The published barrel: the facade plus the platform adapter surface.
import 'package:test/test.dart';
import 'package:zuraffa_file_picker/zuraffa_file_picker.dart';

void main() {
  test('the barrel exports the facade, the adapter and the mapper', () {
    expect(FilePickerService, isA<Type>());
    expect(MethodChannelFilePickerAdapter, isA<Type>());
    expect(mapPlatformError, isA<Function>());
    expect(InMemoryFilePickerAdapter, isA<Type>());
  });
}
