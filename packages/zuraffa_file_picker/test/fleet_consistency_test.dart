// Fleet consistency contract (zik_zak spec 1205, FR-7/FR-9/FR-11).
//
// Every federated member shares the fleet mono version, the `zuraffa`
// constraint moves with it, the README install guide shows it, CI
// exercises every member, and no pubspec points outside the repo (a
// sibling-path override cannot resolve on CI or on a fresh clone).
import 'dart:io';

import 'package:test/test.dart';

const _members = [
  'zuraffa_file_picker',
  'zuraffa_file_picker_platform_interface',
  'zuraffa_file_picker_method_channel',
  'zuraffa_file_picker_android',
  'zuraffa_file_picker_ios',
  'zuraffa_file_picker_macos',
];

/// Repo root, as seen from this package's directory (`packages/
/// zuraffa_file_picker`, the working directory of `dart test`).
final Directory _repoRoot = Directory.current.parent.parent;

File _memberPubspec(String member) =>
    File('${_repoRoot.path}/packages/$member/pubspec.yaml');

String _read(File file, String what) {
  expect(file.existsSync(), isTrue, reason: '$what is missing at ${file.path}');
  return file.readAsStringSync();
}

/// The version line of a member's pubspec.
String _versionOf(String member) {
  final text = _read(_memberPubspec(member), '$member pubspec');
  final match = RegExp(r'^version:\s*(\S+)', multiLine: true).firstMatch(text);
  expect(match, isNotNull, reason: '$member pubspec has no version line');
  return match!.group(1)!;
}

void main() {
  test('every federated member carries the same mono version (FR-11)', () {
    final versions = {for (final m in _members) m: _versionOf(m)};
    expect(
      versions.values.toSet(),
      hasLength(1),
      reason:
          'fleet mono version policy: all members at one version, '
          'got $versions',
    );
  });

  test('the family `zuraffa_core` constraint is the v8 kernel (FR-11)', () {
    final text = _read(_memberPubspec('zuraffa_file_picker'), 'app pubspec');
    final match = RegExp(
      r'^  zuraffa_core:\s*\^(\S+)',
      multiLine: true,
    ).firstMatch(text);
    expect(
      match,
      isNotNull,
      reason: 'app pubspec declares no zuraffa_core pin',
    );
    expect(
      match!.group(1),
      startsWith('8.0.0-dev.'),
      reason: 'the migrated family runs on the v8 kernel line',
    );
    // v8 forbids the old family package: zuraffa_core replaces it.
    expect(
      RegExp(r'^\s+zuraffa:\s', multiLine: true).hasMatch(text),
      isFalse,
      reason: 'no pubspec may depend on the v7 `zuraffa` package',
    );
  });

  test('README install guide shows the fleet version (FR-9)', () {
    final version = _versionOf('zuraffa_file_picker');
    final readme = _read(File('${_repoRoot.path}/README.md'), 'README');
    expect(
      readme,
      contains('zuraffa_file_picker: ^$version'),
      reason: 'README install snippet must pin the current fleet version',
    );
  });

  test('README reads cold: platform matrix and adoption note (FR-9)', () {
    final readme = _read(File('${_repoRoot.path}/README.md'), 'README');
    expect(readme, contains('## Platform support'));
    expect(readme, contains('## Adoption status'));
  });

  test('CI exercises every federated member (FR-7)', () {
    final workflow = _read(
      File('${_repoRoot.path}/.github/workflows/ci.yml'),
      'CI workflow',
    );
    // The blueprint's shared gate runs `zci workspace all` across every
    // workspace member, so calling it covers them all; an explicit per-member
    // job/step still counts.
    final callsFederatedWorkspaceGate = RegExp(
      r'arrrrny/zuraffa_ci/\.github/workflows/'
      r'reusable-federated-plugin\.yml@[0-9a-f]{40}',
    ).hasMatch(workflow);
    for (final member in _members) {
      expect(
        callsFederatedWorkspaceGate || workflow.contains(member),
        isTrue,
        reason: 'CI workflow must cover $member',
      );
    }
  });

  test('every member CHANGELOG mentions the fleet version (FR-8)', () {
    final version = _versionOf('zuraffa_file_picker');
    for (final member in _members) {
      final changelog = _read(
        File('${_repoRoot.path}/packages/$member/CHANGELOG.md'),
        '$member changelog',
      );
      expect(
        changelog,
        contains('## $version'),
        reason:
            'pub publish fails validation when the changelog does not '
            'mention the current version',
      );
    }
  });

  test('no pubspec points outside the repo (CI would not resolve)', () {
    final pubspecs = [
      for (final member in _members)
        File('${_repoRoot.path}/packages/$member/pubspec.yaml'),
      File(
        '${_repoRoot.path}/packages/zuraffa_file_picker/example/pubspec.yaml',
      ),
    ];
    for (final pubspec in pubspecs) {
      final text = _read(
        pubspec,
        '${pubspec.parent.path.split('/').last} pubspec',
      );
      for (final match in RegExp(
        r'''path:\s*["']?([^"'\s]+)''',
      ).allMatches(text)) {
        final resolved = Uri.file(
          '${pubspec.parent.path}/',
        ).resolve(match.group(1)!);
        expect(
          resolved.toFilePath().startsWith('${_repoRoot.path}/'),
          isTrue,
          reason:
              '${pubspec.path} points outside the repo: '
              '${match.group(1)} resolves to ${resolved.toFilePath()}',
        );
      }
    }
  });

  _blueprint();
}

