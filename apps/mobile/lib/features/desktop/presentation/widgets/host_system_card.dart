import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/tactile_card.dart';
import '../../../../core/widgets/service_icon_resolver.dart';
import '../../data/node_overview_client.dart';
import '../../domain/system_stats.dart';
import '../../../auth/domain/server_node.dart';
import 'system_history_chart.dart';

class HostSystemCard extends StatefulWidget {
  const HostSystemCard({
    super.key,
    required this.node,
    required this.client,
    required this.visible,
    required this.transport,
    required this.syncError,
  });

  final ServerNode node;
  final NodeOverviewClient? client;
  final bool visible;
  final String transport;
  final String? syncError;

  @override
  State<HostSystemCard> createState() => _HostSystemCardState();
}

class _HostSystemCardState extends State<HostSystemCard>
    with AutomaticKeepAliveClientMixin<HostSystemCard> {
  static const interval = Duration(seconds: 3);
  late List<SystemStats> _history;
  late final AppLifecycleListener _lifecycle;
  Timer? _timer;
  bool _routeVisible = true;
  bool _foreground = true;
  bool _active = false;
  bool _expanded = true;
  bool _loading = false;
  bool _stale = false;
  int _generation = 0;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _history = widget.client?.initialStats ?? const [];
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    _lifecycle = AppLifecycleListener(onStateChange: (state) {
      _foreground = state == AppLifecycleState.resumed;
      _updatePolling();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _routeVisible = ModalRoute.isCurrentOf(context) ?? true;
    _updatePolling();
  }

  @override
  void didUpdateWidget(covariant HostSystemCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.node.id != widget.node.id ||
        !identical(oldWidget.client, widget.client)) {
      _stop();
      if (oldWidget.node.id != widget.node.id ||
          widget.client == null ||
          _history.isEmpty) {
        _history = widget.client?.initialStats ?? const [];
      }
      _stale = false;
    }
    _updatePolling();
  }

  void _updatePolling() {
    final visible =
        widget.visible && _routeVisible && _foreground && widget.client != null;
    if (visible == _active) return;
    if (!visible) {
      _stop();
      return;
    }
    _active = true;
    _timer = Timer.periodic(interval, (_) => _sample());
    if (_history.isEmpty) scheduleMicrotask(_sample);
  }

  void _stop() {
    _active = false;
    _generation++;
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _sample() async {
    if (!mounted || !_active || _loading || _timer == null) return;
    final client = widget.client;
    if (client == null) return;
    final generation = _generation;
    _loading = true;
    try {
      final sample = await client.systemStats();
      if (!mounted || generation != _generation) return;
      final last = _history.lastOrNull;
      if (!_stale &&
          sample != null &&
          last != null &&
          _history.length == SystemStats.historyLimit &&
          sample.cpuCores == last.cpuCores &&
          sample.loadAvg == last.loadAvg &&
          sample.memoryUsedBytes == last.memoryUsedBytes &&
          sample.memoryTotalBytes == last.memoryTotalBytes &&
          _history.every((value) =>
              value.cpuPercent == sample.cpuPercent &&
              value.memoryPercent == sample.memoryPercent)) {
        return;
      }
      setState(() {
        _stale = false;
        if (sample == null) {
          _history = const [];
          _timer?.cancel();
          _timer = null;
        } else {
          _history = SystemStats.append(_history, sample);
        }
      });
    } catch (_) {
      if (mounted && generation == _generation && !_stale) {
        setState(() => _stale = true);
      }
    } finally {
      _loading = false;
    }
  }

  @override
  void dispose() {
    _stop();
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final colors = AppColors.of(context);
    final connected = widget.syncError == null;
    final status = connected
        ? (dark ? colors.statusRunning : const Color(0xFF087B57))
        : colors.statusError;
    final cpu = colors.primary;
    final hue = HSLColor.fromColor(cpu).hue;
    final memory = hue >= 120 && hue < 195
        ? (dark ? const Color(0xFFC4B5FD) : const Color(0xFF7143BB))
        : dark
            ? const Color(0xFF38D9A9)
            : const Color(0xFF087C64);
    final sample = _history.lastOrNull;
    final badge = widget.node.isMock ? 'Mock 演示' : 'LAN 直连';
    return TactileCard(
      onTap:
          sample == null ? null : () => setState(() => _expanded = !_expanded),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            ServiceIcon((
              icon: Icons.dns_rounded,
              start: cpu,
              end: Color.lerp(cpu, colors.bgCanvas, .2)!,
            ), size: 35),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                  widget.node.label == widget.node.address
                      ? 'Linux 主机'
                      : widget.node.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800)),
            ),
            const SizedBox(width: 8),
            if (sample != null)
              Icon(_expanded ? Icons.expand_less : Icons.expand_more,
                  color: colors.textSecondary, size: 18),
            Tooltip(
              message: widget.transport.isEmpty ? badge : widget.transport,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(30),
                  color: (dark ? Colors.white : colors.primary)
                      .withValues(alpha: .08),
                  border: Border.all(
                      color: (dark ? Colors.white : colors.primary)
                          .withValues(alpha: .1)),
                ),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  child: Text(badge,
                      maxLines: 1,
                      style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: colors.primary)),
                ),
              ),
            ),
          ]),
          const SizedBox(height: 9),
          Row(children: [
            Icon(Icons.circle, size: 8, color: status),
            const SizedBox(width: 4),
            Text(connected ? '已连接' : '同步失败',
                style: TextStyle(
                    color: status, fontSize: 12, fontWeight: FontWeight.w600)),
            if (sample != null || _stale) ...[
              const Spacer(),
              Text(_stale ? '数据暂未更新' : 'Linux 实时运行',
                  style: TextStyle(color: colors.textSecondary, fontSize: 11)),
            ],
          ]),
          if (widget.syncError case final message?)
            Text(message, style: TextStyle(color: colors.textSecondary)),
          if (sample != null && _expanded) ...[
            const SizedBox(height: 13),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                  child: _Metric(
                label: 'CPU 占用',
                percent: sample.cpuPercent,
                color: cpu,
                detail:
                    '${sample.cpuCores} 核 · 负载 ${sample.loadAvg.toStringAsFixed(2)}',
              )),
              const SizedBox(width: 8),
              Expanded(
                  child: _Metric(
                label: '内存占用',
                percent: sample.memoryPercent,
                color: memory,
                detail:
                    '${_gb(sample.memoryUsedBytes)} / ${_gb(sample.memoryTotalBytes)} GB',
              )),
            ]),
            const SizedBox(height: 12),
            SystemHistoryChart(samples: _history, cpu: cpu, memory: memory),
            const SizedBox(height: 5),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text('每 3 秒采样',
                  style: TextStyle(fontSize: 10, color: colors.textSecondary)),
              Text('最近 ${_history.length} 点',
                  style: TextStyle(fontSize: 10, color: colors.textSecondary)),
            ]),
          ],
        ]),
      ),
    );
  }

  String _gb(int bytes) => (bytes / (1024 * 1024 * 1024)).toStringAsFixed(1);
}

