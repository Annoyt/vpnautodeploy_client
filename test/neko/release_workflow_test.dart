import 'dart:io';

import 'package:fl_clash/common/release_asset.dart';
import 'package:fl_clash/neko/update_assets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

/// Upstream's release build as neko-release.yaml was last compared with it.
/// A step added, removed or renamed upstream fails here: compare the two
/// workflows, carry over what the Android build needs, then update the list.
const _upstreamBuildSteps = [
  'Setup rust',
  'Checkout',
  "Apply the tag's version",
  'Setup Android Signing',
  'Setup Go',
  'Setup Gradle',
  'Enable git long paths (Windows)',
  'Setup Flutter',
  'Setup Xcode',
  'Setup NDK',
  'Get Flutter Dependency',
  'Disable Impeller on Intel macOS',
  'Fetch CA certificates',
  'Setup',
  'Upload',
];

/// What neko-release.yaml reads from build.yaml instead of pinning it.
const _toolchain = ['FLUTTER_VERSION', 'GO_VERSION', 'NDK_VERSION'];

YamlMap _workflow(String name) {
  final file = File('.github/workflows/$name');
  return loadYaml(file.readAsStringSync()) as YamlMap;
}

List<YamlMap> _steps(YamlMap workflow, String job) {
  final jobs = workflow['jobs'] as YamlMap;
  final steps = (jobs[job] as YamlMap)['steps'] as YamlList;
  return steps.cast<YamlMap>().toList();
}

YamlMap _step(List<YamlMap> steps, String name) {
  return steps.firstWhere((step) => step['name'] == name);
}

/// Runs tool/neko/upstream_base.sh in a copy of the repository root that
/// has only a pubspec, with a `gh` that answers [tag] for upstream's latest
/// release, or fails when [tag] is null.
Future<ProcessResult> _upstreamBase(String version, String? tag) async {
  final root = await Directory.systemTemp.createTemp('neko_upstream');
  addTearDown(() => root.delete(recursive: true));
  final pubspec = File('${root.path}/pubspec.yaml');
  pubspec.writeAsStringSync('name: fl_clash\nversion: $version\n');
  final bin = Directory('${root.path}/bin')..createSync();
  final gh = File('${bin.path}/gh');
  gh.writeAsStringSync(
    '#!/usr/bin/env bash\n'
    '[ "\$*" = "api repos/chen08209/FlClash/releases/latest '
    '--jq .tag_name" ] || exit 9\n'
    '${tag == null ? 'exit 1' : 'echo $tag'}\n',
  );
  await Process.run('chmod', ['+x', gh.path]);
  final script = File('tool/neko/upstream_base.sh').absolute.path;
  return Process.run(
    'bash',
    [script],
    workingDirectory: root.path,
    environment: {'PATH': '${bin.path}:${Platform.environment['PATH']}'},
  );
}

/// Runs neko-release.yaml's Build step in a repository with one commit of
/// [version], made on 1 December 2026, with a `dart` that only writes down
/// its arguments. Returns them.
Future<List<String>> _buildArguments(
  String script, {
  required String refType,
  String version = '0.9.4-neko.1+2026112102',
}) async {
  final root = await Directory.systemTemp.createTemp('neko_build');
  addTearDown(() => root.delete(recursive: true));
  File(
    '${root.path}/pubspec.yaml',
  ).writeAsStringSync('name: fl_clash\nversion: $version\n');
  final bin = Directory('${root.path}/.bin')..createSync();
  final dart = File('${bin.path}/dart');
  dart.writeAsStringSync(
    '#!/usr/bin/env bash\nprintf "%s\\n" "\$@" > "\$NEKO_ARGS"\n',
  );
  await Process.run('chmod', ['+x', dart.path]);
  final env = {
    'PATH': '${bin.path}:${Platform.environment['PATH']}',
    'GIT_AUTHOR_NAME': 'test',
    'GIT_AUTHOR_EMAIL': 'test@example.invalid',
    'GIT_COMMITTER_NAME': 'test',
    'GIT_COMMITTER_EMAIL': 'test@example.invalid',
    'GIT_AUTHOR_DATE': '2026-12-01T19:05:49Z',
    'GIT_COMMITTER_DATE': '2026-12-01T19:05:49Z',
  };
  for (final args in [
    ['init', '-q'],
    ['add', 'pubspec.yaml'],
    ['commit', '-q', '-m', 'version'],
  ]) {
    final git = await Process.run(
      'git',
      args,
      workingDirectory: root.path,
      environment: env,
    );
    expect(git.exitCode, 0, reason: '${git.stderr}');
  }
  final recorded = File('${root.path}/args');
  final run = await Process.run(
    'bash',
    ['-e', '-c', script],
    workingDirectory: root.path,
    environment: {
      ...env,
      'GITHUB_REF_TYPE': refType,
      'NEKO_ARGS': recorded.path,
    },
  );
  expect(run.exitCode, 0, reason: '${run.stderr}');
  return recorded.readAsLinesSync();
}

