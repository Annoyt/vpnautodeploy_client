import 'dart:io';

import 'package:fl_clash/common/mitm_network.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/neko/bypass.dart';
import 'package:fl_clash/neko/remote_settings.dart';
import 'package:fl_clash/providers/config.dart';
import 'package:fl_clash/providers/mitm.dart';
import 'package:fl_clash/providers/state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/app_paths.dart';

const _max = 'ru.oneme.app';
const _vk = 'com.vkontakte.android';
const _telegram = 'org.telegram.messenger';

NekoSettings _settings(List<String> bypassApps) {
  return NekoSettings(
    version: 1,
    endpoints: const ['https://settings.test'],
    bypassApps: bypassApps,
  );
}

void main() {
  group('the service list over the user choice', () {
    test('an empty list changes nothing', () {
      const access = AccessControlProps(enable: true, rejectList: [_telegram]);
      expect(nekoPinnedAccess(access, const []), same(access));
    });

    test('excluding the selected adds the list after the user picks', () {
      const access = AccessControlProps(
        enable: true,
        rejectList: [_telegram, _vk],
      );
      final pinned = nekoPinnedAccess(access, const [_vk, _max]);
      expect(pinned.enable, isTrue);
      expect(pinned.mode, AccessControlMode.rejectSelected);
      expect(pinned.rejectList, [_telegram, _vk, _max]);
    });

    test('only the selected through the VPN: the list cannot be one', () {
      const access = AccessControlProps(
        enable: true,
        mode: AccessControlMode.acceptSelected,
        acceptList: [_max, _telegram],
        rejectList: [_vk],
      );
      final pinned = nekoPinnedAccess(access, const [_max]);
      expect(pinned.mode, AccessControlMode.acceptSelected);
      expect(pinned.acceptList, [_telegram]);
      expect(pinned.rejectList, [_vk]);
    });

    test('access control off excludes the list and nothing else', () {
      const access = AccessControlProps(
        mode: AccessControlMode.acceptSelected,
        acceptList: [_telegram],
        rejectList: [_vk],
      );
      final pinned = nekoPinnedAccess(access, const [_max]);
      expect(pinned.enable, isTrue);
      expect(pinned.mode, AccessControlMode.rejectSelected);
      expect(pinned.acceptList, isEmpty);
      expect(pinned.rejectList, [_max]);
    });
  });

  group('the options the VPN service starts with', () {
    late ProviderContainer container;

    setUp(() {
      container = ProviderContainer(
        overrides: [
          mitmModuleNetworkProvider.overrideWith(
            (ref) async => const MitmNetwork(),
          ),
        ],
      );
      addTearDown(container.dispose);
    });

    Future<AccessControlProps> started() async {
      final options = await container.read(vpnOptionsProvider.future);
      return options.effective.accessControlProps;
    }

    void choose(AccessControlProps access) {
      container
          .read(vpnSettingProvider.notifier)
          .update((state) => state.copyWith(accessControlProps: access));
    }

    test('no list leaves the user choice as it was', () async {
      choose(const AccessControlProps(enable: true, rejectList: [_telegram]));
      expect((await started()).rejectList, [_telegram]);
    });

    test('no screen setting takes a listed app through the VPN', () async {
      container.read(nekoServiceBypassProvider.notifier).set(const [_max]);

      choose(const AccessControlProps());
      expect((await started()).rejectList, [_max]);

      choose(const AccessControlProps(enable: true, rejectList: [_telegram]));
      expect((await started()).rejectList, [_telegram, _max]);

      choose(
        const AccessControlProps(
          enable: true,
          mode: AccessControlMode.acceptSelected,
          acceptList: [_max, _telegram],
        ),
      );
      expect((await started()).acceptList, [_telegram]);
    });

    test('a newer list reaches the next start', () async {
      choose(const AccessControlProps(enable: true));
      final bypass = container.read(nekoServiceBypassProvider.notifier);
      bypass.set(const [_max]);
      expect((await started()).rejectList, [_max]);
      bypass.set(const [_max, _vk]);
      expect((await started()).rejectList, [_max, _vk]);
    });

    test('the same list again is no change', () {
      final bypass = container.read(nekoServiceBypassProvider.notifier);
      var changes = 0;
      container.listen(nekoServiceBypassProvider, (_, _) => changes++);
      bypass.set(const [_max]);
      bypass.set([_max]);
      expect(changes, 1);
      expect(container.read(nekoServiceBypassProvider), [_max]);
    });
  });

  group('the list before the first frame', () {
    test('Android reads the kept settings', () async {
      final list = await nekoServiceBypassApps(
        android: true,
        settings: () async => _settings(const [_max, _vk]),
      );
      expect(list, [_max, _vk]);
    });

    test('no kept settings, or none readable, is no list', () async {
      expect(
        await nekoServiceBypassApps(android: true, settings: () async => null),
        isEmpty,
      );
      expect(
        await nekoServiceBypassApps(
          android: true,
          settings: () async => throw const FileSystemException('gone'),
        ),
        isEmpty,
      );
    });

    test('other systems have no VPN service to read it', () async {
      var reads = 0;
      final list = await nekoServiceBypassApps(
        android: false,
        settings: () async {
          reads++;
          return _settings(const [_max]);
        },
      );
      expect(list, isEmpty);
      expect(reads, 0);
    });
  });

  group('what NekoVPN once added to the user exclusions', () {
    test('an app the service dropped leaves them', () {
      const access = AccessControlProps(
        enable: true,
        rejectList: [_telegram, _vk, _max],
      );
      final tidied = nekoTidyBypass(access, const [_max], {_vk, _max});
      expect(tidied.access.rejectList, [_telegram, _max]);
      expect(tidied.added, {_max});
    });

    test('the user own exclusions stay', () {
      const access = AccessControlProps(enable: true, rejectList: [_vk]);
      final tidied = nekoTidyBypass(access, const [], const {});
      expect(tidied.access, same(access));
      expect(tidied.added, isEmpty);
    });

    test('in either mode and with access control off', () {
      const access = AccessControlProps(
        mode: AccessControlMode.acceptSelected,
        acceptList: [_telegram],
        rejectList: [_vk],
      );
      final tidied = nekoTidyBypass(access, const [], {_vk});
      expect(tidied.access.rejectList, isEmpty);
      expect(tidied.access.acceptList, [_telegram]);
    });
  });

  group('the remembered state', () {
    late Directory home;

    setUp(() async {
      home = await Directory.systemTemp.createTemp('neko_bypass');
      await useAppPaths(home);
    });

    tearDown(() => home.delete(recursive: true));

    File file() => File('${home.path}/$nekoBypassFile');

    test('nothing saved is nothing added', () async {
      expect(await nekoReadBypassAdded(), isEmpty);
    });

    test('of the neko.6 file only what it added is read', () async {
      file().writeAsStringSync(
        '{"listed":["a.a","b.b"],"added":["a.a"],"kept":["b.b"],'
        '"switched_on":true}',
      );
      expect(await nekoReadBypassAdded(), {'a.a'});
    });

    test('what is written is read back', () async {
      await nekoWriteBypassAdded({'b.b', 'a.a'});
      expect(file().readAsStringSync(), '{"added":["a.a","b.b"]}');
      expect(File('${file().path}.tmp').existsSync(), isFalse);
      expect(await nekoReadBypassAdded(), {'a.a', 'b.b'});
    });

    test('junk is nothing added', () async {
      for (final text in ['{not json', '[]', '{"added":"a.a"}']) {
        file().writeAsStringSync(text);
        expect(await nekoReadBypassAdded(), isEmpty, reason: text);
      }
    });

    test('the exclusions are written only when they change', () async {
      await nekoWriteBypassAdded({_vk});
      var access = const AccessControlProps(
        enable: true,
        rejectList: [_telegram, _vk],
      );
      var writes = 0;
      Future<bool> tidy(List<String> list) => nekoApplyBypassTidy(
        list: list,
        read: () => access,
        write: (value) {
          access = value;
          writes++;
        },
      );
      expect(await tidy(const [_vk]), isFalse);
      expect(await nekoReadBypassAdded(), {_vk});
      expect(await tidy(const [_max]), isTrue);
      expect(access.rejectList, [_telegram]);
      expect(await nekoReadBypassAdded(), isEmpty);
      expect(await tidy(const [_max]), isFalse);
      expect(writes, 1);
    });

    test(
      'an app taken back into the VPN on neko.6 is excluded again',
      () async {
        file().writeAsStringSync(
          '{"listed":["$_max"],"added":[],"kept":["$_max"],"switched_on":true}',
        );
        const access = AccessControlProps(enable: true);
        var written = access;
        await nekoApplyBypassTidy(
          list: const [_max],
          read: () => access,
          write: (value) => written = value,
        );
        expect(nekoPinnedAccess(written, const [_max]).rejectList, [_max]);
      },
    );
  });
}