class _Metric extends StatelessWidget {
  const _Metric(
      {required this.label,
      required this.percent,
      required this.color,
      required this.detail});
  final String label, detail;
  final double percent;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final reading = percent > 85
        ? colors.statusError
        : percent > 70
            ? colors.statusWarning
            : colors.textPrimary;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: .085),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.circle, color: color, size: 7),
            const SizedBox(width: 5),
            Flexible(
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: colors.textSecondary,
                        fontSize: 11,
                        fontWeight: FontWeight.w600))),
          ]),
          const SizedBox(height: 4),
          RepaintBoundary(
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: percent),
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 280),
              curve: Curves.easeOutCubic,
              builder: (context, value, _) => Text(
                '${value.toStringAsFixed(1)}%',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: reading,
                  fontSize: 24,
                  height: 1.1,
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          LinearProgressIndicator(
              value: (percent / 100).clamp(0, 1),
              minHeight: 4,
              borderRadius: BorderRadius.circular(4),
              color: percent > 70 ? reading : color,
              backgroundColor: color.withValues(alpha: .13)),
          const SizedBox(height: 7),
          Text(detail,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: colors.textSecondary,
                  fontSize: 10,
                  fontFeatures: const [FontFeature.tabularFigures()])),
        ]),
      ),
    );
  }
}
