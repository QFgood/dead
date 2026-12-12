import 'dart:ui' as ui;
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/gestures.dart' show kPrimaryButton, VelocityTracker;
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

Future<ui.FragmentProgram?>? _program;

Future<ui.FragmentProgram?> preloadDockLens() =>
    ui.ImageFilter.isShaderFilterSupported
        ? (_program ??= _loadLens())
        : Future.value(null);

Future<ui.FragmentProgram?> _loadLens() async {
  try {
    return await ui.FragmentProgram.fromAsset('shaders/liquid_glass_lens.frag');
  } catch (error) {
    debugPrint('Dock lens fallback: $error');
    return null;
  }
}

// Retarget without resetting elapsed time on every touch sample.
class _AxisSpring {
  _AxisSpring(this.value, double stiffness, double damping)
      : spring =
            SpringDescription(mass: 1, stiffness: stiffness, damping: damping);
  final SpringDescription spring;
  double value;
  double velocity = 0;
  bool step(double target, double dt, bool instant) {
    if (instant || ((value - target).abs() < .0001 && velocity.abs() < .002)) {
      value = target;
      velocity = 0;
      return false;
    }
    final s = SpringSimulation(spring, value, target, velocity);
    value = s.x(dt);
    velocity = s.dx(dt);
    return true;
  }
}

class _OledNavigationBarState extends State<OledNavigationBar>
    with SingleTickerProviderStateMixin {
  late final _position = _AxisSpring(widget.selectedIndex.toDouble(), 1250, 62);
  final _lift = _AxisSpring(0, 580, 38);
  final _jelly = _AxisSpring(0, 440, 16);
  late double _target = widget.selectedIndex.toDouble();
  late final Ticker _ticker;
  final _motion = ValueNotifier<int>(0);
  Duration _last = Duration.zero;
  static final _blur = ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16);
  ui.FragmentShader? _shader;
  int? _pointer;
  int? _preview;
  late VelocityTracker _tracker;
  Duration _lastMove = Duration.zero;
  double _raw = 0;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    preloadDockLens().then((program) {
      if (!mounted || program == null) return;
      _shader = program.fragmentShader();
      _motion.value++;
    });
  }

  @override
  void dispose() {
    _ticker.dispose();
    _motion.dispose();
    _shader?.dispose();
    super.dispose();
  }

  void _wake() {
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    final instant = MediaQuery.disableAnimationsOf(context);
    final moving = _position.step(_target, dt, instant);
    final lifting = _lift.step(_pointer == null ? 0 : 1, dt, instant);
    final deforming = _jelly.step(
        (_position.velocity.abs() / 13).clamp(0.0, 1.0), dt, instant);
    _motion.value++;
    if (!moving && !lifting && !deforming) _ticker.stop();
  }

  @override
  void didUpdateWidget(OledNavigationBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_pointer == null && oldWidget.selectedIndex != widget.selectedIndex) {
      _target = widget.selectedIndex.toDouble();
      _wake();
    }
  }

  void _track(PointerEvent event, double slot) {
    _tracker.addPosition(event.timeStamp, event.localPosition);
    _lastMove = event.timeStamp;
    _raw = event.localPosition.dx / slot - .5;
    final edge = _raw.clamp(0.0, widget.destinations.length - 1.0);
    final excess = _raw - edge;
    _target = edge + .14 * excess / (.32 + excess.abs());
    _wake();
    final index = edge.round();
    if (index != (_preview ?? widget.selectedIndex)) {
      HapticFeedback.selectionClick();
    }
    _preview = index;
  }

  void _release(bool commit, [double projection = 0]) {
    final index = commit
        ? (_raw + projection).round().clamp(0, widget.destinations.length - 1)
        : widget.selectedIndex;
    if (commit && index != _preview) HapticFeedback.selectionClick();
    _pointer = null;
    _preview = null;
    _target = index.toDouble();
    _wake();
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
                      _tracker = VelocityTracker.withKind(event.kind);
                      _track(event, slot);
                    },
                    onPointerMove: (event) {
                      if (event.pointer == _pointer) _track(event, slot);
                    },
                    onPointerUp: (event) {
                      if (event.pointer != _pointer) return;
                      _raw = event.localPosition.dx / slot - .5;
                      final speed =
                          (event.timeStamp - _lastMove).inMilliseconds > 70
                              ? 0.0
                              : _tracker.getVelocity().pixelsPerSecond.dx;
                      _release(
                          true,
                          speed.abs() < 320
                              ? 0
                              : (speed * .1 / slot).clamp(-.95, .95));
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
                                final lift = _lift.value.clamp(0.0, 1.0);
                                final jelly = _jelly.value.clamp(-.25, 1.35);
                                final lensWidth = (slot -
                                        10 +
                                        slot * (.11 * lift + .15 * jelly))
                                    .clamp(0.0, width);
                                final x = (_position.value + .5) * slot;
                                final shader = _shader;
                                if (shader != null) {
                                  shader
                                    ..setFloat(2, colors.primary.r)
                                    ..setFloat(3, colors.primary.g)
                                    ..setFloat(4, colors.primary.b)
                                    ..setFloat(5, lift);
                                }
                                final lens = RRect.fromRectAndRadius(
                                    Rect.fromCenter(
                                        center: Offset(x, 32),
                                        width: lensWidth,
                                        height: 52 + 26 * lift - 6 * jelly),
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
                                              scale: 1.0 + .12 * lift,
                                              alignment: Alignment(
                                                  2 * x / width - 1, 0),
                                              child: tinted)),
                                      if (shader != null && lensWidth > 0)
                                        Positioned.fromRect(
                                            rect: lens.outerRect,
                                            child: IgnorePointer(
                                                child: ClipRRect(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            40),
                                                    child: BackdropFilter(
                                                        filter: ui.ImageFilter
                                                            .shader(shader),
                                                        child: const SizedBox
                                                            .expand())))),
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
