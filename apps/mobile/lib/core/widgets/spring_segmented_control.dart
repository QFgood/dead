import 'package:material_ui/material_ui.dart';
import 'package:flutter/physics.dart';
import 'dock_button.dart';

class SlidingPill extends StatefulWidget {
  const SlidingPill({
    super.key,
    required this.index,
    required this.count,
    required this.color,
  });
  final int index, count;
  final Color color;

  double get position => count <= 1 ? 0 : 2 * index / (count - 1) - 1;

  @override
  State<SlidingPill> createState() => _SlidingPillState();
}

class _SlidingPillState extends State<SlidingPill>
    with SingleTickerProviderStateMixin {
  late final _position = AnimationController.unbounded(
    vsync: this,
    value: widget.position,
  );
  bool _reduce = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = MediaQuery.disableAnimationsOf(context);
    if (_reduce) _position.value = widget.position;
  }

  @override
  void didUpdateWidget(SlidingPill oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.position == widget.position) return;
    if (_reduce) {
      _position.value = widget.position;
    } else {
      _position.animateWith(
        SpringSimulation(
          const SpringDescription(mass: 1, stiffness: 440, damping: 34),
          _position.value,
          widget.position,
          _position.velocity,
          snapToEnd: true,
        ),
      );
    }
  }

  @override
  void dispose() {
    _position.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _position,
    builder: (context, child) => Align(
      alignment: AlignmentDirectional(_position.value, 0),
      child: child,
    ),
    child: FractionallySizedBox(
      widthFactor: 1 / widget.count,
      heightFactor: 1,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          shape: const StadiumBorder(
            side: BorderSide(color: Color(0x36ffffff)),
          ),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color.alphaBlend(const Color(0x14ffffff), widget.color),
              widget.color,
            ],
          ),
        ),
      ),
    ),
  );
}

class SpringSegmentedControl<T> extends StatelessWidget {
  const SpringSegmentedControl({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
  });
  final Map<T, String> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.onSurface.withValues(alpha: .06),
      shape: StadiumBorder(
        side: BorderSide(color: scheme.onSurface.withValues(alpha: .12)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Stack(
          children: [
            Positioned.fill(
              child: SlidingPill(
                index: options.keys.toList().indexOf(value),
                count: options.length,
                color: scheme.primary,
              ),
            ),
            Row(
              children: [
                for (final entry in options.entries)
                  Expanded(
                    child: Semantics(
                      selected: entry.key == value,
                      button: true,
                      child: DockTapSurface(
                        onTap: () {
                          if (entry.key == value) return;

                          onChanged(entry.key);
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 10,
                            horizontal: 3,
                          ),
                          child: AnimatedDefaultTextStyle(
                            duration: MediaQuery.disableAnimationsOf(context)
                                ? Duration.zero
                                : const Duration(milliseconds: 160),
                            style: Theme.of(context).textTheme.labelLarge!
                                .copyWith(
                                  color: entry.key == value
                                      ? scheme.onPrimary
                                      : scheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w600,
                                ),
                            child: Center(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(entry.value, maxLines: 1),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
