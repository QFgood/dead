import 'package:material_ui/material_ui.dart';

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
    duration: const Duration(milliseconds: 150),
    value: 1,
  );
  static const _opaque = AlwaysStoppedAnimation<double>(1);
  late final _fade = _controller.drive(CurveTween(curve: Curves.easeOutCubic));

  @override
  void didUpdateWidget(covariant FadeIndexedStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index == widget.index) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
      return;
    }
    _controller.forward(from: 0).then((_) {
      if (mounted && _controller.isCompleted) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IndexedStack(
        index: widget.index,
        children: [
          for (final (index, page) in widget.children.indexed)
            TickerMode(
              enabled: index == widget.index,
              child: HeroMode(
                enabled: index == widget.index,
                child: FadeTransition(
                  opacity: index == widget.index && _controller.isAnimating
                      ? _fade
                      : _opaque,
                  child: RepaintBoundary(child: page),
                ),
              ),
            ),
        ],
      );
}

EdgeInsets shellListPadding(BuildContext context, {double top = 16}) =>
    EdgeInsets.fromLTRB(16, top, 16, 16 + MediaQuery.paddingOf(context).bottom);
