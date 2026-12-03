import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

class AmbientGlassBackground extends StatefulWidget {
  const AmbientGlassBackground({super.key, required this.child});

  final Widget child;

  @override
  State<AmbientGlassBackground> createState() => _AmbientGlassBackgroundState();
}

class _AmbientGlassBackgroundState extends State<AmbientGlassBackground>
    with SingleTickerProviderStateMixin {
  late final _breath =
      AnimationController(vsync: this, duration: const Duration(seconds: 12));

  bool get _dark => Theme.of(context).brightness == Brightness.dark;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_dark && !MediaQuery.disableAnimationsOf(context)) {
      if (!_breath.isAnimating) _breath.repeat();
    } else {
      _breath.stop();
    }
  }

  @override
  void dispose() {
    _breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.of(context).bgCanvas,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (_dark)
            Positioned.fill(
              child: IgnorePointer(
                child: RepaintBoundary(
                  child: CustomPaint(painter: _AmbientGlow(_breath)),
                ),
              ),
            ),
          widget.child,
        ],
      ),
    );
  }
}

class _AmbientGlow extends CustomPainter {
  _AmbientGlow(this.breath) : super(repaint: breath);

  final Animation<double> breath;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final wave = math.sin(breath.value * math.pi * 2);
    final base = Offset.zero & size;
    void glow(Offset center, double radius, Color color) {
      canvas.drawRect(
        base,
        Paint()
          ..shader = RadialGradient(
            colors: [color, color.withValues(alpha: 0)],
            stops: const [.05, 1],
          ).createShader(Rect.fromCircle(center: center, radius: radius)),
      );
    }

    glow(
        Offset(size.width * (.13 + .035 * wave), size.height * .18),
        size.shortestSide * 1.08,
        const Color(0xFF2F52A0).withValues(alpha: .32 + .04 * wave));
    glow(
        Offset(size.width * (.98 - .008 * wave), size.height * .48),
        size.shortestSide * 1.16,
        const Color(0xFF7552BF).withValues(alpha: .26 - .04 * wave));
  }

  @override
  bool shouldRepaint(_AmbientGlow oldDelegate) => oldDelegate.breath != breath;
}
