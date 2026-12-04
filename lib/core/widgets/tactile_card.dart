import 'package:flutter/material.dart';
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
  bool _pressed = false;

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
            onHighlightChanged: (pressed) {
              if (mounted && pressed != _pressed) {
                setState(() => _pressed = pressed);
              }
            },
            child: widget.child,
          )
        : widget.child;
    final card = widget.surface
        ? SurfaceCard(pressed: interactive && _pressed, child: child)
        : child;
    if (!interactive || reduceMotion) return card;

    return AnimatedScale(
      scale: _pressed ? .965 : 1,
      duration: Duration(milliseconds: _pressed ? 110 : 180),
      curve: _pressed ? Curves.easeOutCubic : Curves.easeOutBack,
      child: card,
    );
  }
}
