import 'dart:async';

import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

const dockReleaseSpring = SpringDescription(
  mass: 1,
  stiffness: 520,
  damping: 32,
);
const _downSpring = SpringDescription(mass: 1, stiffness: 2800, damping: 94);

VoidCallback? dockAction(VoidCallback? callback, {bool destructive = false}) {
  if (callback == null) return null;
  return () {
    if (destructive) {
      HapticFeedback.mediumImpact();
    } else {
      HapticFeedback.lightImpact();
    }
    callback();
  };
}

/// Observe raw contacts without competing with scroll, chip or button gestures.
/// The actual control owns activation, keyboard focus and accessibility.
class SpringPressWrapper extends StatefulWidget {
  const SpringPressWrapper({
    super.key,
    required this.child,
    this.enabled = true,
    this.glass = false,
    this.rim = true,
    this.radius = 999,
    this.pressedScale = .96,
    this.delay = Duration.zero,
  });
  final Widget child;
  final bool enabled, glass, rim;
  final double radius, pressedScale;
  final Duration delay;

  @override
  State<SpringPressWrapper> createState() => _SpringPressWrapperState();
}

class _SpringPressWrapperState extends State<SpringPressWrapper>
    with SingleTickerProviderStateMixin {
  late final _scale = AnimationController.unbounded(vsync: this, value: 1);
  final _point = ValueNotifier<Offset?>(null);
  Timer? _delay;
  int? _pointer;
  Offset _start = Offset.zero;
  bool _reduce = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = MediaQuery.disableAnimationsOf(context);
    if (_reduce) _scale.value = 1;
  }

  @override
  void didUpdateWidget(SpringPressWrapper oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled && oldWidget.enabled) _release();
  }

  void _spring(double target, {bool quickTap = false}) {
    if (_reduce) return;
    _scale.animateWith(
      SpringSimulation(
        target == 1 ? dockReleaseSpring : _downSpring,
        _scale.value,
        target,
        quickTap ? -1.4 : _scale.velocity,
        snapToEnd: true,
      ),
    );
  }

  void _down(PointerDownEvent event) {
    if (_pointer != null) return;
    _pointer = event.pointer;
    _start = event.position;
    void show() {
      _point.value = event.localPosition;
      _spring(widget.pressedScale);
    }

    if (widget.delay == Duration.zero) {
      show();
    } else {
      _delay = Timer(widget.delay, show);
    }
  }

  void _release([PointerEvent? event]) {
    if (_pointer == null || (event != null && event.pointer != _pointer)) {
      return;
    }
    _pointer = null;
    _delay?.cancel();
    if (_point.value == null) return;
    _point.value = null;
    _spring(1, quickTap: event is PointerUpEvent && _scale.value > .99);
  }

  @override
  void dispose() {
    _delay?.cancel();
    _point.dispose();
    _scale.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final glass = widget.glass && prism.LiquidGlassScope.of(context);
    return Listener(
      onPointerDown: widget.enabled ? _down : null,
      onPointerMove: (e) {
        if ((e.position - _start).distanceSquared > 100) _release(e);
      },
      onPointerCancel: _release,
      onPointerUp: _release,
      child: ScaleTransition(
        scale: _scale,
        child: ValueListenableBuilder<Offset?>(
          valueListenable: _point,
          child: widget.child,
          builder: (context, point, child) {
            final surface = CustomPaint(
              foregroundPainter: _PressLight(
                point,
                dark,
                widget.radius,
                widget.rim && widget.enabled,
              ),
              child: child,
            );
            if (!glass) return surface;
            return prism.LiquidGlass(
              style: prism.LiquidGlassStyle.regular(
                prism.Theme.of(context).colorScheme,
              ),
              glow: point == null
                  ? prism.LiquidGlassGlow.none
                  : prism.LiquidGlassGlow(
                      center: point,
                      reach: 36,
                      strength: .12,
                    ),
              child: surface,
            );
          },
        ),
      ),
    );
  }
}

class _PressLight extends CustomPainter {
  const _PressLight(this.point, this.dark, this.radius, this.rim);
  final Offset? point;
  final bool dark, rim;
  final double radius;
  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || (!rim && point == null)) return;
    final bounds = Offset.zero & size;
    final shape = RRect.fromRectAndRadius(bounds, Radius.circular(radius));
    if (rim) {
      canvas.drawRRect(
        shape.deflate(.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.white.withValues(alpha: dark ? .32 : .72),
              Colors.white.withValues(alpha: dark ? .09 : .16),
              Colors.black.withValues(alpha: dark ? .12 : .09),
            ],
            stops: const [0, .45, 1],
          ).createShader(bounds),
      );
    }
    if (point case final p?) {
      final tint = dark ? Colors.white : const Color(0xff293d59);
      canvas.drawRRect(shape, Paint()..color = tint.withValues(alpha: .07));
      canvas.drawRRect(
        shape,
        Paint()
          ..shader = RadialGradient(
            colors: [
              Colors.white.withValues(alpha: dark ? .16 : .32),
              Colors.transparent,
            ],
          ).createShader(Rect.fromCircle(center: p, radius: 58)),
      );
    }
  }

  @override
  bool shouldRepaint(_PressLight old) =>
      old.point != point ||
      old.dark != dark ||
      old.radius != radius ||
      old.rim != rim;
}

