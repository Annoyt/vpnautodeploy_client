import 'package:fl_clash/common/system.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:flutter/foundation.dart';

import 'brand.dart';

@visibleForTesting
bool? debugNekoLayout;

/// The owner's board lays out the apps NekoVPN ships: Android and Windows.
/// The platforms nobody builds keep FlClash's own view.
bool get nekoLayout =>
    debugNekoLayout ?? (system.isAndroid || system.isWindows);

@visibleForTesting
bool? debugNekoDesktop;

/// The same layout on a computer: a phone's settings (apps around the VPN,
/// two networks, the gateway, the notification) are not there, the
/// computer's own are.
bool get nekoDesktop => debugNekoDesktop ?? system.isWindows;

String? nekoPageLabel(PageLabel label) {
  if (!nekoLayout) return null;
  return switch (label) {
    PageLabel.dashboard => nekoHomeTitle,
    PageLabel.tools => nekoSettingsTitle,
    _ => null,
  };
}
