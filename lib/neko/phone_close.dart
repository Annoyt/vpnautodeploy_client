import 'dart:convert';
import 'dart:io';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart';

const nekoPhoneCloseFile = 'neko_phone_close.json';

const _channel = MethodChannel('$packageName/neko_phone_close');
const _foregroundService = 125;
const _quiet = Duration(days: 1);

/// How Android says the app last ended, newest first; empty before Android 11.
Future<Object?> nekoPhoneExits() => _channel.invokeMethod<Object?>('exits');

Future<void> nekoOpenAutostart() {
  return _channel.invokeMethod<void>('openAutostart');
}

/// The settings of Xiaomi's Security app, two taps from its "Lock apps".
Future<void> nekoOpenLock() => _channel.invokeMethod<void>('openLock');

enum NekoPhoneCloseCause {
  clearAll('OneKeyClean'),
  swipe('SwipeUpClean'),
  screenOff('ScreenOffCPUCheckKill');

  const NekoPhoneCloseCause(this._miuiName);

  final String _miuiName;

  static NekoPhoneCloseCause? of(String description) {
    return values
        .where(
          (cause) => RegExp('\\b${cause._miuiName}\\b').hasMatch(description),
        )
        .firstOrNull;
  }
}

/// Xiaomi's system closed the app under a running VPN.
class NekoPhoneClose {
  const NekoPhoneClose({required this.at, required this.cause});

  final DateTime at;
  final NekoPhoneCloseCause cause;

  static NekoPhoneClose? fromRecord(Object? record) {
    if (record is! Map || record['importance'] != _foregroundService) {
      return null;
    }
    final at = record['timestamp'];
    final cause = NekoPhoneCloseCause.of('${record['description']}');
    if (at is! int || cause == null) return null;
    return NekoPhoneClose(
      at: DateTime.fromMillisecondsSinceEpoch(at),
      cause: cause,
    );
  }
}

NekoPhoneClose? nekoLastPhoneClose(Object? records, {DateTime? since}) {
  if (records is! List) return null;
  return records
      .map(NekoPhoneClose.fromRecord)
      .nonNulls
      .where((close) => since == null || close.at.isAfter(since))
      .firstOrNull;
}

DateTime? _time(Object? value) {
  return value is int ? DateTime.fromMillisecondsSinceEpoch(value) : null;
}

/// `{"checked": <ms>, "shown": <ms>, "off": true}`
class NekoPhoneCloseStore {
  NekoPhoneCloseStore._();

  static Future<File> _file() async {
    return File(join(await appPath.homeDirPath, nekoPhoneCloseFile));
  }

  static Future<Map<String, dynamic>> _read() async {
    try {
      final file = await _file();
      if (!await file.exists()) return {};
      final data = jsonDecode(await file.readAsString());
      return data is Map<String, dynamic> ? data : {};
    } on Exception {
      return {};
    }
  }

  static Future<void> _write(Map<String, Object?> data) async {
    try {
      final file = await _file();
      await file.writeAsString(jsonEncode(data));
    } on Exception catch (error) {
      commonPrint.log(
        'phone close not saved: ${compactError(error)}',
        logLevel: LogLevel.warning,
      );
    }
  }

  /// The last close since the start before, if none was told of within a day.
  static Future<NekoPhoneClose?> take({
    Future<Object?> Function() exits = nekoPhoneExits,
    DateTime? now,
  }) async {
    final kept = await _read();
    if (kept['off'] == true) return null;
    final time = now ?? DateTime.now();
    final close = nekoLastPhoneClose(
      await exits(),
      since: _time(kept['checked']),
    );
    final shown = _time(kept['shown']);
    final quiet = shown != null && time.difference(shown) < _quiet;
    final due = close != null && !quiet;
    await _write({
      'checked': time.millisecondsSinceEpoch,
      'shown': due ? time.millisecondsSinceEpoch : kept['shown'],
    });
    return due ? close : null;
  }

  static Future<void> turnOff() => _write({'off': true});
}