enum _Kind { primary, secondary, text }

abstract class _DockButton extends StatelessWidget {
  const _DockButton(
    this.kind, {
    super.key,
    required this.onPressed,
    required this.child,
    this.icon,
    this.style,
    this.destructive = false,
    this.glass = false,
    this.loading = false,
  });
  final _Kind kind;
  final VoidCallback? onPressed;
  final Widget child;
  final Widget? icon;
  final ButtonStyle? style;
  final bool destructive, glass, loading;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final action = dockAction(
      loading ? null : onPressed,
      destructive: destructive,
    );
    final primary = kind == _Kind.primary;
    final liquid = glass && prism.LiquidGlassScope.of(context);
    final warning = scheme.brightness == Brightness.light
        ? const Color(0xffb42336)
        : const Color(0xffff949c);
    final fill = destructive ? warning : scheme.primary;
    final defaults = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(44, 44)),
      shape: const WidgetStatePropertyAll(StadiumBorder()),
      splashFactory: NoSplash.splashFactory,
      enableFeedback: false,
      backgroundColor: WidgetStateProperty.resolveWith((states) {
        if (kind == _Kind.text) return Colors.transparent;
        if (states.contains(WidgetState.disabled)) {
          return scheme.onSurface.withValues(alpha: .1);
        }
        return primary
            ? fill.withValues(alpha: liquid ? .9 : 1)
            : scheme.primary.withValues(alpha: .10);
      }),
      foregroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return scheme.onSurface.withValues(alpha: .52);
        }
        if (destructive) {
          if (!primary) return warning;
          return scheme.brightness == Brightness.light
              ? Colors.white
              : Colors.black;
        }
        return primary ? scheme.onPrimary : scheme.primary;
      }),
    );
    final effective = style?.merge(defaults) ?? defaults;
    final label = primary && (glass || loading)
        ? AnimatedSwitcher(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 140),
            child: KeyedSubtree(
              key: ValueKey(loading),
              child: loading
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        semanticsLabel: '处理中',
                      ),
                    )
                  : child,
            ),
          )
        : child;
    final content = icon == null || loading
        ? label
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              icon!,
              const SizedBox(width: 7),
              Flexible(child: label),
            ],
          );
    return SpringPressWrapper(
      enabled: action != null,
      glass: liquid,
      rim: kind != _Kind.text,
      child: switch (kind) {
        _Kind.primary => FilledButton(
          style: effective,
          onPressed: action,
          child: content,
        ),
        _Kind.secondary => OutlinedButton(
          style: effective,
          onPressed: action,
          child: content,
        ),
        _Kind.text => TextButton(
          style: effective,
          onPressed: action,
          child: content,
        ),
      },
    );
  }
}

class DockPrimaryButton extends _DockButton {
  const DockPrimaryButton({
    super.key,
    required super.onPressed,
    required super.child,
    super.style,
    super.glass = true,
    super.destructive,
    super.loading,
    super.icon,
  }) : super(_Kind.primary);
}

class DockSecondaryButton extends _DockButton {
  const DockSecondaryButton({
    super.key,
    required super.onPressed,
    required super.child,
    super.style,
    super.destructive,
    super.icon,
  }) : super(_Kind.secondary);
}

class DockTextButton extends _DockButton {
  const DockTextButton({
    super.key,
    required super.onPressed,
    required super.child,
    super.style,
    super.destructive,
    super.icon,
  }) : super(_Kind.text);
}

/// A transparent hit margin shared by icon buttons and popup menu triggers.
/// Forward edge taps to the same recognizer, without a second tap handler.
class _IconHitPad extends SingleChildRenderObjectWidget {
  const _IconHitPad({required super.child});

  @override
  RenderPadding createRenderObject(BuildContext context) => _RenderIconHitPad();
}

class _RenderIconHitPad extends RenderPadding {
  _RenderIconHitPad() : super(padding: const EdgeInsets.all(2));

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    if (super.hitTestChildren(result, position: position)) return true;
    final target = child;
    if (target == null || target.size.isEmpty) return false;
    final center = target.size.center(Offset.zero);
    return result.addWithPaintOffset(
      offset: position - center,
      position: position,
      hitTest: (result, point) => target.hitTest(result, position: point),
    );
  }
}

/// Constrain the visible pane independently of AppBar and InputDecorator slots.
class DockIconSurface extends StatelessWidget {
  const DockIconSurface({
    super.key,
    required this.child,
    this.enabled = true,
    this.filled = false,
  });
  final Widget child;
  final bool enabled, filled;

