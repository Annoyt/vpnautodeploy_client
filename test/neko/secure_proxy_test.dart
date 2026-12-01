import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/neko/secure_proxy.dart';
import 'package:flutter_test/flutter_test.dart';

String _fixed(int length) => 'x' * length;

const _login = 'nekoxxxxxxxx:xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx';

void main() {
  group('locking the port', () {
    test('a fresh install gets a login and stops offering the port', () {
      final locked = nekoSecureProxy(
        const VpnProps(),
        const NetworkProps(),
        secret: _fixed,
      );
      expect(locked.vpn.systemProxy, isFalse);
      final login = locked.network.authentication;
      expect(login.enable, isTrue);
      expect(login.username, 'nekoxxxxxxxx');
      expect(login.password, _fixed(32));
      expect(login.credentials, [_login]);
    });

    test('everything else stays as it was', () {
      const vpn = VpnProps(ipv6: true, allowBypass: false, dnsHijacking: true);
      const network = NetworkProps(
        bypassPrivateRoute: false,
        appendSystemDns: true,
      );
      final locked = nekoSecureProxy(vpn, network, secret: _fixed);
      expect(locked.vpn, vpn.copyWith(systemProxy: false));
      expect(
        locked.network,
        network.copyWith(authentication: locked.network.authentication),
      );
    });

    test('a login that works is kept', () {
      const network = NetworkProps(
        authentication: AuthenticationProps(
          enable: true,
          username: 'me',
          password: 'secret',
        ),
      );
      final locked = nekoSecureProxy(const VpnProps(), network, secret: _fixed);
      expect(locked.network, network);
      expect(locked.vpn.systemProxy, isFalse);
    });

    test('a login that does not work is replaced', () {
      for (final login in const [
        AuthenticationProps(username: 'me', password: 'secret'),
        AuthenticationProps(enable: true, password: 'secret'),
        AuthenticationProps(enable: true, username: 'me'),
      ]) {
        final locked = nekoSecureProxy(
          const VpnProps(),
          NetworkProps(authentication: login),
          secret: _fixed,
        );
        expect(locked.network.authentication.credentials, [
          _login,
        ], reason: '$login');
      }
    });

    test('the default login is random and has no colon', () {
      final first = nekoSecureProxy(
        const VpnProps(),
        const NetworkProps(),
      ).network.authentication;
      final second = nekoSecureProxy(
        const VpnProps(),
        const NetworkProps(),
      ).network.authentication;
      expect(first.username, hasLength(12));
      expect(first.username, startsWith('neko'));
      expect(first.password, hasLength(32));
      expect(first.password, isNot(second.password));
      // A colon in the username would break the login (views/config/general).
      expect('${first.username}${first.password}', isNot(contains(':')));
    });
  });

  group('on every launch', () {
    test('Android locks an open port, and again after it opens', () {
      var settings = (vpn: const VpnProps(), network: const NetworkProps());
      var writes = 0;
      bool apply() => nekoApplySecureProxy(
        android: true,
        read: () => settings,
        write: (value) {
          settings = value;
          writes++;
        },
      );
      expect(apply(), isTrue);
      expect(settings.vpn.systemProxy, isFalse);
      expect(nekoProxyLocked(settings.network), isTrue);
      final login = settings.network.authentication;
      expect(apply(), isFalse);
      expect(settings.network.authentication, login);

      // A backup restored without the login opens the port again.
      settings = (
        vpn: settings.vpn,
        network: settings.network.copyWith(
          authentication: login.copyWith(enable: false),
        ),
      );
      expect(apply(), isTrue);
      expect(nekoProxyLocked(settings.network), isTrue);
      expect(writes, 2);
    });

    test('a working login is left as it is, the system proxy too', () {
      const network = NetworkProps(
        authentication: AuthenticationProps(
          enable: true,
          username: 'me',
          password: 'secret',
        ),
      );
      var writes = 0;
      final changed = nekoApplySecureProxy(
        android: true,
        read: () => (vpn: const VpnProps(), network: network),
        write: (_) => writes++,
      );
      expect(changed, isFalse);
      expect(writes, 0);
    });

    test('other systems keep upstream behaviour', () {
      var writes = 0;
      final changed = nekoApplySecureProxy(
        android: false,
        read: () => (vpn: const VpnProps(), network: const NetworkProps()),
        write: (_) => writes++,
      );
      expect(changed, isFalse);
      expect(writes, 0);
    });
  });
}
