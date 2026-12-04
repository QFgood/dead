import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'liquid_glass_card.dart';

class TactileCard extends StatefulWidget {
  const TactileCard({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.surface = true,
    this.glass = false,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool surface, glass;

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
            borderRadius: BorderRadius.circular(16),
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
    final card = !widget.surface
        ? child
        : widget.glass
            ? LiquidGlassCard(child: child)
            : Card(child: child);
    if (!interactive || reduceMotion) return card;

    return AnimatedScale(
      scale: _pressed ? .965 : 1,
      duration: Duration(milliseconds: _pressed ? 110 : 180),
      curve: _pressed ? Curves.easeOutCubic : Curves.easeOutBack,
      child: card,
    );
  }
}
