import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/ui/ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'brand.dart';
import 'phone_close.dart';

/// On start: why the VPN went off, if the phone closed the app under it.
Future<void> nekoCheckPhoneClose({
  required bool android,
  Future<NekoPhoneClose?> Function() take = NekoPhoneCloseStore.take,
}) async {
  if (!android) return;
  final close = await take();
  final context = globalState.navigatorKey.currentContext;
  if (close == null || context == null || !context.mounted) return;
  await showNekoPhoneClose(context, close);
}

/// Tall from the start: the usual lower stop would hide both buttons.
Future<void> showNekoPhoneClose(
  BuildContext context,
  NekoPhoneClose close, {
  Future<void> Function() turnOff = NekoPhoneCloseStore.turnOff,
}) {
  return showSheet<void>(
    context: context,
    props: const SheetProps(detents: [0.9]),
    builder: (_) => NekoPhoneCloseSheet(close: close, turnOff: turnOff),
  );
}

class NekoPhoneCloseSheet extends ConsumerWidget {
  const NekoPhoneCloseSheet({
    super.key,
    required this.close,
    required this.turnOff,
  });

  final NekoPhoneClose close;
  final Future<void> Function() turnOff;

  String get _text {
    final at = close.at;
    final today = at.show == DateTime.now().show;
    final when = nekoPhoneCloseWhen(
      at.showTime.substring(0, 5),
      day: today
          ? null
          : '${getDateStringLast2(at.day)}.${getDateStringLast2(at.month)}',
    );
    return switch (close.cause) {
      NekoPhoneCloseCause.clearAll => nekoPhoneCloseByClearAll(when),
      NekoPhoneCloseCause.swipe => nekoPhoneCloseBySwipe(when),
      NekoPhoneCloseCause.screenOff => nekoPhoneCloseWithScreenOff(when),
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final unrestricted =
        ref.watch(batteryOptimizationIgnoredProvider).value ?? false;
    return Scaffold(
      title: nekoPhoneCloseTitle,
      body: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(horizontal: 16).copyWith(
          top: context.contentTopPadding,
          bottom: 20 + context.bottomInset,
        ),
        children: [
          Text(
            _text,
            style: AppTextStyle.body
                .of(context)
                .copyWith(color: context.colorScheme.onSurfaceVariant),
          ),
          generateSection(
            title: nekoPhoneCloseMain,
            items: [
              if (close.cause == NekoPhoneCloseCause.swipe)
                ListItem(
                  leading: const GlyphIcon(AppGlyphs.block),
                  title: Text(nekoPhoneCloseNoSwipe),
                  subtitle: Text(nekoPhoneCloseNoSwipeSubtitle),
                ),
              ListItem(
                leading: const GlyphIcon(AppGlyphs.lock),
                title: Text(nekoPhoneCloseLock),
                subtitle: Text(nekoPhoneCloseLockSubtitle),
                trailing: const GlyphIcon(AppGlyphs.openExternal),
                onTap: nekoOpenLock,
              ),
            ],
          ),
          generateSection(
            title: nekoPhoneCloseSettings,
            items: [
              ListItem(
                leading: const GlyphIcon(AppGlyphs.appsList),
                title: Text(nekoPhoneCloseAutostart),
                subtitle: Text(nekoPhoneCloseAutostartSubtitle),
                trailing: const GlyphIcon(AppGlyphs.openExternal),
                onTap: nekoOpenAutostart,
              ),
              ListItem(
                leading: const GlyphIcon(AppGlyphs.bolt),
                title: Text(nekoPhoneCloseBattery),
                subtitle: Text(
                  unrestricted
                      ? appLocalizations.done
                      : nekoPhoneCloseBatterySubtitle,
                ),
                trailing: GlyphIcon(
                  unrestricted ? AppGlyphs.check : AppGlyphs.openExternal,
                ),
                onTap: unrestricted
                    ? null
                    : () => ref
                          .read(batteryOptimizationIgnoredProvider.notifier)
                          .request(),
              ),
            ],
          ),
          const SizedBox(height: 20),
          ElasticButton(
            child: FilledButton(
              style: ButtonStyle.from(
                minimumSize: Size.fromHeight(TonalButtonSize.bar.button),
              ),
              onPressed: () => Navigator.of(context).pop(),
              child: Text(nekoGotIt),
            ),
          ),
          const SizedBox(height: 8),
          TonalButton(
            size: TonalButtonSize.bar,
            label: appLocalizations.noLongerRemind,
            onPressed: () {
              unawaited(turnOff());
              Navigator.of(context).pop();
            },
          ),
        ],
      ),
    );
  }
}
