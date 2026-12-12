import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

class SurfaceCard extends StatelessWidget {
  const SurfaceCard({super.key, required this.child, this.pressed = false});

  final Widget child;
  final bool pressed;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Material(
      color: pressed ? colors.bgSurfaceElevated : colors.bgSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: colors.borderSubtle),
      ),
      borderOnForeground: true,
      clipBehavior: Clip.hardEdge,
      child: child,
    );
  }
}