  @override
  Widget build(BuildContext context) {
    final glass = filled && prism.LiquidGlassScope.of(context);
    final fallback = filled && !glass;
    return Center(
      widthFactor: 1,
      heightFactor: 1,
      child: _IconHitPad(
        child: SizedBox.square(
          dimension: 40,
          child: SpringPressWrapper(
            enabled: enabled,
            glass: glass,
            // Prism already draws its own rim.
            rim: fallback,
            child: fallback
                ? DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Theme.of(
                        context,
                      ).colorScheme.onSurface.withValues(alpha: .06),
                    ),
                    child: child,
                  )
                : child,
          ),
        ),
      ),
    );
  }
}

class DockIconButton extends StatelessWidget {
  const DockIconButton({
    super.key,
    required this.onPressed,
    required this.icon,
    this.tooltip,
    this.filled = false,
    this.destructive = false,
  });
  final Widget icon;
  final String? tooltip;
  final VoidCallback? onPressed;
  final bool filled, destructive;

  static ButtonStyle styleOf(BuildContext context, {bool filled = false}) {
    final scheme = Theme.of(context).colorScheme;
    return IconButton.styleFrom(
      fixedSize: const Size.square(40),
      minimumSize: const Size.square(40),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
      iconSize: filled ? 19 : 21,
      shape: const CircleBorder(),
      side: BorderSide.none,
      backgroundColor: Colors.transparent,
      disabledBackgroundColor: Colors.transparent,
      foregroundColor: filled ? scheme.onSurface : scheme.onSurfaceVariant,
      disabledForegroundColor: scheme.onSurface.withValues(alpha: .38),
      padding: EdgeInsets.zero,
      enableFeedback: false,
    );
  }

  @override
  Widget build(BuildContext context) => DockIconSurface(
    filled: filled,
    enabled: onPressed != null,
    child: IconButton(
      tooltip: tooltip,
      style: styleOf(context, filled: filled),
      onPressed: dockAction(onPressed, destructive: destructive),
      icon: icon,
    ),
  );
}

class DockChip extends StatelessWidget {
  const DockChip({
    super.key,
    required this.label,
    this.onPressed,
    this.selected,
    this.onSelected,
  });
  final Widget label;
  final VoidCallback? onPressed;
  final bool? selected;
  final ValueChanged<bool>? onSelected;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final selectedFill = colors.primaryContainer;
    final dark = colors.brightness == Brightness.dark;
    final fill = dark ? const Color(0x12FFFFFF) : const Color(0xFFFAFBFD);
    final side = BorderSide(
      color: colors.onSurface.withValues(alpha: dark ? .05 : .06),
    );
    return SpringPressWrapper(
      enabled: onPressed != null || onSelected != null,
      rim: false,
      child: selected == null
          ? ActionChip(
              label: label,
              backgroundColor: fill,
              side: side,
              onPressed: dockAction(onPressed),
            )
          : ChoiceChip(
              label: label,
              selected: selected!,
              backgroundColor: fill,
              side: side,
              selectedColor: selectedFill,
              labelStyle: TextStyle(
                color: selected! ? colors.onPrimaryContainer : colors.onSurface,
              ),
              onSelected: onSelected == null
                  ? null
                  : (value) {
                      HapticFeedback.lightImpact();
                      onSelected!(value);
                    },
            ),
    );
  }
}

class DockTapSurface extends StatelessWidget {
  const DockTapSurface({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.borderRadius,
    this.destructive = false,
  });
  final Widget child;
  final BorderRadius? borderRadius;
  final VoidCallback? onTap, onLongPress;
  final bool destructive;
  @override
  Widget build(BuildContext context) => SpringPressWrapper(
    enabled: onTap != null || onLongPress != null,
    rim: false,
    radius: borderRadius?.topLeft.x ?? 999,
    child: InkWell(
      borderRadius: borderRadius,
      enableFeedback: false,
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      onTap: dockAction(onTap, destructive: destructive),
      onLongPress: dockAction(onLongPress, destructive: destructive),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        child: child,
      ),
    ),
  );
}

/// The 2dp hit margin brings the visible leading edge to 12dp.
Widget? dockBackAction(BuildContext context, {String? tooltip}) {
  if (tooltip == null &&
      ModalRoute.of(context)?.impliesAppBarDismissal != true) {
    return null;
  }
  return Padding(
    padding: const EdgeInsetsDirectional.only(start: 10),
    child: Align(
      alignment: AlignmentDirectional.centerStart,
      child: DockIconButton(
        filled: true,
        icon: const BackButtonIcon(),
        tooltip: tooltip ?? MaterialLocalizations.of(context).backButtonTooltip,
        onPressed: () => Navigator.maybePop(context),
      ),
    ),
  );
}
