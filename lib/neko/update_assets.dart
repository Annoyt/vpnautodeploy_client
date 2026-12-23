// Imported by lib/common/release_asset.dart, which tool/package.dart runs on
// the plain Dart VM: no Flutter imports here.
import 'package:fl_clash/common/release_asset.dart';

/// Our release files (neko-release.yaml), which the in-app update downloads.
const nekoUpdateChecksumsName = 'SHA256SUMS';

String? nekoUpdateAssetName(String tag, ReleaseOs os, ReleaseArch arch) {
  final version = releaseVersionOfTag(tag);
  return switch ((os, arch)) {
    (ReleaseOs.android, ReleaseArch.arm64) =>
      'NekoVPN-$version-android-arm64-v8a.apk',
    (ReleaseOs.android, ReleaseArch.armv7) =>
      'NekoVPN-$version-android-armeabi-v7a.apk',
    (ReleaseOs.android, ReleaseArch.amd64) =>
      'NekoVPN-$version-android-x86_64.apk',
    // The one desktop build so far. Its installer replaces the running app;
    // the portable zip has no update of its own (isInstalledWindowsBuild).
    (ReleaseOs.windows, ReleaseArch.amd64) =>
      'NekoVPN-$version-windows-x64-setup.exe',
    _ => null,
  };
}
