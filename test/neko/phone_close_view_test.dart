import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/neko/brand.dart';
import 'package:fl_clash/neko/phone_close.dart';
import 'package:fl_clash/neko/phone_close_view.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';

import '../helpers/glyph_finders.dart';
import 'neko_ui.dart';

const _channel = MethodChannel('$packageName/neko_phone_close');

/// The test font is far wider than a phone's: the whole sheet needs this.
const _tall = Size(400, 2000);

class _Battery extends BatteryOptimizationIgnored {
  var requests = 0;

  @override
  Stream<bool> build() => Stream.value(false);

  @override
  Future<void> request() async {
    requests++;
    state = const AsyncData(true);
  }
}

Future<void> _pumpApp(
  WidgetTester tester, {
  _Battery? battery,
  Size size = _tall,
}) {
  final app = NekoTestApp(
    overrides: [
      batteryOptimizationIgnoredProvider.overrideWith(
        () => battery ?? _Battery(),
      ),
    ],
  );
  return app.pump(tester, const SizedBox.shrink(), size: size);
}

Future<void> _pumpSheet(
  WidgetTester tester, {
  DateTime? at,
  NekoPhoneCloseCause cause = NekoPhoneCloseCause.clearAll,
  _Battery? battery,
  Future<void> Function()? turnOff,
  Size size = _tall,
}) async {
  await _pumpApp(tester, battery: battery, size: size);
  unawaited(
    showNekoPhoneClose(
      globalState.navigatorKey.currentContext!,
      NekoPhoneClose(at: at ?? DateTime.now(), cause: cause),
      turnOff: turnOff ?? () async {},
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('what happened, in both languages', () {
    Intl.withLocale('ru', () {
      final today = nekoPhoneCloseWhen('14:05');
      expect(
        nekoPhoneCloseByClearAll(today),
        'В 14:05 кнопка «Очистить все» (×) в недавних приложениях закрыла '
        'NekoVPN, и VPN отключился.',
      );
      expect(
        nekoPhoneCloseBySwipe(nekoPhoneCloseWhen('14:05', day: '26.12')),
        '26.12 в 14:05 карточку NekoVPN смахнули из недавних приложений, и VPN '
        'отключился.',
      );
      expect(
        nekoPhoneCloseWithScreenOff(today),
        'В 14:05 телефон сам закрыл NekoVPN, пока экран был погашен: так он '
        'экономит батарею. VPN отключился.',
      );
    });
    Intl.withLocale('en', () {
      final today = nekoPhoneCloseWhen('14:05');
      expect(
        nekoPhoneCloseByClearAll(nekoPhoneCloseWhen('14:05', day: '26.12')),
        startsWith('On 26.12 at 14:05 the “Clear all” button'),
      );
      expect(
        nekoPhoneCloseBySwipe(today),
        startsWith('At 14:05 NekoVPN was swiped away'),
      );
      expect(
        nekoPhoneCloseWithScreenOff(today),
        startsWith('At 14:05 the phone closed NekoVPN by itself'),
      );
    });
  });

  testWidgets('«clear all» today: the time, and the lock comes first', (
    tester,
  ) async {
    final now = DateTime.now();
    await _pumpSheet(tester, at: DateTime(now.year, now.month, now.day, 0, 5));
    expect(
      find.text(nekoPhoneCloseByClearAll(nekoPhoneCloseWhen('00:05'))),
      findsOneWidget,
    );
    expect(find.text(nekoPhoneCloseLock), findsOneWidget);
    expect(find.text(nekoPhoneCloseNoSwipe), findsNothing);
  });

  testWidgets('a swipe on another day: the date, and no more swipes', (
    tester,
  ) async {
    await _pumpSheet(
      tester,
      at: DateTime(2026, 2, 3, 14, 5),
      cause: NekoPhoneCloseCause.swipe,
    );
    final when = nekoPhoneCloseWhen('14:05', day: '03.02');
    expect(find.text(nekoPhoneCloseBySwipe(when)), findsOneWidget);
    expect(find.text(nekoPhoneCloseNoSwipe), findsOneWidget);
    expect(find.text(nekoPhoneCloseLock), findsOneWidget);
  });

  testWidgets('closed by the phone with the screen off: only the lock', (
    tester,
  ) async {
    await _pumpSheet(
      tester,
      at: DateTime(2026, 2, 3, 3, 5),
      cause: NekoPhoneCloseCause.screenOff,
    );
    final when = nekoPhoneCloseWhen('03:05', day: '03.02');
    expect(find.text(nekoPhoneCloseWithScreenOff(when)), findsOneWidget);
    expect(find.text(nekoPhoneCloseLock), findsOneWidget);
    expect(find.text(nekoPhoneCloseNoSwipe), findsNothing);
  });

  testWidgets('the rows open the pages of the lock, autostart and battery', (
    tester,
  ) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    final methods = <String>[];
    messenger.setMockMethodCallHandler(_channel, (call) async {
      methods.add(call.method);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(_channel, null));
    final battery = _Battery();
    await _pumpSheet(tester, battery: battery);
    expect(find.byGlyph(AppGlyphs.check), findsNothing);

    await tester.tap(find.text(nekoPhoneCloseLock));
    await tester.tap(find.text(nekoPhoneCloseAutostart));
    await tester.tap(find.text(nekoPhoneCloseBattery));
    await tester.pumpAndSettle();
    expect(methods, ['openLock', 'openAutostart']);
    expect(battery.requests, 1);
    expect(find.text(nekoPhoneCloseBatterySubtitle), findsNothing);
    expect(find.byGlyph(AppGlyphs.check), findsOneWidget);

    await tester.tap(find.text(nekoPhoneCloseBattery));
    await tester.pumpAndSettle();
    expect(battery.requests, 1);
  });

  testWidgets('«got it» closes the hint and leaves it on', (tester) async {
    var off = 0;
    await _pumpSheet(tester, turnOff: () async => off++);
    await tester.tap(find.text(nekoGotIt));
    await tester.pumpAndSettle();
    expect(find.byType(NekoPhoneCloseSheet), findsNothing);
    expect(off, 0);
  });

  testWidgets('«do not remind» closes the hint and turns it off', (
    tester,
  ) async {
    var off = 0;
    await _pumpSheet(tester, turnOff: () async => off++);
    await tester.tap(find.text(currentAppLocalizations.noLongerRemind));
    await tester.pumpAndSettle();
    expect(find.byType(NekoPhoneCloseSheet), findsNothing);
    expect(off, 1);
  });

  testWidgets('on a short screen the buttons scroll into view', (tester) async {
    await _pumpSheet(tester, size: const Size(400, 700));
    final gotIt = find.text(nekoGotIt).hitTestable();
    expect(gotIt, findsNothing);
    await tester.dragUntilVisible(
      gotIt,
      find.byType(ListView),
      const Offset(0, -200),
    );
    await tester.pumpAndSettle();
    await tester.tap(gotIt);
    await tester.pumpAndSettle();
    expect(find.byType(NekoPhoneCloseSheet), findsNothing);
  });

  testWidgets('on start: the sheet for a close, nothing without one', (
    tester,
  ) async {
    await _pumpApp(tester);
    NekoPhoneClose? close;
    unawaited(nekoCheckPhoneClose(android: true, take: () async => close));
    await tester.pumpAndSettle();
    expect(find.byType(NekoPhoneCloseSheet), findsNothing);

    close = NekoPhoneClose(
      at: DateTime.now(),
      cause: NekoPhoneCloseCause.clearAll,
    );
    unawaited(nekoCheckPhoneClose(android: true, take: () async => close));
    await tester.pumpAndSettle();
    expect(find.byType(NekoPhoneCloseSheet), findsOneWidget);
  });

  test('off Android nothing is asked', () async {
    await nekoCheckPhoneClose(
      android: false,
      take: () => fail('asked off Android'),
    );
  });
}
