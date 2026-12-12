import 'package:flutter/material.dart';

/// Keeps inactive pages mounted and silences their tickers.
class FadeIndexedStack extends StatefulWidget {
  const FadeIndexedStack(
      {super.key, required this.index, required this.children});
  final int index;
  final List<Widget> children;

  @override
  State<FadeIndexedStack> createState() => _FadeIndexedStackState();
}

class _FadeIndexedStackState extends State<FadeIndexedStack>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
    value: 1,
  );
  int? _outgoing;
  late final _opacity = _controller.drive(
      CurveTween(curve: const Interval(.3, 1, curve: Curves.easeOutCubic)));
  late final _exit = _controller
      .drive(CurveTween(curve: const Interval(0, .3)))
      .drive(Tween(begin: 1.0, end: 0.0));
  late final _scale = _opacity.drive(Tween(begin: .97, end: 1.0));

  @override
  void didUpdateWidget(covariant FadeIndexedStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _outgoing = null;
        _controller.value = 1;
      } else {
        _outgoing = oldWidget.index;
        _controller.forward(from: 0).then((_) {
          if (mounted && _controller.isCompleted) {
            setState(() => _outgoing = null);
          }
        });
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        for (var i = 0; i < widget.children.length; i++)
          Offstage(
              offstage: i != widget.index && i != _outgoing,
              child: IgnorePointer(
                  ignoring: i != widget.index,
                  child: ExcludeSemantics(
                      excluding: i != widget.index,
                      child: TickerMode(
                          enabled: i == widget.index,
                          child: HeroMode(
                              enabled: i == widget.index,
                              child: FadeTransition(
                                  opacity: i == widget.index ? _opacity : _exit,
                                  child: ScaleTransition(
                                      scale: i == widget.index
                                          ? _scale
                                          : const AlwaysStoppedAnimation(1.0),
                                      child: widget.children[i])))))))
      ]);
}

class StaggeredEntrance extends StatelessWidget {
  const StaggeredEntrance(
      {super.key, required this.index, required this.child});
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (index >= 6 || MediaQuery.disableAnimationsOf(context)) return child;
    final delay = index * 24;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 230 + delay),
      curve: Interval(delay / (230 + delay), 1, curve: Curves.easeOutCubic),
      child: child,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
            offset: Offset(0, 8 * (1 - value)), child: child),
      ),
    );
  }
}

EdgeInsets shellListPadding(BuildContext context, {double top = 16}) =>
    EdgeInsets.fromLTRB(16, top, 16, 16 + MediaQuery.paddingOf(context).bottom);
