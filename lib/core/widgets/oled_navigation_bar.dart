import 'dart:ui' show ImageFilter;
import 'package:flutter/physics.dart';
import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';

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
    with TickerProviderStateMixin {
  late final _position = AnimationController.unbounded(
      vsync: this, value: widget.selectedIndex.toDouble());
  late final _stretch = AnimationController.unbounded(vsync: this);
  late final _motion = Listenable.merge([_position, _stretch]);
  static const _spring =
      SpringDescription(mass: 1, stiffness: 460, damping: 36);
  static final _blur = ImageFilter.blur(sigmaX: 16, sigmaY: 16);
  int? _pointer;
  int? _preview;

  @override
  void dispose() {
    _position.dispose();
    _stretch.dispose();
    super.dispose();
  }

  void _settle(AnimationController controller, double target) {
    if (MediaQuery.disableAnimationsOf(context) ||
        (controller.value - target).abs() < .001) {
      controller.value = target;
      return;
    }
    controller
        .animateWith(SpringSimulation(_spring, controller.value, target, 0))
        .then((_) {
      if (mounted) controller.value = target;
    });
  }

  @override
  void didUpdateWidget(OledNavigationBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_pointer == null && oldWidget.selectedIndex != widget.selectedIndex) {
      _settle(_position, widget.selectedIndex.toDouble());
    }
  }

  void _track(PointerEvent event, double slot) {
    final position = (event.localPosition.dx / slot - .5)
        .clamp(0.0, widget.destinations.length - 1.0);
    _position.value = position;
    final index = position.round();
    if (index != (_preview ?? widget.selectedIndex)) {
      HapticFeedback.selectionClick();
    }
    _preview = index;
  }

  void _release(bool commit) {
    final index = commit ? _preview! : widget.selectedIndex;
    _pointer = null;
    _preview = null;
    _settle(_stretch, 0);
    _settle(_position, index.toDouble());
    if (index != widget.selectedIndex) {
      FocusManager.instance.primaryFocus?.unfocus();
      widget.onDestinationSelected(index);
    }
  }

  Widget _items(BuildContext context, bool active) {
    final colors = AppColors.of(context);
    final row = Row(children: [
      for (final (index, destination) in widget.destinations.indexed)
        Expanded(
            child: _Destination(
                destination: destination,
                active: active,
                selected: index == widget.selectedIndex,
                onActivate: () {
                  if (index == widget.selectedIndex || _pointer != null) return;
                  HapticFeedback.selectionClick();
                  FocusManager.instance.primaryFocus?.unfocus();
                  widget.onDestinationSelected(index);
                },
                colors: colors))
    ]);
    return RepaintBoundary(
        child:
            active ? ExcludeSemantics(child: IgnorePointer(child: row)) : row);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    const radius = BorderRadius.all(Radius.circular(32));
    return RepaintBoundary(
        child: SafeArea(
            top: false,
            minimum: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: SizedBox(
                height: 64,
                child: LayoutBuilder(builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  final slot = width / widget.destinations.length;
                  final base = _items(context, false);
                  final tinted = _items(context, true);
                  return Listener(
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: (event) {
                      if (_pointer != null ||
                          event.buttons != kPrimaryButton ||
                          slot <= 0) {
                        return;
                      }
                      _pointer = event.pointer;
                      _track(event, slot);
                      _settle(_stretch, 1);
                    },
                    onPointerMove: (event) {
                      if (event.pointer == _pointer) _track(event, slot);
                    },
                    onPointerUp: (event) {
                      if (event.pointer != _pointer) return;
                      _track(event, slot);
                      _release(true);
                    },
                    onPointerCancel: (event) {
                      if (event.pointer == _pointer) _release(false);
                    },
                    child: Stack(
                        clipBehavior: Clip.none,
                        fit: StackFit.expand,
                        children: [
                          ClipRRect(
                              key: const ValueKey('oled-dock-surface'),
                              borderRadius: radius,
                              clipBehavior: Clip.hardEdge,
                              child: BackdropFilter(
                                  filter: _blur,
                                  child: DecoratedBox(
                                      decoration: BoxDecoration(
                                          color: colors.bgSurface.withValues(
                                              alpha: dark ? .78 : .82),
                                          borderRadius: radius,
                                          border: Border.all(
                                              color: colors.textPrimary
                                                  .withValues(
                                                      alpha: dark
                                                          ? .15
                                                          : .12)))))),
                          AnimatedBuilder(
                              animation: _motion,
                              builder: (_, __) {
                                final stretch = _stretch.value.clamp(0.0, 1.1);
                                final lensWidth =
                                    (slot - 10 + slot * .11 * stretch)
                                        .clamp(0.0, width);
                                final x = ((_position.value + .5) * slot).clamp(
                                    lensWidth / 2, width - lensWidth / 2);
                                final lens = RRect.fromRectAndRadius(
                                    Rect.fromCenter(
                                        center: Offset(x, 32),
                                        width: lensWidth,
                                        height: 52 + 19 * stretch),
                                    const Radius.circular(40));
                                return Stack(
                                    clipBehavior: Clip.none,
                                    fit: StackFit.expand,
                                    children: [
                                      ClipPath(
                                          clipper:
                                              _LensClip(lens, outside: true),
                                          child: base),
                                      IgnorePointer(
                                          child: CustomPaint(
                                              key: const ValueKey('dock-lens'),
                                              painter: _LensPainter(
                                                  lens, colors.primary, dark))),
                                      ClipPath(
                                          clipper: _LensClip(lens),
                                          child: Transform.scale(
                                              scale: 1.06,
                                              alignment: Alignment(
                                                  2 * x / width - 1, 0),
                                              child: tinted)),
                                    ]);
                              })
                        ]),
                  );
                }))));
  }
}

