import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/neko/src/site.dart';

Map<String, Object?> _asset(String tag, String abi, {int size = 57671680}) => {
  'name': 'NekoVPN-${tag.substring(1)}-android-$abi.apk',
  'size': size,
  'browser_download_url': 'https://github.example/$tag/$abi.apk',
};

Map<String, Object?> _release(
  String tag, {
  bool draft = false,
  List<String> abis = nekoSiteAbis,
  bool windows = false,
}) => {
  'tag_name': tag,
  'draft': draft,
  'prerelease': true,
  'assets': [
    for (final abi in abis) _asset(tag, abi),
    if (windows) ...[
      {
        'name': 'NekoVPN-${tag.substring(1)}-windows-arm64-setup.exe',
        'size': 52428800,
        'browser_download_url': 'https://github.example/$tag/arm64.exe',
      },
      {
        'name': 'NekoVPN-${tag.substring(1)}-windows-x64-setup.exe',
        'size': 41943040,
        'browser_download_url': 'https://github.example/$tag/setup.exe',
      },
    ],
    {'name': 'SHA256SUMS', 'browser_download_url': 'x'},
  ],
};

final _releases = [
  _release('v0.9.2-neko.5', draft: true),
  _release('v1.0.0'),
  _release('v0.9.2-neko.4'),
  _release('v0.9.2-neko.3'),
];

void main() {
  group('the newest release', () {
    test('published, ours, with the common APK', () {
      final release = nekoSiteLatest(_releases)!;
      expect(release.tag, 'v0.9.2-neko.4');
      expect(
        release.apks['arm64-v8a']?.url,
        'https://github.example/v0.9.2-neko.4/arm64-v8a.apk',
      );
      expect(release.apks.keys, containsAll(nekoSiteAbis));
    });

    test('a release without the common APK is skipped', () {
      final release = nekoSiteLatest([
        _release('v0.9.2-neko.6', abis: ['x86_64']),
        _release('v0.9.2-neko.4'),
      ]);
      expect(release?.tag, 'v0.9.2-neko.4');
    });

    test('the Windows installer for x64, not another one beside it', () {
      expect(nekoSiteLatest(_releases)?.windows, isNull);
      final release = nekoSiteLatest([
        _release('v0.9.5-neko.3', windows: true),
        ..._releases,
      ])!;
      expect(release.windows, (
        tag: 'v0.9.5-neko.3',
        url: 'https://github.example/v0.9.5-neko.3/setup.exe',
        size: 41943040,
      ));
    });

    test('a phone-only release keeps the older installer', () {
      final release = nekoSiteLatest([
        _release('v0.9.5-neko.4'),
        _release('v0.9.5-neko.3', windows: true),
      ])!;
      expect(release.tag, 'v0.9.5-neko.4');
      expect(release.windows?.tag, 'v0.9.5-neko.3');
    });

    test('junk assets are passed over', () {
      final release = nekoSiteLatest([
        {
          'tag_name': 'v0.9.2-neko.4',
          'assets': [
            'junk',
            <String, Object?>{'name': null, 'browser_download_url': 'x'},
            _asset('v0.9.2-neko.4', 'arm64-v8a'),
          ],
        },
      ]);
      expect(release?.apks.keys, ['arm64-v8a']);
    });

    test('nothing usable is no release', () {
      for (final releases in <Object?>[
        null,
        'x',
        <Object>[],
        [_release('v0.9.2-neko.5', draft: true)],
        [
          'junk',
          <String, Object?>{'tag_name': null},
        ],
      ]) {
        expect(nekoSiteLatest(releases), isNull, reason: '$releases');
      }
    });
  });

  group('the page', () {
    test('every platform with its apps, the newest APK first', () {
      final page = nekoSitePage(nekoSiteLatest(_releases));
      expect(page, contains('<details id="android" open>'));
      expect(page, contains('<details id="ios">'));
      expect(page, contains('<details id="desktop">'));
      expect(
        page,
        contains('href="https://github.example/v0.9.2-neko.4/arm64-v8a.apk"'),
      );
      expect(page, contains('Версия 0.9.2-neko.4 · 55 МБ'));
      for (final abi in nekoSiteAbis.skip(1)) {
        expect(page, contains('https://github.example/v0.9.2-neko.4/$abi.apk'));
      }
      expect(page, contains('Демо в NekoVPN — 10 ГБ в месяц'));
      for (final link in [
        'https://chen08209.github.io/FlClash/#download',
        'https://apps.apple.com/ru/app/clash-mi/id6744321968',
        nekoSiteBot,
        nekoSiteSource,
      ]) {
        expect(page, contains(link));
      }
      expect(page, contains(nekoSiteScript));
      // Clash apps only, as on the bot's page.
      expect(page, isNot(contains('hiddify')));
      expect(page, isNot(contains('karing')));
      // No release has the installer: the computer keeps FlClash alone.
      expect(page, contains('Рекомендуем для компьютера'));
    });

    test('NekoVPN leads on a computer once a release has the installer', () {
      final page = nekoSitePage(
        nekoSiteLatest([
          _release('v0.9.5-neko.3', windows: true),
          ..._releases,
        ]),
      );
      final desktop = page.split('<details id="desktop">').last;
      expect(
        desktop,
        contains('href="https://github.example/v0.9.5-neko.3/setup.exe"'),
      );
      expect(desktop, contains('Версия 0.9.5-neko.3 · 40 МБ'));
      expect(desktop, contains('«Подробнее» → «Выполнить в любом случае»'));
      expect(
        desktop.indexOf('<h3>NekoVPN'),
        lessThan(desktop.indexOf('<h3>FlClash')),
      );
      expect(desktop, contains('Для macOS и Linux'));
      expect(desktop, isNot(contains('Рекомендуем для компьютера')));
    });

    test('without a release, the release list', () {
      final page = nekoSitePage(null);
      expect(page, contains('href="$nekoSiteReleases"'));
      expect(page, isNot(contains('Версия')));
    });

    test('links are escaped for a double-quoted attribute, slashes kept', () {
      final page = nekoSitePage((
        tag: 'v0.9.2-neko.4',
        apks: {'arm64-v8a': (url: 'https://x/a.apk?a=1&b=<2>"', size: 1)},
        windows: null,
      ));
      expect(
        page,
        contains('href="https://x/a.apk?a=1&amp;b=&lt;2&gt;&quot;"'),
      );
      expect(page, isNot(contains('&#47;')));
    });
  });

  test('the command writes index.html from GitHub\'s JSON', () async {
    final dir = await Directory.systemTemp.createTemp('neko_site');
    addTearDown(() => dir.delete(recursive: true));
    final json = File('${dir.path}/releases.json')
      ..writeAsStringSync(jsonEncode(_releases));
    final result = await Process.run('dart', [
      'tool/neko/site.dart',
      json.path,
      '${dir.path}/out',
    ]);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    final page = File('${dir.path}/out/index.html').readAsStringSync();
    expect(page, contains('v0.9.2-neko.4/arm64-v8a.apk'));
  });
}
