import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../domain/system_stats.dart';

class SystemHistoryChart extends StatefulWidget {
  const SystemHistoryChart({
    super.key,
    required this.samples,
    required this.cpu,
    required this.memory,
  });

  final List<SystemStats> samples;
  final Color cpu, memory;

  @override
  State<SystemHistoryChart> createState() => _SystemHistoryChartState();
}

class _SystemHistoryChartState extends State<SystemHistoryChart> {
  List<SystemStats> _previous = const [];
  int _revision = 0;

  @override
  void didUpdateWidget(covariant SystemHistoryChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.samples, oldWidget.samples)) {
      _previous = oldWidget.samples;
      _revision++;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final motion = MediaQuery.disableAnimationsOf(context) || _previous.isEmpty
        ? Duration.zero
        : const Duration(milliseconds: 460);
    return Semantics(
      label: 'CPU 和内存曲线，最近 ${widget.samples.length} 个采样点',
      child: RepaintBoundary(
        child: SizedBox(
          height: 92,
          width: double.infinity,
          child: TweenAnimationBuilder<double>(
            key: ValueKey(_revision),
            tween: Tween(begin: motion == Duration.zero ? 1 : 0, end: 1),
            duration: motion,
            curve: Curves.easeOutCubic,
            builder: (context, blend, _) => CustomPaint(
              painter: _HistoryPainter(
                samples: widget.samples,
                previous: _previous,
                blend: blend,
                cpu: widget.cpu,
                memory: widget.memory,
                grid: colors.onSurface.withValues(alpha: .09),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HistoryPainter extends CustomPainter {
  const _HistoryPainter({
    required this.samples,
    required this.previous,
    required this.blend,
    required this.cpu,
    required this.memory,
    required this.grid,
  });

  final List<SystemStats> samples, previous;
  final double blend;
  final Color cpu, memory, grid;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = (Offset.zero & size).deflate(2);
    final line = Paint()
      ..color = grid
      ..strokeWidth = .75;
    for (var i = 0; i <= 4; i++) {
      final y = rect.top + rect.height * i / 4;
      canvas.drawLine(Offset(rect.left, y), Offset(rect.right, y), line);
    }

    if (samples.isEmpty) return;
    _drawSeries(canvas, rect, memory, (stat) => stat.memoryPercent);
    _drawSeries(canvas, rect, cpu, (stat) => stat.cpuPercent);
  }

  void _drawSeries(Canvas canvas, Rect rect, Color color,
      double Function(SystemStats) value) {
    final dx = rect.width / (SystemStats.historyLimit - 1);
    final points = List.generate(samples.length, (index) {
      final current = value(samples[index]);
      // Align the previous sample at the same horizontal position.
      final oldIndex = index + previous.length - samples.length;
      final old = oldIndex >= 0 && oldIndex < previous.length
          ? value(previous[oldIndex])
          : current;
      final percent = (old + (current - old) * blend).clamp(0, 100);
      return Offset(rect.right - (samples.length - 1 - index) * dx,
          rect.bottom - percent * rect.height / 100);
    });
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      final from = points[i - 1];
      final to = points[i];
      final mid = (from.dx + to.dx) / 2;
      path.cubicTo(mid, from.dy, mid, to.dy, to.dx, to.dy);
    }
    final area = Path.from(path)
      ..lineTo(points.last.dx, rect.bottom)
      ..lineTo(points.first.dx, rect.bottom)
      ..close();
    canvas.drawPath(
        area,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              color.withValues(alpha: .27),
              color.withValues(alpha: .018)
            ],
          ).createShader(rect));
    canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..strokeWidth = 1.7
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke);
    canvas.drawCircle(points.last, 2.2, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _HistoryPainter old) =>
      !listEquals(samples, old.samples) ||
      !listEquals(previous, old.previous) ||
      blend != old.blend ||
      grid != old.grid ||
      cpu != old.cpu ||
      memory != old.memory;
}
