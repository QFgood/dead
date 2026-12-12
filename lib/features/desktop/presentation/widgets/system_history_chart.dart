import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/system_stats.dart';

class SystemHistoryChart extends StatelessWidget {
  const SystemHistoryChart({
    super.key,
    required this.samples,
    required this.cpu,
    required this.memory,
  });

  final List<SystemStats> samples;
  final Color cpu, memory;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      label: 'CPU 和内存曲线，最近 ${samples.length} 个采样点',
      child: RepaintBoundary(
        child: SizedBox(
          height: 92,
          width: double.infinity,
          child: CustomPaint(
            painter: _HistoryPainter(
              samples: samples,
              cpu: cpu,
              memory: memory,
              grid: colors.onSurface.withValues(alpha: .09),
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
    required this.cpu,
    required this.memory,
    required this.grid,
  });

  final List<SystemStats> samples;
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
    final dx =
        rect.width / (samples.length - 1).clamp(1, SystemStats.historyLimit);
    final points = List.generate(samples.length, (index) {
      final percent = value(samples[index]).clamp(0, 100);
      return Offset(rect.right - (samples.length - 1 - index) * dx,
          rect.bottom - percent * rect.height / 100);
    });
    // A single reading is a level, not a fabricated sample history.
    if (points.length == 1) {
      points.insert(0, Offset(rect.left, points.first.dy));
    }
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
      grid != old.grid ||
      cpu != old.cpu ||
      memory != old.memory;
}
