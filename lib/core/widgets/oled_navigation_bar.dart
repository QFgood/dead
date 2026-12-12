import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:prism_ui/icons/icons.dart' as icons;
import 'package:prism_ui/prism_ui.dart' as prism;

const _bell = icons.Glyph([
  icons.GlyphPath('M4 17Q6 14 6 10A6 6 0 0 1 18 10Q18 14 20 17Z'),
  icons.GlyphPath('M10 20Q12 22 14 20', role: icons.GlyphRole.line),
]);

class OledNavigationBar extends StatelessWidget {
  const OledNavigationBar({
    super.key,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.destinations,
    required this.unread,
  });

  static const desktop = [
    prism.NavigationDockDestination(
      glyph: icons.Glyph([
        icons.GlyphBox(3, 3, 10, 10, 2),
        icons.GlyphBox(14, 3, 21, 10, 2),
        icons.GlyphBox(3, 14, 10, 21, 2),
        icons.GlyphBox(14, 14, 21, 21, 2),
      ]),
      label: '桌面',
    ),
    prism.NavigationDockDestination(glyph: _bell, label: '通知'),
    prism.NavigationDockDestination(
      glyph: icons.Glyph([
        icons.GlyphPath(
          'M10 2H14L15 5L17 6L20 6L22 10L20 12L22 15L20 19L17 18L15 19L14 22H10L9 19L7 18L4 19L2 15L4 12L2 10L4 6L7 6L9 5Z',
        ),
        icons.GlyphCircle(12, 12, 3, role: icons.GlyphRole.detail),
      ]),
      label: '设置',
    ),
  ];
  static const scout = [
    prism.NavigationDockDestination(glyph: icons.Glyphs.search, label: '搜索'),
    prism.NavigationDockDestination(
      glyph: icons.Glyph([
        icons.GlyphBox(2, 6, 22, 21, 3),
        icons.GlyphPath('M6 3H18', role: icons.GlyphRole.line),
        icons.GlyphPath(
          'M10 10L16 13.5L10 17Z',
          role: icons.GlyphRole.detail,
          solid: true,
        ),
      ]),
      label: '媒体库',
    ),
    prism.NavigationDockDestination(
      glyph: icons.Glyph([icons.GlyphPath('M14 2L4 14H11L10 22L20 10H13Z')]),
      label: '活动',
    ),
    prism.NavigationDockDestination(glyph: _bell, label: '通知'),
  ];

  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final List<prism.NavigationDockDestination> destinations;
  final bool unread;

  @override
  Widget build(BuildContext context) {
    final host = destinations.length == 3;
    return LayoutBuilder(
      builder: (context, box) {
        // Prism centers the 3-tab bell; the fourth cell sits at the trailing edge.
        final width = math.min(box.maxWidth - 42, 360.0);
        final offset = host ? 0.0 : (width - 8) * .375;
        return Stack(
          children: [
            prism.NavigationDock(
              destinations: destinations,
              selectedIndex: selectedIndex,
              onSelected: (i) {
                FocusManager.instance.primaryFocus?.unfocus();
                if (i != selectedIndex) onDestinationSelected(i);
              },
            ),
            PositionedDirectional(
              start: box.maxWidth / 2 + offset + 9,
              top: 17,
              child: IgnorePointer(
                child: Badge(
                  key: ValueKey(
                    host ? 'host-notice-badge' : 'scout-notice-badge',
                  ),
                  isLabelVisible: unread,
                  child: const SizedBox.shrink(),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
