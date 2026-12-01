import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

/// Steps that publish: a GitHub release, a Pages site, a push to another
/// repository, a post to upstream's Telegram channel. Upstream's workflows
/// run in this repository too; only their repository gate keeps a merge
/// from publishing FlClash builds and tags next to ours.
final _publishes = RegExp(
  'action-gh-release|deploy-pages|push-to-another-repository|'
  'release_telegram',
);

const _gate = "github.repository == 'chen08209/FlClash'";

/// Only a push to main runs these: no branch's CI here tries them first.
final _onMain = RegExp(r"github\.ref(_name)? == '(refs/heads/)?main'");

String _fileName(File file) => file.uri.pathSegments.last;

List<File> _upstreamWorkflows() {
  final all = Directory('.github/workflows').listSync().whereType<File>();
  return all.where((file) => !_fileName(file).startsWith('neko-')).toList();
}

List<String> _needs(Object? needs) {
  if (needs is String) return [needs];
  if (needs is YamlList) return needs.cast<String>().toList();
  return [];
}

/// Held back: its own `if` carries the gate, or it needs a job that does.
bool _gated(YamlMap jobs, String name) {
  final job = jobs[name] as YamlMap;
  if ('${job['if'] ?? ''}'.contains(_gate)) return true;
  return _needs(job['needs']).any((need) => _gated(jobs, need));
}

bool _writesIssues(YamlMap doc, YamlMap job) {
  bool writes(Object? permissions) =>
      permissions == 'write-all' ||
      (permissions is YamlMap && permissions['issues'] == 'write');
  return writes(doc['permissions']) || writes(job['permissions']);
}

List<YamlMap> _steps(YamlMap job) {
  final steps = job['steps'];
  return steps is YamlList ? steps.whereType<YamlMap>().toList() : const [];
}

bool _publishing(YamlMap job) {
  return _steps(job).any(
    (step) => _publishes.hasMatch('${step['uses'] ?? ''} ${step['run'] ?? ''}'),
  );
}

Iterable<YamlMap> _mainOnly(YamlMap job) {
  return [
    job,
    ..._steps(job),
  ].where((part) => _onMain.hasMatch('${part['if'] ?? ''}'));
}

bool _heldBack(YamlMap jobs, String job, YamlMap part) {
  return '${part['if'] ?? ''}'.contains(_gate) || _gated(jobs, job);
}

YamlMap _jobs(String source) {
  final doc = loadYaml(source) as YamlMap;
  return doc['jobs'] as YamlMap;
}

const _sample = '''
jobs:
  build:
    if: github.repository == 'chen08209/FlClash'
    runs-on: ubuntu-latest
    steps:
      - run: echo build
  upload:
    needs: [build]
    runs-on: ubuntu-latest
    steps:
      - uses: softprops/action-gh-release@v2
  rogue:
    runs-on: ubuntu-latest
    steps:
      - uses: softprops/action-gh-release@v2
  verify:
    runs-on: ubuntu-latest
    steps:
      - if: github.repository == 'chen08209/FlClash' && github.ref == 'refs/heads/main'
        run: dart run tool/changelog.dart verify
      - if: github.ref == 'refs/heads/main' || startsWith(github.ref, 'refs/tags/')
        run: dart run tool/changelog.dart verify
      - if: "!startsWith(github.ref, 'refs/tags/v')"
        run: dart run tool/test.dart
''';

void main() {
  test('the check tells a gated publisher from an ungated one', () {
    final jobs = _jobs(_sample);
    expect(_publishing(jobs['upload'] as YamlMap), isTrue);
    expect(_gated(jobs, 'upload'), isTrue);
    expect(_gated(jobs, 'rogue'), isFalse);
  });

  test('the check finds what only main runs and tells it held back', () {
    final jobs = _jobs(_sample);
    final parts = _mainOnly(jobs['verify'] as YamlMap).toList();
    expect(parts, hasLength(2));
    expect(_heldBack(jobs, 'verify', parts.first), isTrue);
    expect(_heldBack(jobs, 'verify', parts.last), isFalse);
  });

  test('upstream workflows are there to check', () {
    final names = _upstreamWorkflows().map(_fileName);
    expect(names, containsAll(['build.yaml', 'pages.yaml']));
  });

  for (final file in _upstreamWorkflows()) {
    final name = _fileName(file);
    test('$name touches issues only in chen08209/FlClash', () {
      final doc = loadYaml(file.readAsStringSync()) as YamlMap;
      final jobs = doc['jobs'] as YamlMap;
      for (final job in jobs.keys.cast<String>()) {
        if (!_writesIssues(doc, jobs[job] as YamlMap)) continue;
        expect(_gated(jobs, job), isTrue, reason: '$name: job $job');
      }
    });

    test('$name publishes only from chen08209/FlClash', () {
      final jobs = _jobs(file.readAsStringSync());
      for (final job in jobs.keys.cast<String>()) {
        if (!_publishing(jobs[job] as YamlMap)) continue;
        expect(_gated(jobs, job), isTrue, reason: '$name: job $job');
      }
    });

    test('$name leaves what only main runs to chen08209/FlClash', () {
      final jobs = _jobs(file.readAsStringSync());
      for (final job in jobs.keys.cast<String>()) {
        for (final part in _mainOnly(jobs[job] as YamlMap)) {
          final what = '${part['name'] ?? part['run'] ?? 'the job'}';
          expect(
            _heldBack(jobs, job, part),
            isTrue,
            reason: '$name: $job, $what',
          );
        }
      }
    });
  }
}