// ---------------------------------------------------------------------------
// The federated blueprint (ZFA019), pinned so a release cannot regress it.

void _blueprint() {
  final interfaceDir = Directory(
    '${_repoRoot.path}/packages/zuraffa_file_picker_platform_interface',
  );

  String readInterface(String relative) =>
      _read(File('${interfaceDir.path}/$relative'), 'interface $relative');

  /// Every Dart source under the interface package (lib + test).
  List<File> interfaceSources() {
    final files = <File>[];
    for (final root in ['lib', 'test']) {
      final dir = Directory('${interfaceDir.path}/$root');
      if (!dir.existsSync()) continue;
      files.addAll(
        dir
            .listSync(recursive: true)
            .whereType<File>()
            .where((file) => file.path.endsWith('.dart')),
      );
    }
    return files;
  }

  group('blueprint (ZFA019)', () {
    test('the platform interface depends on zuraffa_core only', () {
      final text = readInterface('pubspec.yaml');
      final block = RegExp(
        r'^dependencies:\n((?:  .*\n|\n)*)',
        multiLine: true,
      ).firstMatch(text)!.group(1)!;
      final names = RegExp(
        r'^  ([a-z_]+):',
        multiLine: true,
      ).allMatches(block).map((match) => match.group(1)).toSet();
      expect(names, {
        'zuraffa_core',
      }, reason: 'the contract package must stay kernel-only');
      expect(
        RegExp(r'^  flutter:', multiLine: true).hasMatch(block),
        isFalse,
        reason: 'the Flutter channel half belongs to the OS packages',
      );
    });

    test('the interface declares verifyToken over a ZfaPlatformPort', () {
      final sources = interfaceSources()
          .map((file) => file.readAsStringSync())
          .join('\n');
      expect(sources, contains('verifyToken'));
      expect(sources, contains('implements ZfaPlatformPort'));
    });

    test('the interface package has no Flutter imports', () {
      for (final file in interfaceSources()) {
        expect(
          RegExp(
            r'''import\s+['"]package:flutter/''',
          ).hasMatch(file.readAsStringSync()),
          isFalse,
          reason: '${file.path} imports Flutter; the interface is pure Dart',
        );
      }
    });

    test('the interface test runs the shared conformance suite', () {
      final tests = interfaceSources()
          .where((file) => file.path.contains('/test/'))
          .map((file) => file.readAsStringSync())
          .join('\n');
      expect(tests, contains('ZfaPlatformConformanceSuite'));
    });

    test('both published barrels carry a non-empty api.txt golden', () {
      for (final package in [
        'zuraffa_file_picker',
        'zuraffa_file_picker_platform_interface',
      ]) {
        final golden = File('${_repoRoot.path}/packages/$package/api.txt');
        expect(
          golden.existsSync() && golden.readAsStringSync().trim().isNotEmpty,
          isTrue,
          reason: '$package has no reviewed public API golden',
        );
      }
    });

    test('the app-facing package endorses every implementation', () {
      final text = _read(_memberPubspec('zuraffa_file_picker'), 'app pubspec');
      for (final (os, package) in [
        ('android', 'zuraffa_file_picker_android'),
        ('ios', 'zuraffa_file_picker_ios'),
        ('macos', 'zuraffa_file_picker_macos'),
      ]) {
        expect(
          text,
          contains('$os:\n        default_package: $package'),
          reason: '$os must endorse $package',
        );
      }
    });

    test('the example is in lockstep with the family', () {
      final version = _versionOf('zuraffa_file_picker');
      final example = _read(
        File(
          '${_repoRoot.path}/packages/zuraffa_file_picker/example/pubspec.yaml',
        ),
        'example pubspec',
      );
      expect(
        RegExp(
          r'^version:\s*(\S+)',
          multiLine: true,
        ).firstMatch(example)!.group(1),
        version,
      );
    });

    test('the ZfaModule.stop() disposes the platform contract', () {
      final module = _read(
        File(
          '${_repoRoot.path}/packages/zuraffa_file_picker/lib/src/file_picker_module.dart',
        ),
        'FilePickerModule',
      );
      expect(module, contains('Future<void> stop()'));
      final stop = module.substring(module.indexOf('Future<void> stop()'));
      expect(
        stop,
        contains('resetForTesting'),
        reason: 'stop() must release the platform port through its registry',
      );
    });

    test('launch CI is the pinned federated + mutation caller', () {
      final ci = _read(
        File('${_repoRoot.path}/.github/workflows/ci.yml'),
        'CI workflow',
      );
      expect(
        ci,
        matches(
          RegExp(
            r'arrrrny/zuraffa_ci/\.github/workflows/'
            r'reusable-federated-plugin\.yml@[0-9a-f]{40}',
          ),
        ),
      );
      expect(ci, contains('contents: read'));
      expect(ci, contains('zfa proof check'));
      expect(ci, contains('zfa tdd verify --branch'));
      expect(ci, contains('tool/api_summary.dart --check'));
      // Mutation is one daily full-scope sharded sweep (mutation.yml), off
      // the pull-request path; ci.yml carries no mutation job.
      expect(ci, isNot(contains('reusable-mutation')));

      final mutation = _read(
        File('${_repoRoot.path}/.github/workflows/mutation.yml'),
        'mutation workflow',
      );
      expect(
        mutation,
        matches(
          RegExp(
            r'arrrrny/zuraffa_mutation_gate/\.github/workflows/'
            r'reusable-mutation\.yml@[0-9a-f]{40}',
          ),
        ),
      );
      expect(mutation, contains('mode: sharded'));
      // The curated launch scope, not --auto-scope: the auto manifest of a
      // federated workspace carries ONE root test command, and the root
      // suite does not run its members' tests (every member mutant would
      // survive; the root has no test/ directory at all).
      expect(mutation, contains('auto-scope: false'));
      expect(mutation, contains('min-kill-rate: 100'));
      expect(mutation, contains('concurrency:'));
      expect(
        File('${_repoRoot.path}/mutation-scope.xml').readAsStringSync(),
        contains('picker_source_router.dart'),
        reason: 'the curated scope names the launch mutation target',
      );
    });

    test('the OS packages share one MethodChannel client', () {
      final shared = File(
        '${_repoRoot.path}/packages/zuraffa_file_picker_method_channel/'
        'lib/src/method_channel_zuraffa_file_picker.dart',
      );
      expect(
        shared.existsSync(),
        isTrue,
        reason: 'the shared channel client is the single protocol source',
      );
      for (final os in ['android', 'ios', 'macos']) {
        expect(
          File(
            '${_repoRoot.path}/packages/zuraffa_file_picker_$os/'
            'lib/src/method_channel_zuraffa_file_picker.dart',
          ).existsSync(),
          isFalse,
          reason: '$os must not fork its own channel client',
        );
      }
    });

    test('the local gate script exists', () {
      expect(
        File('${_repoRoot.path}/scripts/local_ci.sh').existsSync(),
        isTrue,
      );
    });
  });
}
