import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';
import 'liquid_glass_card.dart';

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
    final highlight = dark ? const Color(0xFFB1CAFF) : colors.primary;
    final motion = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 240);
    final alignment = destinations.length == 1
        ? 0.0
        : 2 * selectedIndex / (destinations.length - 1) - 1;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: LiquidGlassCard(
        radius: 28,
        sigma: 26,
        floating: true,
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: SizedBox(
            height: 52,
            child: LayoutBuilder(builder: (context, constraints) {
              final width = constraints.maxWidth / destinations.length;
              return Stack(
                fit: StackFit.expand,
                children: [
                  AnimatedAlign(
                    alignment: Alignment(alignment, 0),
                    duration: motion,
                    curve: Curves.easeOutCubic,
                    child: SizedBox(
                      width: width,
                      height: 50,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(23),
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: dark
                                  ? const [Color(0x4A9AB8FF), Color(0x185963CE)]
                                  : const [
                                      Color(0x3972A2F5),
                                      Color(0x198CAFFF)
                                    ],
                            ),
                            border: Border.all(
                                width: .8,
                                color: dark
                                    ? const Color(0x42B9CDFF)
                                    : const Color(0x4793ACD9)),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Row(children: [
                    for (var index = 0; index < destinations.length; index++)
                      Expanded(
                        child: _Destination(
                          destination: destinations[index],
                          selected: selectedIndex == index,
                          highlight: highlight,
                          onTap: () {
                            if (index == selectedIndex) return;
                            FocusManager.instance.primaryFocus?.unfocus();
                            HapticFeedback.selectionClick();
                            onDestinationSelected(index);
                          },
                        ),
                      ),
                  ]),
                ],
              );
            }),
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
    required this.onTap,
  });

  final NavigationDestination destination;
  final bool selected;
  final Color highlight;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? highlight : AppColors.of(context).textSecondary;
    return Semantics(
      button: true,
      selected: selected,
      label: destination.tooltip ?? destination.label,
      child: InkWell(
        borderRadius: BorderRadius.circular(23),
        enableFeedback: false,
        onTap: onTap,
        child: ExcludeSemantics(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconTheme(
                data: IconThemeData(color: color, size: 22),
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
            ],
          ),
        ),
      ),
    );
  }
}
