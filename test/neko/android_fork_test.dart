import 'dart:io';

import 'package:fl_clash/neko/netstat.dart';
import 'package:flutter_test/flutter_test.dart';

String _read(String path) => File(path).readAsStringSync();

Iterable<File> _sources(String dir, List<String> extensions) {
  final files = Directory(dir).listSync(recursive: true).whereType<File>();
  return files.where((file) => extensions.any(file.path.endsWith));
}

/// Plugin ids, catalog entries and tasks, not prose: a comment may still
/// mention Crashlytics without wiring anything in.
final _firebase = RegExp(
  r'com\.google\.(gms|firebase)|libs\.firebase|google-services|'
  r'uploadCrashlytics|CrashlyticsExtension',
);

void main() {
  test('the Android app has its own package id', () {
    expect(
      _read('android/app/build.gradle.kts'),
      contains('applicationId = "com.nekovpn.client"'),
    );
  });

  test('no Firebase in any Android build script', () {
    expect(File('android/app/google-services.json').existsSync(), isFalse);
    for (final file in _sources('android', ['.gradle.kts', '.gradle'])) {
      expect(_firebase.hasMatch(_read(file.path)), isFalse, reason: file.path);
    }
  });

  test('the QR scanner decodes with zxing-cpp, not ML Kit', () {
    expect(_read('pubspec.yaml'), contains('path: third_party/mobile_scanner'));
    const plugin = 'third_party/mobile_scanner/android';
    expect(
      _read('$plugin/build.gradle.kts'),
      contains('io.github.zxing-cpp:android:'),
    );
    for (final file in _sources(plugin, ['.kt', '.kts', '.pro', '.xml'])) {
      expect(_read(file.path), isNot(contains('mlkit')), reason: file.path);
    }
  });

  test('no Firebase in Kotlin or Java code', () {
    for (final file in _sources('android', ['.kt', '.java'])) {
      expect(
        _read(file.path),
        isNot(contains('com.google.firebase')),
        reason: file.path,
      );
    }
  });

  test('the manifest claims nekovpn:// and leaves flclash:// alone', () {
    final manifest = _read('android/app/src/main/AndroidManifest.xml');
    expect(manifest, contains('android:scheme="nekovpn"'));
    expect(manifest, isNot(contains('android:scheme="flclash"')));
  });

  test('network diagnostics: location while in use, never always', () {
    final app = _read('android/app/src/main/AndroidManifest.xml');
    final service = _read('android/service/src/main/AndroidManifest.xml');
    const plugins = 'android/app/src/main/kotlin/com/follow/clash/plugins';
    final plugin = _read('$plugins/NekoNetstatPlugin.kt');
    expect(app, contains('android.permission.ACCESS_FINE_LOCATION'));
    expect(app, contains('android.permission.ACCESS_COARSE_LOCATION'));
    expect(service, contains('FOREGROUND_SERVICE_LOCATION'));
    expect(service, contains('foregroundServiceType="specialUse|location"'));
    for (final source in [app, service, plugin]) {
      expect(source, isNot(contains('ACCESS_BACKGROUND_LOCATION')));
    }
  });

  test('network diagnostics: the channel and the switch file match', () {
    const service = 'android/service/src/main/java/com/follow/clash/service';
    const plugins = 'android/app/src/main/kotlin/com/follow/clash/plugins';
    expect(_read('$plugins/NekoNetstatPlugin.kt'), contains('/neko_netstat"'));
    expect(
      _read('$service/modules/NekoForeground.kt'),
      contains('"$nekoNetstatCellFile"'),
    );
  });

  test('the phone close hint: both sides use the same names', () {
    const plugins = 'android/app/src/main/kotlin/com/follow/clash/plugins';
    final plugin = _read('$plugins/NekoPhoneClosePlugin.kt');
    final dart = _read('lib/neko/phone_close.dart');
    for (final name in [
      '/neko_phone_close',
      'exits',
      'openAutostart',
      'openLock',
      'timestamp',
      'importance',
      'description',
    ]) {
      expect(plugin, contains('$name"'));
      expect(dart, contains("$name'"));
    }
    expect(
      _read('android/app/src/main/kotlin/com/follow/clash/MainActivity.kt'),
      contains('plugins.add(NekoPhoneClosePlugin())'),
    );
  });
}
