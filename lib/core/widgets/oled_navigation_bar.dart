import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';
import 'spring_segmented_control.dart';

class OledNavigationBar extends StatefulWidget {
  const OledNavigationBar({
    super.key,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.destinations,
  });

  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final List<NavigationDestination> destinations;

  @override
  State<OledNavigationBar> createState() => _OledNavigationBarState();
}

class _OledNavigationBarState extends State<OledNavigationBar>
    with SingleTickerProviderStateMixin {
  static const _height = 64.0;
  static const _borderRadius = BorderRadius.all(Radius.circular(32));

  final _position = ValueNotifier(Offset.zero);
  late final _opacity = AnimationController(vsync: this);

  int? _pointer;
  int? _previewIndex;

  @override
  void dispose() {
    _opacity.dispose();
    _position.dispose();
    super.dispose();
  }

  int _track(Offset position, double width) {
    final x = position.dx.clamp(0.0, width);
    final y = position.dy.clamp(0.0, _height);
    _position.value = Offset(x, y);
    final count = widget.destinations.length;
    return (x / width * count).floor().clamp(0, count - 1);
  }

  void _preview(int index) {
    if (index == (_previewIndex ?? widget.selectedIndex)) return;
    HapticFeedback.selectionClick();
    setState(() => _previewIndex = index);
  }

  void _select(int index) {
    if (index == widget.selectedIndex) return;
    FocusManager.instance.primaryFocus?.unfocus();
    widget.onDestinationSelected(index);
  }

  void _activate(int index) {
    if (_pointer != null || index == widget.selectedIndex) return;
    HapticFeedback.selectionClick();
    _select(index);
  }

  void _fadeTo(double target, Duration duration) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _opacity.value = target;
    } else {
      _opacity.animateTo(target, duration: duration, curve: Curves.easeOut);
    }
  }

  void _finish([int? index]) {
    if (index != null && index != (_previewIndex ?? widget.selectedIndex)) {
      HapticFeedback.selectionClick();
    }
    _pointer = null;
    if (_previewIndex != null) setState(() => _previewIndex = null);
    _fadeTo(0, const Duration(milliseconds: 220));
    if (index != null) _select(index);
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final colors = AppColors.of(context);
    final highlight = colors.primary;
    final inactiveIcon = dark ? const Color(0xFFD1D5DB) : colors.textSecondary;
    final inactiveText = dark ? const Color(0xFF8E8E93) : colors.textSecondary;
    return RepaintBoundary(
        child: SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: ClipRRect(
        clipBehavior: Clip.hardEdge,
        key: const ValueKey('oled-dock-surface'),
        borderRadius: _borderRadius,
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            borderRadius: _borderRadius,
            border: Border.all(
              color: dark ? const Color(0x1FFFFFFF) : colors.borderSubtle,
            ),
          ),
          child: ColoredBox(
            color: dark ? const Color(0xFF141416) : colors.bgSurface,
            child: SizedBox(
              height: _height,
              child: LayoutBuilder(builder: (context, constraints) {
                final width = constraints.maxWidth;
                return Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (event) {
                    if (_pointer != null ||
                        event.buttons != kPrimaryButton ||
                        widget.destinations.isEmpty ||
                        width <= 0) {
                      return;
                    }
                    _pointer = event.pointer;
                    _preview(_track(event.localPosition, width));
                    _fadeTo(1, const Duration(milliseconds: 100));
                  },
                  onPointerMove: (event) {
                    if (event.pointer == _pointer) {
                      _preview(_track(event.localPosition, width));
                    }
                  },
                  onPointerUp: (event) {
                    if (event.pointer == _pointer) {
                      _finish(_track(event.localPosition, width));
                    }
                  },
                  onPointerCancel: (event) {
                    if (event.pointer == _pointer) _finish();
                  },
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 5, vertical: 6),
                          child: SlidingPill(
                              index: _previewIndex ?? widget.selectedIndex,
                              count: widget.destinations.length,
                              color: highlight.withValues(alpha: .14))),
                      RepaintBoundary(
                        child: CustomPaint(
                            painter: _TouchGlowPainter(
                                _position, _opacity, highlight)),
                      ),
                      Row(children: [
                        for (var index = 0;
                            index < widget.destinations.length;
                            index++)
                          Expanded(
                            child: _Destination(
                              destination: widget.destinations[index],
                              selected: widget.selectedIndex == index,
                              highlighted:
                                  (_previewIndex ?? widget.selectedIndex) ==
                                      index,
                              highlight: highlight,
                              inactiveIcon: inactiveIcon,
                              inactiveText: inactiveText,
                              onActivate: () => _activate(index),
                            ),
                          ),
                      ]),
                    ],
                  ),
                );
              }),
            ),
          ),
        ),
      ),
    ));
  }
}

