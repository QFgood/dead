import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

class LiquidGlassCard extends StatelessWidget {
  const LiquidGlassCard({
    super.key,
    required this.child,
    this.radius = 20,
    this.sigma = 22,
    this.floating = false,
  });

  final Widget child;
  final double radius, sigma;
  final bool floating;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final corners = BorderRadius.circular(radius);
    final tint = dark
        ? floating
            ? const [Color(0xCB222D43), Color(0xCD131B2C)]
            : const [Color(0x14FFFFFF), Color(0x08FFFFFF)]
        : floating
            ? const [Color(0xEEFFFFFF), Color(0xDBF0F5FF)]
            : const [Color(0xCAFFFFFF), Color(0x81FFFFFF)];
    final highlights = dark
        ? const [Color(0x38FFFFFF), Color(0x0DFFFFFF), Color(0x1FFFFFFF)]
        : const [Colors.white, Color(0x6695ABCD), Color(0x99FFFFFF)];
    return RepaintBoundary(
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: corners,
          boxShadow: floating
              ? const [
                  BoxShadow(
                      color: Color(0x32000000),
                      offset: Offset(0, 8),
                      blurRadius: 24)
                ]
              : null,
        ),
        child: ClipRRect(
          borderRadius: corners,
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
            child: CustomPaint(
              foregroundPainter: _GlassEdge(corners, highlights),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: tint,
                  ),
                ),
                child: Material(type: MaterialType.transparency, child: child),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GlassEdge extends CustomPainter {
  const _GlassEdge(this.corners, this.colors);

  final BorderRadius corners;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: colors,
        stops: const [0, .58, 1],
      ).createShader(rect);
    canvas.drawRRect(corners.toRRect(rect).deflate(.5), stroke);
  }

  @override
  bool shouldRepaint(_GlassEdge oldDelegate) =>
      corners != oldDelegate.corners || colors != oldDelegate.colors;
}
