// The workspace root's own suite.
//
// `zci workspace all` runs format, analyze and test for EVERY member of the
// pub workspace, the root package included: a root without a `test/`
// directory failed the whole gate with "No test files were passed and the
// default test/ directory doesn't exist". These tests are the invariants only
// the root can see -- one resolution, every member's version and routing in
// it -- so the root suite is real evidence, not a placeholder.
import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

final Directory _root = Directory.current;

File _pubspec([String entry = '.']) =>
    File('${_root.path}/$entry/pubspec.yaml');

/// The `- <dir>` entries of the root pubspec's `workspace:` block.
List<String> _workspaceEntries() {
  final entries = <String>[];
  var inBlock = false;
  for (final line in _pubspec().readAsLinesSync()) {
    final trimmed = line.trim();
    if (!inBlock) {
      inBlock = trimmed == 'workspace:';
      continue;
    }
    if (trimmed.isEmpty || trimmed.startsWith('#')) continue;
    if (!trimmed.startsWith('- ')) break;
    entries.add(
      trimmed.substring(2).replaceFirst(RegExp(r'\s+#.*$'), '').trim(),
    );
  }
  return entries;
}

String _field(File pubspec, String field) {
  final match = RegExp(
    '^$field:\\s*(\\S+)',
    multiLine: true,
  ).firstMatch(pubspec.readAsStringSync());
  expect(match, isNotNull, reason: '${pubspec.path} has no $field line');
  return match!.group(1)!;
}

void main() {
  final entries = _workspaceEntries();

  test('every workspace member exists and is in the one resolution', () {
    expect(entries, isNotEmpty, reason: 'the root declares no workspace');
    final names = <String>[];
    for (final entry in entries) {
      expect(
        _pubspec(entry).existsSync(),
        isTrue,
        reason: '$entry is declared but has no pubspec.yaml',
      );
      names.add(_field(_pubspec(entry), 'name'));
    }
    expect(
      names.toSet(),
      hasLength(names.length),
      reason: 'two workspace members share a package name: $names',
    );
    final config =
        jsonDecode(
              File(
                '${_root.path}/.dart_tool/package_config.json',
              ).readAsStringSync(),
            )
            as Map<String, Object?>;
    final resolved = <String>{
      for (final package in config['packages'] as List)
        (package as Map<String, Object?>)['name'] as String,
    };
    for (final name in names) {
      expect(
        resolved,
        contains(name),
        reason: '$name is declared but missing from the workspace resolution',
      );
    }
  });

  test('every workspace member carries the workspace version', () {
    final version = _field(_pubspec(), 'version');
    for (final entry in entries) {
      expect(
        _field(_pubspec(entry), 'version'),
        version,
        reason: '$entry drifted from the mono version $version',
      );
    }
  });

  test('the mutation scope names existing files and directories', () {
    final scope = File('${_root.path}/mutation-scope.xml').readAsStringSync();
    for (final match in RegExp(r'<file>([^<]+)</file>').allMatches(scope)) {
      expect(
        File('${_root.path}/${match.group(1)}').existsSync(),
        isTrue,
        reason: 'mutation scope names a missing file: ${match.group(1)}',
      );
    }
    for (final match in RegExp(
      r'working-directory="([^"]+)"',
    ).allMatches(scope)) {
      expect(
        Directory('${_root.path}/${match.group(1)}').existsSync(),
        isTrue,
        reason:
            'mutation command runs in a missing directory: '
            '${match.group(1)}',
      );
    }
  });
}
