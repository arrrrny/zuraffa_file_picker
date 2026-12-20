// Keeps each published package's public API golden (api.txt) honest.
//
//   dart run tool/api_summary.dart                       # app-facing api.txt
//   dart run tool/api_summary.dart <package-path>        # that package's api.txt
//   dart run tool/api_summary.dart --check [<path>]      # fail when it drifted
//
// The summary is the `api_summary` package's canonical text format: exported
// libraries and declarations plus the pubspec contract (environment and
// runtime dependencies) that downstream consumers resolve against.
import 'dart:io';

import 'package:api_summary/api_summary.dart';

const _appFacingPackagePath = 'packages/zuraffa_file_picker';

Future<void> main(List<String> args) async {
  final check = args.contains('--check');
  final paths = args.where((arg) => !arg.startsWith('--')).toList();
  final packagePath = paths.isEmpty ? _appFacingPackagePath : paths.first;
  if (check) {
    try {
      await expectApiSummaryClean(packagePath: packagePath);
      stdout.writeln('$packagePath/api.txt is up to date.');
    } on ApiSummaryVerificationException catch (error) {
      stderr.writeln(error);
      exitCode = 1;
    }
    return;
  }

  final summary = await apiSummary(packagePath);
  final output = ApiSummaryFormat.text.format(summary);
  File('$packagePath/api.txt').writeAsStringSync(output);
  stdout.writeln('Wrote $packagePath/api.txt.');
}
