import 'dart:convert';
import 'dart:io';

import 'package:fl_clash/common/constant.dart';
import 'package:fl_clash/common/protocol.dart';
import 'package:fl_clash/neko/brand.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';

/// MITM's texts: shown only with `rsFeature`, off in the dev line we build.
const _rsLineOnly = {
  'mitmEnableTip',
  'regenerateCertificateTip',
  'mitmInstallSystemCaTip',
  'mitmOldSystemCertificateLeftTip',
  'mitmRemoveSystemCertificateTip',
  'mitmDecryptHostTip',
  'mitmNetworkRisk',
  'mitmClientSourceRisk',
  'mitmSkipDeviceRule',
  'mitmSkipManagedCa',
  'mitmSkipAppOnly',
  'mitmSkipReflect',
};

List<String> _textsNamingFlClash() {
  final file = File('arb/intl_en.arb');
  final texts = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  return [
    for (final MapEntry(:key, :value) in texts.entries)
      if (value is String && value.contains('FlClash')) key,
  ];
}

Iterable<File> _appSources() sync* {
  for (final entity in Directory('lib').listSync(recursive: true)) {
    if (entity is! File || !entity.path.endsWith('.dart')) continue;
    if (!entity.path.contains('/l10n/')) yield entity;
  }
}

void main() {
  test('the app carries the fork name and repository', () {
    expect(appName, 'NekoVPN');
    expect(repository, 'Annoyt/vpnautodeploy_client');
  });

  test('links use our scheme and leave the rest to FlClash', () {
    expect(protocolSchemes, contains(nekoScheme));
    expect(protocolSchemes, isNot(contains('flclash')));
    final registered = [
      for (final match in RegExp(
        r'protocol\.register\w+\(([^;]*)\)\)',
      ).allMatches(File('lib/common/window.dart').readAsStringSync()))
        match.group(1),
    ];
    expect(registered, ['const [nekoScheme]', 'const [nekoScheme]']);
  });

  test('fork texts follow the locale and say what was changed', () {
    final ru = Intl.withLocale('ru', () => nekoDescription);
    final en = Intl.withLocale('en', () => nekoDescription);
    expect(ru, contains('Изменённая версия FlClash'));
    expect(en, contains('A modified version of FlClash'));
    expect(ru, contains(nekoModifiedOn));
    expect(en, contains(nekoModifiedOn));
  });

  test('the privacy text: no analytics, a local QR decoder', () {
    final ru = Intl.withLocale('ru', () => nekoPrivacyContent);
    final en = Intl.withLocale('en', () => nekoPrivacyContent);
    expect(ru, contains('не содержит сервисов статистики и отчётов о сбоях'));
    expect(en, contains('includes no analytics or crash reporting service'));
    for (final text in [ru, en]) {
      expect(text, contains('zxing-cpp'));
      expect(text, isNot(contains('ML Kit')));
    }
  });

  test('the service rule reads the same in both languages', () {
    expect(Intl.withLocale('ru', () => nekoSetByService), 'Задано сервисом');
    expect(Intl.withLocale('en', () => nekoSetByService), 'Set by the service');
    expect(
      Intl.withLocale('ru', () => nekoPinnedAppsCount(12)),
      'Приложений сервиса всегда без VPN: 12',
    );
    expect(
      Intl.withLocale('en', () => nekoPinnedAppsCount(1)),
      'Service apps always without VPN: 1',
    );
  });

  test('upstream texts about the app name NekoVPN', () {
    expect(nekoBranded('Send a link to FlClash'), 'Send a link to NekoVPN');
    expect(nekoBranded('Ссылка в FlClash'), 'Ссылка в NekoVPN');
    expect(
      nekoBranded('Windows blocked FlClashCore.exe; start FlClash again.'),
      'Windows blocked FlClashCore.exe; start NekoVPN again.',
    );
  });

  test('the app shows no upstream text naming FlClash as is', () {
    final keys = [
      for (final key in _textsNamingFlClash())
        if (!_rsLineOnly.contains(key)) key,
    ];
    expect(keys, contains('updateRestartTip'));
    final uses = RegExp('[\\w.]+\\.(${keys.join('|')})\\b');
    final branded = <String>{};
    final unbranded = <String>[];
    for (final file in _appSources()) {
      final source = file.readAsStringSync();
      for (final use in uses.allMatches(source)) {
        final call = source.lastIndexOf('nekoBranded(', use.start);
        final inside =
            call >= 0 && !source.substring(call, use.start).contains(';');
        if (inside) {
          branded.add(use.group(1)!);
        } else {
          unbranded.add('${file.path}: ${use.group(0)}');
        }
      }
    }
    expect(unbranded, isEmpty);
    // Ours stands in for the terms' first paragraph (nekoDisclaimerDesc).
    expect(branded, {...keys}..remove('disclaimerDesc'));
  });
}
