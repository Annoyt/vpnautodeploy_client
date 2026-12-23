import 'dart:io';

import 'package:fl_clash/common/constant.dart';
import 'package:fl_clash/common/protocol.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

void main() {
  group('Linux packaging teardown', () {
    for (final format in ['deb', 'rpm']) {
      test('$format removes the Helper unit only on a real uninstall', () {
        final config =
            loadYaml(
                  File(
                    'linux/packaging/$format/make_config.yaml',
                  ).readAsStringSync(),
                )
                as YamlMap;
        final scripts = (config['postuninstall_scripts'] as YamlList)
            .cast<String>();

        expect(scripts.first, contains('exit 0'));
        expect(
          scripts,
          contains('rm -f /etc/systemd/system/flclash-helper.service'),
        );
        expect(
          scripts.any((script) => script.contains('systemctl daemon-reload')),
          isTrue,
        );
      });
    }
  });

  // NekoVPN stands beside FlClash on one computer: what Windows tells two
  // programs apart by must be ours in every place that names it.
  group('the Windows app has an identity of its own', () {
    final config =
        loadYaml(
              File('windows/packaging/exe/make_config.yaml').readAsStringSync(),
            )
            as YamlMap;
    final inno = File(
      'windows/packaging/exe/inno_setup.iss',
    ).readAsStringSync();
    final resources = File('windows/runner/Runner.rc').readAsStringSync();
    String resource(String key) =>
        RegExp('VALUE "$key", "([^"]+)"').firstMatch(resources)!.group(1)!;

    test('the installer, the executable and the app share one name', () {
      expect(config['display_name'], appName);
      expect(config['app_name'], appName);
      expect(config['executable_name'], '$appName.exe');
      expect(
        File('windows/CMakeLists.txt').readAsStringSync(),
        contains('set(BINARY_NAME "$appName")'),
      );
      expect(resource('OriginalFilename'), '$appName.exe');
      expect(resource('FileDescription'), appName);
      expect(inno, contains('Get-Process -Name $appName,FlClashCore,'));
    });

    test("is not FlClash's program to Inno Setup", () {
      expect(config['app_id'], isNot('728B3532-C74B-4870-9068-BE70FE12A3E6'));
    });

    test('the uninstaller clears the folders the app writes', () {
      final data = '${resource('CompanyName')}\\${resource('ProductName')}';
      expect(data, r'com.nekovpn\client');
      for (final root in ['userappdata', 'localappdata']) {
        expect(inno, contains("DelTree(ExpandConstant('{$root}\\$data')"));
      }
      expect(inno, isNot(contains('com.follow')));
    });

    test('the uninstaller takes back the schemes the app registers', () {
      final list = RegExp(r"Schemes := \[([^\]]+)\]").firstMatch(inno)!;
      final schemes = [
        for (final m in RegExp("'([a-z]+)'").allMatches(list.group(1)!))
          m.group(1),
      ];
      expect(schemes, protocolSchemes);
    });

    test('every language of the installer asks about the data', () {
      expect(inno, contains(r'compiler:Languages\Russian.isl'));
      for (final language in ['english', 'russian']) {
        expect(inno, contains('$language.RemoveUserData='));
      }
    });

    test('the helper is registered under its own service name', () {
      final service = File(
        'services/helper/src/service/windows.rs',
      ).readAsStringSync();
      expect(
        service,
        contains('const SERVICE_NAME: &str = "$helperServiceName";'),
      );
      expect(helperPortKey, contains('\\$helperServiceName\\'));
    });
  });

  test('rpm keeps the Core bytes the Helper was built against', () {
    final config =
        loadYaml(
              File('linux/packaging/rpm/make_config.yaml').readAsStringSync(),
            )
            as YamlMap;
    final macros = (config['spec_macros'] as YamlList).cast<String>();

    expect(macros, contains('%global debug_package %{nil}'));
    expect(macros, contains('%global __os_install_post %{nil}'));
  });
}
