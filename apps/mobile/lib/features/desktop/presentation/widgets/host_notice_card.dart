import 'package:dockdesk/core/widgets/dock_button.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/semantics.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/service_icon_resolver.dart';
import '../../../../core/widgets/tactile_card.dart';
import '../../domain/host_notice.dart';

class HostNoticeCard extends StatefulWidget {
  const HostNoticeCard({
    super.key,
    required this.notice,
    required this.sourceLabel,
    required this.unread,
    required this.onOpen,
    required this.onRead,
    required this.onDelete,
  });

  final HostNotice notice;
  final String sourceLabel;
  final bool unread;
  final VoidCallback onOpen, onRead, onDelete;

  @override
  State<HostNoticeCard> createState() => _HostNoticeCardState();
}

class _HostNoticeCardState extends State<HostNoticeCard> {
  static const _actionsWidth = 132.0;
  double _offset = 0;
  bool _dragging = false;

  void _settle(double velocity) {
    setState(() {
      _dragging = false;
      _offset =
          velocity < -220 || (velocity <= 220 && _offset < -_actionsWidth / 2)
              ? -_actionsWidth
              : 0;
    });
  }

  void _read() {
    _settle(500);
    widget.onRead();
  }

  void _open() {
    if (_offset != 0) {
      _settle(500);
    } else {
      widget.onOpen();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final theme = Theme.of(context);
    final notice = widget.notice;
    final severity = switch (notice.level) {
      'error' => (Icons.error_outline, theme.colorScheme.error, '错误'),
      'warning' => (Icons.warning_amber_rounded, Colors.orange, '警告'),
      'success' => (Icons.check_circle_outline, Colors.green, '成功'),
      _ => null,
    };
    final system = notice.source == 'system';
    final style = system
        ? (
            icon: Icons.monitor_heart_rounded,
            start: const Color(0xFF285AD6),
            end: const Color(0xFF269D9F)
          )
        : ServiceIconResolver.resolve(notice.source);
    final duration = _dragging || MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 170);

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: GestureDetector(
        onHorizontalDragStart: (_) => setState(() => _dragging = true),
        onHorizontalDragUpdate: (details) => setState(() {
          _offset = (_offset + details.delta.dx).clamp(-_actionsWidth, 0);
        }),
        onHorizontalDragEnd: (details) => _settle(details.primaryVelocity ?? 0),
        onHorizontalDragCancel: () => _settle(0),
        child: Stack(children: [
          if (_offset < 0)
            Positioned.fill(
                child: Align(
              alignment: Alignment.centerRight,
              child: SizedBox(
                width: _actionsWidth,
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                          child: _NoticeAction(
                        color: theme.brightness == Brightness.dark
                            ? const Color(0xFF2554A9)
                            : const Color(0xFF275BC1),
                        icon: Icons.done_rounded,
                        label: '标为已读',
                        onTap: _read,
                      )),
                      Expanded(
                          child: _NoticeAction(
                        color: const Color(0xFFB92E45),
                        icon: Icons.delete_outline,
                        label: '删除',
                        onTap: widget.onDelete,
                      )),
                    ]),
              ),
            )),
          AnimatedContainer(
            duration: duration,
            curve: Curves.easeOutCubic,
            transform: Matrix4.translationValues(_offset, 0, 0),
            child: Semantics(
              customSemanticsActions: {
                if (widget.unread)
                  const CustomSemanticsAction(label: '标为已读'): _read,
                const CustomSemanticsAction(label: '删除通知'): widget.onDelete,
              },
              child: TactileCard(
                onTap: _open,
                child: Padding(
                  padding: const EdgeInsets.all(13),
                  child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ServiceIcon(style, size: 37),
                        const SizedBox(width: 11),
                        Expanded(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                              Row(children: [
                                Expanded(
                                    child: Text(widget.sourceLabel,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                            color: colors.textSecondary,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600))),
                                if (severity != null) ...[
                                  Icon(severity.$1,
                                      size: 15,
                                      color: severity.$2,
                                      semanticLabel: severity.$3),
                                  const SizedBox(width: 5),
                                ],
                                Text(_relativeTime(notice.createdAt),
                                    style: TextStyle(
                                        color: colors.textSecondary,
                                        fontSize: 10)),
                                if (widget.unread) ...[
                                  const SizedBox(width: 7),
                                  Semantics(
                                      label: '未读',
                                      child: Icon(Icons.circle,
                                          size: 7, color: colors.primary)),
                                ],
                              ]),
                              const SizedBox(height: 4),
                              Text(notice.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w700)),
                              if (notice.summary.trim().isNotEmpty) ...[
                                const SizedBox(height: 3),
                                Text(notice.summary,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                        color: colors.textSecondary)),
                              ],
                            ])),
                      ]),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  String _relativeTime(DateTime time) {
    final age = DateTime.now().difference(time);
    if (age.inMinutes < 1) return '刚刚';
    if (age.inHours < 1) return '${age.inMinutes} 分钟前';
    if (age.inDays < 1) return '${age.inHours} 小时前';
    return '${age.inDays} 天前';
  }
}

class _NoticeAction extends StatelessWidget {
  const _NoticeAction(
      {required this.color,
      required this.icon,
      required this.label,
      required this.onTap});
  final Color color;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: color,
        child: DockTapSurface(destructive: icon == Icons.delete_outline,
          onTap: onTap,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, size: 20, color: Colors.white),
            const SizedBox(height: 5),
            Text(label,
                style: const TextStyle(color: Colors.white, fontSize: 11)),
          ]),
        ),
      );
}
