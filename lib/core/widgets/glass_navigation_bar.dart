import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';

class GlassNavigationBar extends StatelessWidget {
  const GlassNavigationBar({
    super.key,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.destinations,
  });

  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final List<NavigationDestination> destinations;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final colors = AppColors.of(context);
    final highlight = dark ? const Color(0xFF70A7FF) : colors.primary;
    final motion = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 200);

    return RepaintBoundary(
      child: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: (dark ? const Color(0xFF131A27) : colors.bgSurface)
                  .withValues(alpha: dark ? .88 : .86),
              border: Border(
                  top: BorderSide(
                color: dark ? const Color(0x22FFFFFF) : colors.borderSubtle,
                width: .5,
              )),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: SafeArea(
                top: false,
                child: SizedBox(
                  height: 64,
                  child: Row(children: [
                    for (var index = 0; index < destinations.length; index++)
                      Expanded(
                        child: _Destination(
                          destination: destinations[index],
                          selected: selectedIndex == index,
                          highlight: highlight,
                          duration: motion,
                          onTap: () {
                            if (index == selectedIndex) return;
                            FocusManager.instance.primaryFocus?.unfocus();
                            HapticFeedback.selectionClick();
                            onDestinationSelected(index);
                          },
                        ),
                      ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Destination extends StatelessWidget {
  const _Destination({
    required this.destination,
    required this.selected,
    required this.highlight,
    required this.duration,
    required this.onTap,
  });

  final NavigationDestination destination;
  final bool selected;
  final Color highlight;
  final Duration duration;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? highlight : AppColors.of(context).textSecondary;
    return Semantics(
      button: true,
      selected: selected,
      label: destination.tooltip ?? destination.label,
      child: InkWell(
        enableFeedback: false,
        onTap: onTap,
        child: ExcludeSemantics(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconTheme(
                data: IconThemeData(color: color, size: 23),
                child: selected
                    ? destination.selectedIcon ?? destination.icon
                    : destination.icon,
              ),
              const SizedBox(height: 3),
              Text(
                destination.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: color,
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
              const SizedBox(height: 3),
              AnimatedOpacity(
                duration: duration,
                opacity: selected ? 1 : 0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: highlight,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                          color: highlight.withValues(alpha: .6), blurRadius: 7)
                    ],
                  ),
                  child: const SizedBox.square(dimension: 4),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
