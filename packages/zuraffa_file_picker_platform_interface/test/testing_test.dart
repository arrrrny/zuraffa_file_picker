// The testing barrel: the conformance subject is importable on its own.
import 'package:test/test.dart';
import 'package:zuraffa_file_picker_platform_interface/testing.dart';

void main() {
  test('testing.dart exports the reusable conformance subject', () {
    expect(FilePickerPlatformConformanceSubject, isA<Type>());
  });
}
