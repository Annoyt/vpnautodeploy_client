import 'dart:convert';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/ui/ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'brand.dart';
import 'links.dart';
import 'mirrors.dart';
import 'netstat.dart';
import 'quota.dart';
import 'remote_settings.dart';
import 'sos.dart';

/// The entry in Tools that opens [NekoSosView].
class NekoSosItem extends StatelessWidget {
  const NekoSosItem({super.key});

  @override
  Widget build(BuildContext context) {
    return ListItem.open(
      leading: const GlyphIcon(AppGlyphs.warning),
      title: Text(nekoSosTitle),
      subtitle: Text(nekoSosSubtitle),
      widget: const NekoSosView(),
    );
  }
}

typedef NekoSosSend =
    Future<NekoSosAnswer?> Function(
      String token,
      Map<String, Object?> report,
      Iterable<String> origins,
    );

/// "Cannot connect": sends the service what the app sees (POST
/// /api/neko/sos), shows what works right now and offers the emergency
/// profile; with no answer from any address, the bot and a copy.
class NekoSosView extends ConsumerStatefulWidget {
  const NekoSosView({
    super.key,
    this.send,
    this.network,
    this.settings,
    this.plan,
    this.mirrors,
  });

  /// Replaced in tests; the service, the device and the stores by default.
  final NekoSosSend? send;
  final Future<String?> Function()? network;
  final Future<NekoSettings?> Function()? settings;
  final Future<NekoPlan?> Function(int profileId)? plan;
  final Future<List<String>> Function(int profileId)? mirrors;

  @override
  ConsumerState<NekoSosView> createState() => _NekoSosViewState();
}

class _NekoSosViewState extends ConsumerState<NekoSosView> {
  bool _sending = false;
  bool _failed = false;
  bool _noProfile = false;
  NekoSosAnswer? _answer;
  Map<String, Object?>? _report;

  Future<NekoSosAnswer?> _defaultSend(
    String token,
    Map<String, Object?> report,
    Iterable<String> origins,
  ) {
    return nekoSendSos(
      token,
      report,
      origins: origins,
      post: (url, body) => nekoPostJson(request.dio, url, body),
    );
  }

  Future<({Profile profile, String token})?> _ours(
    Iterable<String> endpoints,
  ) async {
    final plan = widget.plan ?? NekoPlanStore.of;
    final current = ref.read(currentProfileProvider);
    for (final profile in [?current, ...ref.read(profilesProvider)]) {
      final token = nekoNetstatToken(
        profile.url,
        planned: await plan(profile.id) != null,
        origins: endpoints,
      );
      if (token != null) return (profile: profile, token: token);
    }
    return null;
  }

  Future<void> _send() async {
    setState(() {
      _sending = true;
      _failed = false;
      _noProfile = false;
      _answer = null;
    });
    final kept = await (widget.settings ?? NekoSettingsStore.current)();
    final endpoints = {...?kept?.endpoints, ...nekoSettingsEndpoints};
    final ours = await _ours(endpoints);
    if (ours == null) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _noProfile = true;
      });
      return;
    }
    final profile = ours.profile;
    final mirrors = await (widget.mirrors ?? NekoMirrorStore.of)(profile.id);
    final report = nekoSosReport(
      app: globalState.packageInfo.version,
      platform: system.isAndroid ? 'android' : 'desktop',
      network: await (widget.network ?? nekoNetworkType)(),
      vpnRunning: ref.read(isStartProvider),
      profileUpdated: profile.lastUpdateDate,
      settingsVersion: kept?.version,
      delays: nekoDelays(ref.read(delayDataSourceProvider)),
    );
    final origins = nekoSosOrigins(
      profile.url,
      mirrors: mirrors,
      endpoints: endpoints,
    );
    final send = widget.send ?? _defaultSend;
    final answer = await send(ours.token, report, origins);
    if (!mounted) return;
    setState(() {
      _sending = false;
      _report = report;
      _answer = answer;
      _failed = answer == null;
    });
  }

  Future<void> _copyReport() async {
    final report = _report;
    if (report == null) return;
    await Clipboard.setData(ClipboardData(text: jsonEncode(report)));
    dialogs.showBanner(nekoSosCopied);
  }

  List<Widget> _answerItems(NekoSosAnswer answer) {
    final emergency = answer.emergency;
    return [
      generateSection(
        title: answer.status == 'repeat' ? nekoSosRepeat : nekoSosReported,
        items: [for (final line in answer.lines) ListItem(title: Text(line))],
      ),
      if (emergency != null)
        generateSection(
          items: [
            ListItem(
              leading: const GlyphIcon(AppGlyphs.add),
              title: Text(nekoSosEmergency),
              subtitle: Text(nekoSosEmergencyHint),
              onTap: () {
                ref
                    .read(profilesActionProvider.notifier)
                    .addProfileFromLink(emergency);
              },
            ),
          ],
        ),
    ];
  }

  List<Widget> _fallbackItems(String text, {bool copy = false}) {
    return [
      generateSection(
        title: text,
        items: [
          ListItem(
            leading: const GlyphIcon(AppGlyphs.send),
            title: Text(nekoSosBot),
            trailing: const GlyphIcon(AppGlyphs.openExternal),
            onTap: () => dialogs.openUrl(nekoSosBotUrl),
          ),
          if (copy)
            ListItem(
              leading: const GlyphIcon(AppGlyphs.copy),
              title: Text(nekoSosCopy),
              onTap: _copyReport,
            ),
        ],
      ),
    ];
  }

  /// No network at all, mail still going: the bot answers a letter with this
  /// subject from a known address with the emergency subscription itself.
  Widget _mailSection(String mail) {
    return generateSection(
      items: [
        ListItem(
          leading: const GlyphIcon(AppGlyphs.compose),
          title: Text(nekoSosMail),
          subtitle: Text(nekoSosMailSubtitle),
          trailing: const GlyphIcon(AppGlyphs.openExternal),
          onTap: () => nekoOpen(ref, nekoMailto(mail, nekoMailSosSubject)),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final answer = _answer;
    final mail = ref.watch(nekoMailProvider).value;
    return Scaffold(
      isLoading: _sending,
      title: nekoSosTitle,
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16).copyWith(
          top: context.contentTopPadding,
          bottom: 32 + context.bottomInset,
        ),
        children: [
          Text(nekoSosIntro, style: AppTextStyle.subheadline.of(context)),
          const SizedBox(height: 16),
          TonalButton(
            size: TonalButtonSize.bar,
            glyph: AppGlyphs.send,
            label: nekoSosSend,
            onPressed: _sending ? null : _send,
          ),
          const SizedBox(height: 16),
          if (answer != null) ..._answerItems(answer),
          if (mail != null) _mailSection(mail),
          if (_failed) ..._fallbackItems(nekoSosFailed, copy: true),
          if (_noProfile) ..._fallbackItems(nekoSosNoProfile),
        ],
      ),
    );
  }
}
