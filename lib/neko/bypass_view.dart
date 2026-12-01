import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/ui/ui.dart';
import 'package:flutter/widgets.dart';

import 'brand.dart';

class NekoSetByServiceLabel extends StatelessWidget {
  const NekoSetByServiceLabel({super.key});

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        children: [
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: GlyphIcon(
              AppGlyphs.lock,
              size: 14,
              color: DefaultTextStyle.of(context).style.color,
            ),
          ),
          TextSpan(text: ' $nekoSetByService'),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}

/// The access page's foot bar with the count of the service's apps under it.
class NekoPinnedAppsFoot extends StatelessWidget {
  const NekoPinnedAppsFoot({
    super.key,
    required this.count,
    required this.child,
  });

  static const _lineHeight = 16.0;
  static const _bottom = 6.0;

  /// What the line adds to the bar, which the list under it keeps clear.
  static double extentFor(int count) => count == 0 ? 0 : _lineHeight + _bottom;

  final int count;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (count == 0) return child;
    final color = context.colorScheme.onSurfaceVariant;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        child,
        // The glyph sits in the bar's icon column: 16 in, 20 wide, then 12,
        // as `_AccessStatus` in lib/views/access.dart lays it out.
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, _bottom),
          child: SizedBox(
            height: _lineHeight,
            child: Row(
              spacing: 12,
              children: [
                SizedBox(
                  width: 20,
                  child: GlyphIcon(AppGlyphs.lock, size: 14, color: color),
                ),
                Expanded(
                  child: Text(
                    nekoPinnedAppsCount(count),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.caption1
                        .of(context)
                        .copyWith(color: color),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
