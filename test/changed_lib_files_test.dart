// The CI TDD-evidence step classifies a diff as "lib behaviour changed" or
// not before it audits anything. That classification lives in
// `scripts/changed-lib-files.sh` so it can be tested here: a Zorphy
// regeneration touches `lib/**/*.zorphy.dart`, `zfa tdd verify` audits none
// of them, and the step's vacuous-pass guard reddened master when it counted
// a generated-only diff as behaviour (run 51293869900).
import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

void main() {
  late Directory repo;
  late String script;

  setUp(() {
    script = '${Directory.current.path}/scripts/changed-lib-files.sh';

    repo = Directory.systemTemp.createTempSync('changed-lib-files-');
    _git(repo, ['init', '-q']);
    _write(repo, 'lib/src/picked_file.zorphy.dart', '// generated\n');
    _write(repo, 'lib/src/picked_file.dart', 'class PickedFile {}\n');
    _write(repo, 'test/picked_file_test.dart', 'void main() {}\n');
    _commit(repo, 'base');

    // Every case needs the script, so a missing script is a red test in
    // every case -- not a vacuous pass of the generated-only one.
    expect(File(script).existsSync(), isTrue, reason: 'missing $script');
  });

  tearDown(() {
    if (repo.existsSync()) repo.deleteSync(recursive: true);
  });

  test('a generated-source-only diff owes no TDD evidence', () {
    _write(repo, 'lib/src/picked_file.zorphy.dart', '// regenerated\n');
    _commit(repo, 'regenerate zorphy');
    expect(_changed(repo, script, 'HEAD^'), isEmpty);
  });

  test('a hand-written lib change is reported', () {
    _write(repo, 'lib/src/picked_file.dart', 'class PickedFile { int id; }\n');
    _commit(repo, 'behaviour');
    expect(_changed(repo, script, 'HEAD^'), ['lib/src/picked_file.dart']);
  });

  test('a test-only diff owes no TDD evidence', () {
    _write(repo, 'test/picked_file_test.dart', 'void main() { test(); }\n');
    _commit(repo, 'test');
    expect(_changed(repo, script, 'HEAD^'), isEmpty);
  });

  test('a mixed diff reports only the hand-written lib file', () {
    _write(repo, 'lib/src/picked_file.zorphy.dart', '// regenerated\n');
    _write(repo, 'lib/src/picked_file.dart', 'class PickedFile { int id; }\n');
    _commit(repo, 'mixed');
    expect(_changed(repo, script, 'HEAD^'), ['lib/src/picked_file.dart']);
  });

  test('an unchanged range is empty', () {
    expect(_changed(repo, script, 'HEAD'), isEmpty);
  });

  test('a bad base fails loudly instead of reading as no change', () {
    final result = Process.runSync('sh', [
      script,
      'no-such-ref',
      'HEAD',
    ], workingDirectory: repo.path);
    expect(result.exitCode, isNot(0));
    expect(result.stdout.toString(), isEmpty);
  });
}

List<String> _changed(Directory repo, String script, String base) {
  final result = Process.runSync('sh', [
    script,
    base,
    'HEAD',
  ], workingDirectory: repo.path);
  expect(result.exitCode, 0, reason: result.stderr.toString());
  return const LineSplitter()
      .convert(result.stdout.toString())
      .where((line) => line.isNotEmpty)
      .toList();
}

void _write(Directory repo, String path, String content) {
  final file = File('${repo.path}/$path');
  file.parent.createSync(recursive: true);
  file.writeAsStringSync(content);
}

void _commit(Directory repo, String message) {
  _git(repo, ['add', '-A']);
  _git(repo, [
    '-c',
    'user.name=ci',
    '-c',
    'user.email=ci@example.com',
    'commit',
    '-qm',
    message,
  ]);
}

void _git(Directory repo, List<String> args) {
  final result = Process.runSync('git', args, workingDirectory: repo.path);
  if (result.exitCode != 0) {
    throw StateError('git ${args.join(' ')}: ${result.stderr}');
  }
}
