import 'package:flutter/material.dart';

class PulsingDot extends StatefulWidget {
  const PulsingDot({super.key, required this.color, this.pulsing = true});
  final Color color;
  final bool pulsing;

  @override
  State<PulsingDot> createState() => _PulsingDotState();
}

class _PulsingDotState extends State<PulsingDot>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );

  void _update() {
    final active = widget.pulsing &&
        TickerMode.of(context) &&
        !MediaQuery.disableAnimationsOf(context);
    if (active && !_controller.isAnimating) _controller.repeat(reverse: true);
    if (!active) _controller.stop();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _update();
  }

  @override
  void didUpdateWidget(covariant PulsingDot oldWidget) {
    super.didUpdateWidget(oldWidget);
    _update();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: SizedBox.square(
          dimension: 16,
          child: Stack(alignment: Alignment.center, children: [
            AnimatedBuilder(
              animation: _controller,
              builder: (context, child) {
                final pulse = Curves.easeInOut.transform(_controller.value);
                return Transform.scale(
                  scale: 1 + pulse * .45,
                  child: Opacity(opacity: .24 - pulse * .12, child: child),
                );
              },
              child: DecoratedBox(
                decoration:
                    BoxDecoration(color: widget.color, shape: BoxShape.circle),
                child: const SizedBox.square(dimension: 11),
              ),
            ),
            DecoratedBox(
              decoration:
                  BoxDecoration(color: widget.color, shape: BoxShape.circle),
              child: const SizedBox.square(dimension: 7),
            ),
          ]),
        ),
      );
}
