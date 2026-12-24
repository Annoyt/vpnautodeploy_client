import 'package:fl_clash/models/models.dart';

import 'layout.dart';

/// On a computer NekoVPN stands next to FlClash, Clash Verge and the like,
/// and they hold 7890-7899. A port that is taken never opens: the app says it
/// works, and no browser gets anywhere.
const nekoDesktopPort = 17890;

/// The port of a first start and of "Reset" in the port settings.
int get nekoDefaultPort => nekoDesktop ? nekoDesktopPort : defaultMixedPort;

/// The settings an install without any starts with; saved ones keep theirs.
Config nekoFirstConfig(Config config) => config.copyWith(
  patchClashConfig: config.patchClashConfig.copyWith(
    mixedPort: nekoDefaultPort,
  ),
);
