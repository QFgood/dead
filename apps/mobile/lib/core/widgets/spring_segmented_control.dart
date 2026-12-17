import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

class SlidingPill extends StatelessWidget {
  const SlidingPill(
      {super.key,
      required this.index,
      required this.count,
      required this.color});
  final int index, count;
  final Color color;

  @override
  Widget build(BuildContext context) => AnimatedAlign(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        alignment: AlignmentDirectional(
            count <= 1 ? 0 : 2 * index / (count - 1) - 1, 0),
        child: FractionallySizedBox(
            widthFactor: 1 / count,
            heightFactor: 1,
            child: DecoratedBox(
                decoration: ShapeDecoration(
                    shape: const StadiumBorder(), color: color))),
      );
}

class SpringSegmentedControl<T> extends StatelessWidget {
  const SpringSegmentedControl(
      {super.key,
      required this.options,
      required this.value,
      required this.onChanged});
  final Map<T, String> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.onSurface.withValues(alpha: .06),
      shape: const StadiumBorder(),
      child: Padding(
          padding: const EdgeInsets.all(4),
          child: Stack(children: [
            Positioned.fill(
                child: SlidingPill(
                    index: options.keys.toList().indexOf(value),
                    count: options.length,
                    color: scheme.primary)),
            Row(children: [
              for (final entry in options.entries)
                Expanded(
                    child: Semantics(
                        selected: entry.key == value,
                        button: true,
                        child: InkWell(
                          customBorder: const StadiumBorder(),
                          onTap: () {
                            if (entry.key == value) return;
                            HapticFeedback.selectionClick();
                            onChanged(entry.key);
                          },
                          child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  vertical: 10, horizontal: 3),
                              child: AnimatedDefaultTextStyle(
                                  duration:
                                      MediaQuery.disableAnimationsOf(context)
                                          ? Duration.zero
                                          : const Duration(milliseconds: 160),
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelLarge!
                                      .copyWith(
                                          color: entry.key == value
                                              ? scheme.onPrimary
                                              : scheme.onSurfaceVariant,
                                          fontWeight: FontWeight.w600),
                                  child: Center(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(entry.value, maxLines: 1),
                                    ),
                                  ))),
                        )))
            ])
          ])),
    );
  }
}