class _LensClip extends CustomClipper<Path> {
  const _LensClip(this.lens, {this.outside = false});
  final RRect lens;
  final bool outside;
  @override
  Path getClip(Size size) {
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRRect(lens);
    if (outside) path.addRect(Offset.zero & size);
    return path;
  }

  @override
  bool shouldReclip(_LensClip old) =>
      old.lens != lens || old.outside != outside;
}

class _LensPainter extends CustomPainter {
  const _LensPainter(this.lens, this.color, this.dark);
  final RRect lens;
  final Color color;
  final bool dark;
  @override
  void paint(Canvas canvas, Size size) {
    final bounds = lens.outerRect;
    final fill = Paint()
      ..shader = RadialGradient(radius: 1.15, colors: [
        color.withValues(alpha: dark ? .26 : .16),
        color.withValues(alpha: .07)
      ]).createShader(bounds);
    canvas.drawRRect(lens, fill);
    final rim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: dark ? .58 : .94),
            color.withValues(alpha: .16),
            Colors.white.withValues(alpha: .48)
          ],
          stops: const [
            0,
            .46,
            1
          ]).createShader(bounds);
    canvas.drawRRect(lens.deflate(.6), rim);
    canvas.drawRRect(
        lens.deflate(1.8),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .7
          ..color = color.withValues(alpha: .19));
  }

  @override
  bool shouldRepaint(_LensPainter old) =>
      old.lens != lens || old.color != color || old.dark != dark;
}

class _Destination extends StatelessWidget {
  const _Destination(
      {required this.destination,
      required this.active,
      required this.selected,
      required this.onActivate,
      required this.colors});
  final NavigationDestination destination;
  final bool active, selected;
  final VoidCallback onActivate;
  final AppColors colors;
  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
        fontSize: 11,
        fontWeight: active ? FontWeight.w700 : FontWeight.w500,
        color: active ? colors.primary : colors.textSecondary);
    final content =
        Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      IconTheme(
          data: IconThemeData(
              size: 22, color: active ? colors.primary : colors.textSecondary),
          child: active
              ? destination.selectedIcon ?? destination.icon
              : destination.icon),
      const SizedBox(height: 3),
      if (active)
        RichText(
            text: TextSpan(
                text: destination.label,
                style: DefaultTextStyle.of(context).style.merge(style)),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textScaler: MediaQuery.textScalerOf(context))
      else
        Text(destination.label,
            style: style, maxLines: 1, overflow: TextOverflow.ellipsis)
    ]);
    if (active) return content;
    return Semantics(
        container: true,
        button: true,
        selected: selected,
        label: destination.tooltip ?? destination.label,
        onTap: onActivate,
        child: ExcludeSemantics(
            child: FocusableActionDetector(
                mouseCursor: SystemMouseCursors.click,
                actions: {
                  ActivateIntent: CallbackAction<ActivateIntent>(
                      onInvoke: (_) => onActivate()),
                  ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
                      onInvoke: (_) => onActivate()),
                },
                child: content)));
  }
}