class _TouchGlowPainter extends CustomPainter {
  _TouchGlowPainter(this.position, this.opacity, this.color)
      : super(repaint: Listenable.merge([position, opacity]));

  final ValueListenable<Offset> position;
  final Animation<double> opacity;
  final Color color;

  static const _radius = 64.0;
  final _paint = Paint();
  double? _lastAlpha;

  @override
  void paint(Canvas canvas, Size size) {
    final alpha = opacity.value;
    if (alpha == 0) return;
    final center = position.value;
    if (_lastAlpha != alpha) {
      _lastAlpha = alpha;
      _paint.shader = RadialGradient(
        colors: [
          color.withValues(alpha: .55 * alpha),
          color.withValues(alpha: .25 * alpha),
          color.withValues(alpha: 0),
        ],
        stops: const [0, .48, 1],
      ).createShader(Rect.fromCircle(center: Offset.zero, radius: _radius));
    }
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.drawCircle(Offset.zero, _radius, _paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _TouchGlowPainter oldDelegate) =>
      color != oldDelegate.color ||
      position != oldDelegate.position ||
      opacity != oldDelegate.opacity;
}

class _Destination extends StatefulWidget {
  const _Destination({
    required this.destination,
    required this.selected,
    required this.highlighted,
    required this.highlight,
    required this.inactiveIcon,
    required this.inactiveText,
    required this.onActivate,
  });

  final NavigationDestination destination;
  final bool selected, highlighted;
  final Color highlight, inactiveIcon, inactiveText;
  final VoidCallback onActivate;

  @override
  State<_Destination> createState() => _DestinationState();
}

class _DestinationState extends State<_Destination> {
  bool _showFocus = false;

  @override
  Widget build(BuildContext context) {
    final destination = widget.destination;
    return Semantics(
      button: true,
      selected: widget.selected,
      label: destination.tooltip ?? destination.label,
      onTap: widget.onActivate,
      child: FocusableActionDetector(
        onShowFocusHighlight: (value) => setState(() => _showFocus = value),
        mouseCursor: SystemMouseCursors.click,
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) => widget.onActivate(),
          ),
          ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
            onInvoke: (_) => widget.onActivate(),
          ),
        },
        child: ExcludeSemantics(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              TweenAnimationBuilder<double>(
                  tween: Tween(end: widget.selected ? 1.0 : 0.0),
                  duration: MediaQuery.disableAnimationsOf(context) ||
                          !widget.selected
                      ? Duration.zero
                      : const Duration(milliseconds: 180),
                  builder: (_, value, child) => Transform.scale(
                      scale: 1 + .14 * 4 * value * (1 - value), child: child),
                  child: IconTheme(
                    data: IconThemeData(
                      color: widget.highlighted
                          ? widget.highlight
                          : widget.inactiveIcon,
                      size: 22,
                    ),
                    child: widget.highlighted
                        ? destination.selectedIcon ?? destination.icon
                        : destination.icon,
                  )),
              const SizedBox(height: 3),
              Text(
                destination.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: widget.highlighted
                      ? widget.highlight
                      : widget.inactiveText,
                  fontSize: 11,
                  fontWeight:
                      widget.highlighted ? FontWeight.w700 : FontWeight.w500,
                  decoration: _showFocus ? TextDecoration.underline : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
