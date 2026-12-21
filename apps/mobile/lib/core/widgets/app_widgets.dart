import 'package:dockdesk/core/widgets/dock_button.dart';
import 'package:material_ui/material_ui.dart';

import '../module/bound_docker_app.dart';
import '../network/network_exceptions.dart';
import '../theme/app_colors.dart';

void showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

void showFailure(BuildContext context, Object failure) =>
    showMessage(context, NetworkException.describe(failure));

Future<bool> confirmAction(BuildContext context, String title, String body,
        {String action = '确认', bool destructive = false}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) =>
          AlertDialog(title: Text(title), content: Text(body), actions: [
        DockTextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消')),
        DockPrimaryButton(destructive: destructive,
            onPressed: () => Navigator.pop(context, true), child: Text(action)),
      ]),
    ) ??
    false;

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.trailing});
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 12),
        child: Row(children: [
          Expanded(
              child:
                  Text(title, style: Theme.of(context).textTheme.titleMedium)),
          if (trailing != null) trailing!,
        ]),
      );
}

class StatusLabel extends StatelessWidget {
  const StatusLabel(this.status, {super.key});
  final DockerStackStatus status;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final color = switch (status) {
      DockerStackStatus.running => colors.statusRunning,
      DockerStackStatus.exited => colors.statusError,
      DockerStackStatus.created ||
      DockerStackStatus.draft =>
        colors.statusWarning,
      DockerStackStatus.unknown => colors.textSecondary,
    };
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(Icons.circle, color: color, size: 8),
      const SizedBox(width: 5),
      Flexible(
          child:
              Text(status.label, maxLines: 1, overflow: TextOverflow.ellipsis)),
    ]);
  }
}

class AppGlyph extends StatelessWidget {
  const AppGlyph(this.icon, this.color, {super.key, this.size = 48});
  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        height: size,
        width: size,
        decoration: BoxDecoration(
            color: color.withValues(alpha: .14),
            borderRadius: BorderRadius.circular(18)),
        child: Icon(icon, color: color, size: size * .5),
      );
}

/// Compact circular control for trailing app bar actions.
class AppBarAction extends StatelessWidget {
  const AppBarAction({
    super.key,
    required this.tooltip,
    required this.onPressed,
    required this.icon,
  });

  final String tooltip;
  final VoidCallback? onPressed;
  final Widget icon;

  static ButtonStyle styleOf(BuildContext context) {
    final colors = AppColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return IconButton.styleFrom(
      fixedSize: const Size.square(44),
      iconSize: 19,
      padding: EdgeInsets.zero,
      foregroundColor: colors.textPrimary,
      backgroundColor: colors.bgSurface.withValues(alpha: .15),
      disabledBackgroundColor: colors.bgSurface.withValues(alpha: .25),
      disabledForegroundColor: colors.textSecondary,
      side: BorderSide(
        color: dark ? const Color(0x1AFFFFFF) : colors.borderSubtle,
      ),
      shape: const CircleBorder(),
    );
  }

  @override
  Widget build(BuildContext context) => DockIconButton(glass: true,
        style: styleOf(context),
        tooltip: tooltip,
        onPressed: onPressed,
        icon: icon,
      );
}

class ListEndBadge extends StatelessWidget {
  const ListEndBadge({super.key, required this.child});
  const ListEndBadge.chevron({super.key})
      : child = const Icon(Icons.chevron_right_rounded, size: 17);

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
      width: child is Icon ? 26 : null,
      padding: child is Icon
          ? EdgeInsets.zero
          : const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF0A0A0C) : colors.bgCanvas,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: IconTheme.merge(
            data: IconThemeData(color: colors.textSecondary),
            child: DefaultTextStyle.merge(
              style: TextStyle(
                color: colors.textSecondary,
                fontSize: 11,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
              child: child,
            ),
          )),
    );
  }
}
