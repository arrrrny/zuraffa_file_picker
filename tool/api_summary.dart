// Keeps the app-facing package's public API golden (api.txt) honest.
//
//   dart run tool/api_summary.dart           # regenerate api.txt
//   dart run tool/api_summary.dart --check   # fail when it drifted
//
// The summary is the `api_summary` package's canonical text format: exported
// libraries and declarations plus the pubspec contract (environment and
// runtime dependencies) that downstream consumers resolve against.
import 'dart:io';

import 'package:api_summary/api_summary.dart';

const _packagePath = 'packages/zuraffa_file_picker';

Future<void> main(List<String> args) async {
  final check = args.contains('--check');
  if (check) {
    try {
      await expectApiSummaryClean(packagePath: _packagePath);
      stdout.writeln('api.txt is up to date.');
    } on ApiSummaryVerificationException catch (error) {
      stderr.writeln(error);
      exitCode = 1;
    }
    return;
  }

  final summary = await apiSummary(_packagePath);
  final output = ApiSummaryFormat.text.format(summary);
  File('$_packagePath/api.txt').writeAsStringSync(output);
  stdout.writeln('Wrote $_packagePath/api.txt.');
}