String _apkName(String version) => releaseAssetName(
  version: version,
  os: ReleaseOs.android,
  arch: ReleaseArch.arm64,
  extension: 'apk',
);

void main() {
  final upstream = _workflow('build.yaml');
  final ours = _workflow('neko-release.yaml');
  final upstreamSteps = _steps(upstream, 'build');
  final ourSteps = _steps(ours, 'android');
  final windowsSteps = _steps(ours, 'windows');
  final releaseSteps = _steps(ours, 'release');
  final ourNames = [for (final step in ourSteps) step['name']];

  test('upstream release build is the one ours was compared with', () {
    final names = [for (final step in upstreamSteps) step['name']];
    expect(names, _upstreamBuildSteps);
  });

  test('the toolchain neko-release.yaml reads is in build.yaml', () {
    final env = upstream['env'] as YamlMap;
    for (final key in _toolchain) {
      expect(env[key], isA<String>(), reason: key);
    }
    final ca = _step(upstreamSteps, 'Fetch CA certificates')['env'] as YamlMap;
    expect(ca['CA_BUNDLE'], matches(RegExp(r'^cacert-[\d-]+\.pem$')));
    expect(ca['CA_BUNDLE_SHA256'], matches(RegExp(r'^[0-9a-f]{64}$')));
  });

  test('neko-release.yaml pins no toolchain of its own', () {
    final env = ours['env'] as YamlMap;
    for (final key in [..._toolchain, 'CA_BUNDLE', 'CA_BUNDLE_SHA256']) {
      expect(env.containsKey(key), isFalse, reason: key);
    }
    final read = _step(ourSteps, "Toolchain from upstream's build.yaml");
    for (final key in [..._toolchain, 'CA_BUNDLE', 'CA_BUNDLE_SHA256']) {
      expect(read['run'], contains('pin $key '), reason: key);
    }
  });

  test('the core gets the CA bundle exactly as upstream fetches it', () {
    final theirs = _step(upstreamSteps, 'Fetch CA certificates');
    final mine = _step(ourSteps, 'Fetch CA certificates');
    expect(mine['run'], theirs['run']);
    final fetch = ourNames.indexOf('Fetch CA certificates');
    expect(fetch, lessThan(ourNames.indexOf('Build')));
  });

  test('a build checks its upstream base before anything else', () {
    final check = ourNames.indexOf('Based on the latest upstream release');
    expect(check, isNonNegative);
    expect(check, lessThan(ourNames.indexOf('Setup signing')));
  });

  test('the release notes run without the workspace build hooks', () {
    final notes = _step(releaseSteps, 'Release notes')['run'] as String;
    expect(notes, contains('dart tool/neko/release_notes.dart '));
    expect(
      notes,
      isNot(contains('dart run ')),
      reason: 'dart run builds every hook, and rust_api needs glib',
    );
  });

  group('the Windows build', () {
    final names = [for (final step in windowsSteps) step['name']];

    test('reads its toolchain and CA bundle as the Android one does', () {
      final read = _step(
        _steps(ours, 'toolchain'),
        "Toolchain from upstream's build.yaml",
      );
      final job = (ours['jobs'] as YamlMap)['windows'] as YamlMap;
      expect(job['needs'], 'toolchain');
      for (final key in [
        'FLUTTER_VERSION',
        'GO_VERSION',
        'CA_BUNDLE',
        'CA_BUNDLE_SHA256',
      ]) {
        expect(read['run'], contains('pin $key '), reason: key);
        expect(
          (job['env'] as YamlMap)[key],
          contains('needs.toolchain.outputs.'),
          reason: key,
        );
      }
      expect(
        _step(windowsSteps, 'Fetch CA certificates')['run'],
        _step(upstreamSteps, 'Fetch CA certificates')['run'],
      );
    });

    test('is used the way a person uses it, or the job fails', () {
      const step = 'Install, use and remove it';
      expect(names.indexOf(step), greaterThan(names.indexOf('Build')));
      final script = File('tool/neko/windows_smoke.ps1');
      expect(_step(windowsSteps, step)['run'], script.path);
      expect(_step(windowsSteps, step)['continue-on-error'], isNull);
      expect(_step(windowsSteps, step)['if'], isNull);
      expect(script.readAsStringSync(), contains('windows_smoke_exit.py'));
      expect(File('tool/neko/windows_smoke_exit.py').existsSync(), isTrue);
    });

    test("carries the name the app's update asks for", () {
      expect(
        _step(windowsSteps, 'Collect the installer')['run'],
        contains(r'release/NekoVPN-$version-windows-x64-setup.exe'),
      );
      const tag = 'v0.9.5-neko.3';
      expect(
        nekoUpdateAssetName(tag, ReleaseOs.windows, ReleaseArch.amd64),
        'NekoVPN-0.9.5-neko.3-windows-x64-setup.exe',
      );
    });
  });

  test("every test of the core's fork code runs on Windows", () {
    const step = "The core's fork code on Windows";
    final command = _step(windowsSteps, step)['run'] as String;
    final run = RegExp("-run '([^']+)'").firstMatch(command)!;
    final chosen = RegExp(run.group(1)!);
    final names = [
      for (final file in Directory('core').listSync().whereType<File>())
        if (RegExp(r'/neko_\w+_test\.go$').hasMatch(file.path))
          for (final test in RegExp(
            r'^func (Test\w+)\(',
            multiLine: true,
          ).allMatches(file.readAsStringSync()))
            test.group(1)!,
    ];
    expect(names.length, greaterThan(20));
    expect(names.where((name) => !chosen.hasMatch(name)), isEmpty);
  });

  test('a job that resolves packages checks out the ones we carry', () {
    final pubspec =
        loadYaml(File('pubspec.yaml').readAsStringSync()) as YamlMap;
    final modules = File('.gitmodules').readAsStringSync();
    final theme = (pubspec['dependencies'] as YamlMap)['prism_ui'] as YamlMap;
    expect(modules, contains('path = ${theme['path']}\n'));
    var resolving = 0;
    for (final file in Directory('.github/workflows').listSync()) {
      final name = file.uri.pathSegments.last;
      if (!name.startsWith('neko-')) continue;
      final jobs = _workflow(name)['jobs'] as YamlMap;
      for (final job in jobs.keys.cast<String>()) {
        final steps = _steps(_workflow(name), job);
        if (!steps.any(
          (step) => '${step['run']}'.contains('flutter pub get'),
        )) {
          continue;
        }
        resolving++;
        final checkout = steps.firstWhere(
          (step) => '${step['uses']}'.startsWith('actions/checkout@'),
        );
        expect(
          (checkout['with'] as YamlMap?)?['submodules'],
          'recursive',
          reason: '$name, $job',
        );
      }
    }
    expect(resolving, 3);
  });

  test('a release needs both builds and holds all their files', () {
    final job = (ours['jobs'] as YamlMap)['release'] as YamlMap;
    expect(job['needs'], ['toolchain', 'android', 'windows']);
    expect(job['if'], "startsWith(github.ref, 'refs/tags/')");
    final names = [for (final step in releaseSteps) step['name']];
    expect(
      names.indexOf('Checksums'),
      greaterThan(names.indexOf('Collect the files')),
    );
    expect(names.last, 'Draft release');
  });

  test('Windows goes out as an installer only', () {
    final build = _step(windowsSteps, 'Build')['run'] as String;
    expect(build, contains('tool/package.dart windows --targets exe '));
    expect(_step(releaseSteps, 'Checksums')['run'], contains('-eq 4 ]'));
    final text = File('.github/workflows/neko-release.yaml').readAsStringSync();
    expect(text, isNot(contains('portable')));
  });

  group('a run by hand off a tag', () {
    final build = _step(ourSteps, 'Build')['run'] as String;

    test("upstream's nightly name is no version after our -neko.N", () {
      final nightly = nightlyReleaseVersion(
        ReleaseLine.dev,
        '0.9.4-neko.1',
        DateTime.utc(2026, 12, 1),
        '1280647e',
      );
      expect(() => _apkName(nightly), throwsArgumentError);
    });

    test('is named so that its APKs get a name', () async {
      final args = await _buildArguments(build, refType: 'branch');
      expect(args.take(3), ['tool/package.dart', 'android', '-v']);
      expect(args, hasLength(5));
      expect(args[3], '--tag');
      expect(
        args[4],
        matches(RegExp(r'^v0\.9\.4-neko\.1\.nightly\.20261201\.[0-9a-f]{7}$')),
      );
      final name = _apkName(releaseVersionOfTag(args[4]));
      expect(name, startsWith('FlClash-0.9.4-neko.1.nightly.20261201.'));
    });

    test('a tag run is left to package.dart, named after its tag', () async {
      final args = await _buildArguments(build, refType: 'tag');
      expect(args, ['tool/package.dart', 'android', '-v']);
    });
  });

  group('upstream_base.sh', () {
    test('our base is upstream latest release', () async {
      final result = await _upstreamBase('0.9.2-neko.1+1', 'v0.9.2');
      expect(result.exitCode, 0);
      expect('${result.stdout}'.trim(), '0.9.2 0.9.2');
    });

    test('an older upstream release is no reason to stop', () async {
      final result = await _upstreamBase('0.9.2-neko.3+1', 'v0.9.1');
      expect(result.exitCode, 0);
    });

    test('a newer upstream release, compared part by part', () async {
      expect((await _upstreamBase('0.9.2-neko.1+1', 'v0.9.3')).exitCode, 10);
      expect((await _upstreamBase('0.9.2-neko.1+1', 'v0.9.10')).exitCode, 10);
      expect((await _upstreamBase('0.9.2-neko.1+1', 'v1.0.0')).exitCode, 10);
    });

    test('no answer, or no fork version, is not "current"', () async {
      final noAnswer = await _upstreamBase('0.9.2-neko.1+1', null);
      expect(noAnswer.exitCode, isNot(anyOf(0, 10)));
      final noFork = await _upstreamBase('0.9.2+1', 'v0.9.2');
      expect(noFork.exitCode, isNot(anyOf(0, 10)));
    });
  });
}
