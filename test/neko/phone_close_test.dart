import 'dart:io';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/neko/phone_close.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';

import '../helpers/app_paths.dart';

Map<Object?, Object?> _exit(
  DateTime at, {
  int importance = 125,
  String? description = 'OneKeyClean',
}) => {
  'timestamp': at.millisecondsSinceEpoch,
  'importance': importance,
  'description': description,
};

final _lowMemory = _exit(
  DateTime(2026, 12, 27, 14, 17, 45, 475),
  importance: 400,
  description: null,
);
final _lastClose = DateTime(2026, 12, 27, 8, 19, 41, 510);

/// From `dumpsys activity exit-info` of a POCO C40 on MIUI 13.
final _phone = [
  _lowMemory,
  _exit(_lastClose),
  _exit(DateTime(2026, 12, 27, 7, 13, 57, 444)),
  _exit(DateTime(2026, 12, 26, 15, 36, 34, 761), importance: 400),
  _exit(DateTime(2026, 12, 26, 12, 24, 32, 31)),
];

final _noon = DateTime(2026, 12, 27, 12);

Future<DateTime?> _take(List<Object?> exits, DateTime now) async {
  final close = await NekoPhoneCloseStore.take(
    exits: () async => exits,
    now: now,
  );
  return close?.at;
}

void main() {
  group('what closed the app', () {
    test('the last «clear all» under a running VPN', () {
      final close = nekoLastPhoneClose(_phone)!;
      expect(close.at, _lastClose);
      expect(close.cause, NekoPhoneCloseCause.clearAll);
    });

    test('a card swiped away', () {
      final swipe = _exit(_noon, description: 'SwipeUpClean');
      expect(nekoLastPhoneClose([swipe])!.cause, NekoPhoneCloseCause.swipe);
    });

    test('the phone itself with the screen off, with or without figures', () {
      for (final figures in [
        '',
        ' over +25m0s200ms used +1m34s946ms (6.3288894%) threshold 2.0',
      ]) {
        final kill = _exit(_noon, description: 'ScreenOffCPUCheckKill$figures');
        expect(
          nekoLastPhoneClose([kill])!.cause,
          NekoPhoneCloseCause.screenOff,
        );
      }
    });

    test('a forced stop names its cause in a sentence', () {
      for (final (description, cause) in [
        (
          'stop com.nekovpn.client due to OneKeyClean',
          NekoPhoneCloseCause.clearAll,
        ),
        // HyperOS on Android 17.
        (
          '[FORCE STOP] stop com.nekovpn.client due to SwipeUpClean',
          NekoPhoneCloseCause.swipe,
        ),
      ]) {
        final stop = _exit(_noon, description: description);
        expect(nekoLastPhoneClose([stop])!.cause, cause);
      }
    });

    test('not with the VPN off, nor for another cause', () {
      expect(
        nekoLastPhoneClose([
          _lowMemory,
          _exit(_noon, importance: 400),
          _exit(_noon, importance: 400, description: 'SwipeUpClean'),
          _exit(_noon, description: null),
          _exit(_noon, description: 'LockScreenClean'),
          _exit(_noon, description: 'NotOneKeyCleaned'),
        ]),
        isNull,
      );
    });

    test('only after the start before', () {
      final before = _lastClose.subtract(const Duration(minutes: 1));
      expect(nekoLastPhoneClose(_phone, since: before)!.at, _lastClose);
      expect(nekoLastPhoneClose(_phone, since: _lastClose), isNull);
    });

    test('an answer of another shape is no close', () {
      expect(nekoLastPhoneClose(null), isNull);
      expect(nekoLastPhoneClose('OneKeyClean'), isNull);
      expect(
        nekoLastPhoneClose([
          null,
          'OneKeyClean',
          <Object?, Object?>{},
          {'importance': 125, 'description': 'OneKeyClean'},
        ]),
        isNull,
      );
    });
  });

  group('when to tell of it', () {
    late Directory home;

    setUp(() async {
      home = await Directory.systemTemp.createTemp('neko_phone_close');
      await useAppPaths(home);
    });

    tearDown(() => home.delete(recursive: true));

    test('once for each close', () async {
      expect(await _take(_phone, _noon), _lastClose);
      final later = _noon.add(const Duration(days: 2));
      expect(await _take(_phone, later), isNull);
      final next = later.add(const Duration(hours: 1));
      final opened = next.add(const Duration(minutes: 1));
      expect(await _take([_exit(next), ..._phone], opened), next);
    });

    test('at most once a day', () async {
      expect(await _take(_phone, _noon), _lastClose);
      final sameDay = _noon.add(const Duration(hours: 3));
      final evening = _noon.add(const Duration(hours: 4));
      expect(await _take([_exit(sameDay)], evening), isNull);
      final nextDay = _noon.add(const Duration(hours: 25));
      expect(await _take([_exit(sameDay)], nextDay), isNull);
      final again = _noon.add(const Duration(hours: 26));
      final opened = _noon.add(const Duration(hours: 27));
      expect(await _take([_exit(again), _exit(sameDay)], opened), again);
    });

    test('a start with nothing to tell does not put the next off', () async {
      expect(await _take([_lowMemory], _noon), isNull);
      final close = _noon.add(const Duration(minutes: 5));
      final opened = _noon.add(const Duration(minutes: 6));
      expect(await _take([_exit(close)], opened), close);
    });

    test('never after «do not remind», and Android is not asked', () async {
      await NekoPhoneCloseStore.turnOff();
      var asked = 0;
      final close = await NekoPhoneCloseStore.take(
        exits: () async {
          asked++;
          return _phone;
        },
      );
      expect(close, isNull);
      expect(asked, 0);
    });

    test('a broken file starts over', () async {
      final file = File(join(home.path, nekoPhoneCloseFile));
      for (final broken in ['{not json', '[true]', '{"checked": "today"}']) {
        await file.writeAsString(broken);
        expect(await _take(_phone, _noon), _lastClose);
      }
    });

    test('a write that fails only logs', () async {
      await Directory(join(home.path, nekoPhoneCloseFile)).create();
      expect(await _take(_phone, _noon), _lastClose);
      await NekoPhoneCloseStore.turnOff();
    });

    test('by default Android is asked, at the time it is', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      const channel = MethodChannel('$packageName/neko_phone_close');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final methods = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        methods.add(call.method);
        return _phone;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      expect((await NekoPhoneCloseStore.take())?.at, _lastClose);
      expect(await NekoPhoneCloseStore.take(), isNull);
      expect(methods, ['exits', 'exits']);
    });
  });
}
