import 'package:flutter/material.dart';

import '../module/bound_docker_app.dart';
import '../network/network_exceptions.dart';
import '../theme/app_colors.dart';

void showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

void showFailure(BuildContext context, Object failure) =>
    showMessage(context, NetworkException.describe(failure));

Future<bool> confirmAction(BuildContext context, String title, String body,
        {String action = '确认'}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) =>
          AlertDialog(title: Text(title), content: Text(body), actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消')),
        FilledButton(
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
        padding: const EdgeInsets.only(top: 16, bottom: 10),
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
