import 'package:material_ui/material_ui.dart';
import 'dock_button.dart';

import 'surface_card.dart';

class TactileCard extends StatelessWidget {
  const TactileCard({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.surface = true,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool surface;

  @override
  Widget build(BuildContext context) {
    final interactive = onTap != null || onLongPress != null;
    final content = interactive
        ? InkWell(
            enableFeedback: false,
            highlightColor: Colors.transparent,
            splashFactory: NoSplash.splashFactory,
            borderRadius: BorderRadius.circular(22),
            onTap: dockAction(onTap),
            onLongPress: dockAction(onLongPress),
            child: child,
          )
        : child;
    final card = surface ? SurfaceCard(child: content) : content;
    if (!interactive) return card;
    return SpringPressWrapper(
      radius: 22,
      pressedScale: .97,
      rim: false,
      delay: const Duration(milliseconds: 60),
      child: card,
    );
  }
}
