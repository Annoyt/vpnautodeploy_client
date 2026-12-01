// Imported by lib/common/release_asset.dart, which tool/package.dart runs on
// the plain Dart VM: no Flutter imports here.
import 'package:fl_clash/common/release_asset.dart';

/// Our release files (neko-release.yaml), which the in-app update downloads.
const nekoUpdateChecksumsName = 'SHA256SUMS';

String? nekoUpdateAssetName(String tag, ReleaseOs os, ReleaseArch arch) {
  if (os != ReleaseOs.android) return null;
  final abi = switch (arch) {
    ReleaseArch.arm64 => 'arm64-v8a',
    ReleaseArch.armv7 => 'armeabi-v7a',
    ReleaseArch.amd64 => 'x86_64',
    ReleaseArch.universal => null,
  };
  if (abi == null) return null;
  return 'NekoVPN-${releaseVersionOfTag(tag)}-android-$abi.apk';
}
