import 'package:fl_clash/providers/providers.dart';

import 'network_memory_manager.dart' show NekoRead;
import 'zones.dart';

/// The app's provider reader, for what a download of our profile tells the
/// bot. main.dart attaches it next to `request`.
NekoRead? nekoModeRead;

/// [nekoModeOf] what VPN runs now. Null without a reader or on any error:
/// the profile downloads all the same, without a mode.
String? nekoCurrentMode() {
  final read = nekoModeRead;
  if (read == null) return null;
  try {
    return nekoModeOf(
      nekoSelectionOf(
        shown: read(currentGroupsStateProvider).value,
        groups: read(groupsProvider),
        selectedMap: read(selectedMapProvider),
      ),
    );
  } on Object {
    return null;
  }
}
