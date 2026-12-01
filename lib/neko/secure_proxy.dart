import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/models/models.dart';

// Any app on the phone can reach the core's mixed port, even one kept out of
// the VPN, and learn the server's address through it. A restored backup can
// bring the port back open, so every launch checks the lock.

typedef NekoProxySettings = ({VpnProps vpn, NetworkProps network});

bool nekoProxyLocked(NetworkProps network) {
  final login = network.authentication;
  return login.enable && login.username.isNotEmpty && login.password.isNotEmpty;
}

NekoProxySettings nekoSecureProxy(
  VpnProps vpn,
  NetworkProps network, {
  String Function(int length) secret = generateRandomSecret,
}) {
  final login = network.authentication;
  return (
    vpn: vpn.copyWith(systemProxy: false),
    network: nekoProxyLocked(network)
        ? network
        : network.copyWith(
            authentication: login.copyWith(
              enable: true,
              username: 'neko${secret(8)}',
              password: secret(32),
            ),
          ),
  );
}

/// Locks the port on Android when it is open; true when it wrote.
bool nekoApplySecureProxy({
  required bool android,
  required NekoProxySettings Function() read,
  required void Function(NekoProxySettings settings) write,
}) {
  if (!android) return false;
  final current = read();
  if (nekoProxyLocked(current.network)) return false;
  write(nekoSecureProxy(current.vpn, current.network));
  return true;
}
