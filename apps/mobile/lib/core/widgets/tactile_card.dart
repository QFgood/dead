import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'surface_card.dart';

class TactileCard extends StatefulWidget {
  const TactileCard({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.surface = true,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool surface;

  @override
  State<TactileCard> createState() => _TactileCardState();
}

class _TactileCardState extends State<TactileCard> {
  final _pressed = ValueNotifier(false);
  Timer? _delay;

  void _highlight(bool pressed) {
    _delay?.cancel();
    if (pressed) {
      _delay =
          Timer(const Duration(milliseconds: 60), () => _pressed.value = true);
    } else {
      _pressed.value = false;
    }
  }

  @override
  void dispose() {
    _delay?.cancel();
    _pressed.dispose();
    super.dispose();
  }

  void _activate(VoidCallback callback) {
    HapticFeedback.lightImpact();
    callback();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final tap = widget.onTap;
    final longPress = widget.onLongPress;
    final interactive = tap != null || longPress != null;
    final child = interactive
        ? InkWell(
            enableFeedback: false,
            highlightColor: Colors.transparent,
            splashFactory: NoSplash.splashFactory,
            borderRadius: BorderRadius.circular(22),
            onTap: tap == null ? null : () => _activate(tap),
            onLongPress: longPress == null ? null : () => _activate(longPress),
            onHighlightChanged: reduceMotion ? null : _highlight,
            child: widget.child,
          )
        : widget.child;
    final card = widget.surface ? SurfaceCard(child: child) : child;
    if (!interactive || reduceMotion) return card;

    return ValueListenableBuilder<bool>(
      valueListenable: _pressed,
      child: card,
      builder: (_, pressed, content) => AnimatedScale(
        scale: pressed ? .97 : 1,
        duration: Duration(milliseconds: pressed ? 100 : 140),
        curve: Curves.easeOutCubic,
        child: content,
      ),
    );
  }
}
