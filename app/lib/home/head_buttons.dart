import 'package:flutter/widgets.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../strings.dart';
import '../theme.dart';
import '../widgets/icons.dart';

/// The top right of home: search, settings and the list toggle in one group of liquid glass,
/// with the app's own glyphs. Search leads the group (Noah, 2026-11-28).
class HeadButtons extends StatelessWidget {
  const HeadButtons({super.key, required this.palette, required this.onMore, required this.list, required this.onList, this.onSearch});

  final Palette palette;
  final VoidCallback onMore;

  /// Whether the list is showing; null when there is no list to show (no toggle then).
  final bool? list;
  final VoidCallback onList;

  /// Search is available from the sky.
  final VoidCallback? onSearch;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    Widget glyph(Key key, Glyph g) => SizedBox(key: key, width: 24, height: 24, child: GlyphIcon(g, color: p.ink));
    return GlassButtonGroup.icons(
      key: const Key('head-buttons'),
      iconSize: 24,
      // a capsule, as the person switch at the left
      borderRadius: 22,
      itemPadding: const EdgeInsets.all(10),
      items: [
        if (onSearch != null)
          GlassButtonGroupItem(icon: glyph(const Key('search'), Glyph.search), label: Strings.searchBlessings, onTap: onSearch!),
        GlassButtonGroupItem(icon: glyph(const Key('more'), Glyph.more), label: Strings.more, onTap: onMore),
        if (list != null)
          GlassButtonGroupItem(
            icon: glyph(const Key('list'), list! ? Glyph.sky : Glyph.list),
            label: list! ? Strings.showAsSky : Strings.showAsList,
            onTap: onList,
          ),
      ],
    );
  }
}
