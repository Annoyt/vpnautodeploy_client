import 'dart:io';

import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/neko/layout.dart';
import 'package:fl_clash/neko/port.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const fresh = Config(themeProps: defaultThemeProps);

  test('a first start on a computer leaves 7890 to FlClash', () {
    debugNekoDesktop = true;
    addTearDown(() => debugNekoDesktop = null);
    final config = nekoFirstConfig(fresh);
    expect(config.patchClashConfig.mixedPort, nekoDesktopPort);
    expect(nekoDesktopPort, isNot(defaultMixedPort));
    expect(
      config,
      fresh.copyWith(
        patchClashConfig: fresh.patchClashConfig.copyWith(
          mixedPort: nekoDesktopPort,
        ),
      ),
      reason: 'only the port is ours',
    );
  });

  test('a phone keeps the port it had', () {
    debugNekoDesktop = false;
    addTearDown(() => debugNekoDesktop = null);
    expect(nekoFirstConfig(fresh), fresh);
    expect(nekoDefaultPort, defaultMixedPort);
  });

  test('only an install with no settings gets it', () {
    final bootstrap = File('lib/bootstrap.dart').readAsStringSync();
    final use = bootstrap.indexOf('config = nekoFirstConfig(config);');
    expect(use, isNonNegative);
    final condition = bootstrap.lastIndexOf('if (', use);
    expect(
      bootstrap.substring(condition, use),
      startsWith('if (storedConfig == null && nekoDesktop) {'),
    );
  });
}
