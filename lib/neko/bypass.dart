import 'dart:convert';
import 'dart:io';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart';

import 'remote_settings.dart';

/// The service's `bypass_apps` from the signed settings in force. It is a
/// rule, not a suggestion: no start takes these apps through the VPN,
/// whatever the access control says ([nekoPinnedAccess]).
class NekoServiceBypass extends Notifier<List<String>> {
  @override
  List<String> build() => const [];

  void set(List<String> list) {
    if (!listEquals(list, state)) state = List.unmodifiable(list);
  }
}

/// Read before the first frame (bootstrap.dart), then replaced by a newer
/// signed document (`CommonAction.applyNekoBypass`).
final nekoServiceBypassProvider =
    NotifierProvider<NekoServiceBypass, List<String>>(NekoServiceBypass.new);

/// The list of the kept signed settings. Other systems have no VPN service
/// to read it.
Future<List<String>> nekoServiceBypassApps({
  required bool android,
  Future<NekoSettings?> Function() settings = NekoSettingsStore.current,
}) async {
  if (!android) return const [];
  try {
    return (await settings())?.bypassApps ?? const [];
  } on Exception {
    return const [];
  }
}

/// [access] as the Android service is to apply it: the [listed] apps stay
/// out of the VPN in either mode, and with access control off only they do.
AccessControlProps nekoPinnedAccess(
  AccessControlProps access,
  List<String> listed,
) {
  if (listed.isEmpty) return access;
  if (!access.enable) {
    return access.copyWith(
      enable: true,
      mode: AccessControlMode.rejectSelected,
      acceptList: const [],
      rejectList: listed,
    );
  }
  final pinned = listed.toSet();
  return switch (access.mode) {
    AccessControlMode.rejectSelected => access.copyWith(
      rejectList: {...access.rejectList, ...listed}.toList(),
    ),
    AccessControlMode.acceptSelected => access.copyWith(
      acceptList: [
        for (final name in access.acceptList)
          if (!pinned.contains(name)) name,
      ],
    ),
  };
}

/// NekoVPN 0.9.2-neko.6 copied the list into the user's own exclusions and
/// named what it added under `added`; its other keys are not read.
const nekoBypassFile = 'neko_bypass.json';

typedef NekoBypassTidy = ({AccessControlProps access, Set<String> added});

/// The apps of [added] that the service no longer lists leave the user's
/// exclusions. The ones it still lists stay: the rule covers them anyway.
NekoBypassTidy nekoTidyBypass(
  AccessControlProps access,
  List<String> list,
  Set<String> added,
) {
  final dropped = added.difference(list.toSet());
  if (dropped.isEmpty) return (access: access, added: added);
  return (
    access: access.copyWith(
      rejectList: [
        for (final name in access.rejectList)
          if (!dropped.contains(name)) name,
      ],
    ),
    added: added.difference(dropped),
  );
}

Future<File> _file() async {
  return File(join(await appPath.homeDirPath, nekoBypassFile));
}

Future<Set<String>> nekoReadBypassAdded() async {
  try {
    final file = await _file();
    if (!await file.exists()) return const <String>{};
    final data = jsonDecode(await file.readAsString());
    final added = data is Map ? data['added'] : null;
    return added is List ? added.whereType<String>().toSet() : const <String>{};
  } on Exception {
    return const <String>{};
  }
}

Future<void> nekoWriteBypassAdded(Set<String> added) async {
  final file = await _file();
  final temp = File('${file.path}.tmp');
  await temp.writeAsString(jsonEncode({'added': added.toList()..sort()}));
  await temp.rename(file.path);
}

/// Tidies the user's exclusions for the service's [list]; true when they
/// changed.
Future<bool> nekoApplyBypassTidy({
  required List<String> list,
  required AccessControlProps Function() read,
  required void Function(AccessControlProps access) write,
  Future<Set<String>> Function() load = nekoReadBypassAdded,
  Future<void> Function(Set<String> added) save = nekoWriteBypassAdded,
}) async {
  final added = await load();
  final current = read();
  final tidied = nekoTidyBypass(current, list, added);
  final changed = tidied.access != current;
  if (changed) write(tidied.access);
  if (tidied.added.length < added.length) await save(tidied.added);
  return changed;
}
