import 'package:dockdesk/core/widgets/dock_button.dart';
import 'package:material_ui/material_ui.dart';

class SeasonPickerBottomSheet extends StatefulWidget {
  const SeasonPickerBottomSheet(
      {super.key, required this.seasons, this.statusLabels = const {}});
  final List<int> seasons;
  final Map<int, String> statusLabels;

  static Future<List<int?>?> show(BuildContext context, List<int> seasons,
          {Map<int, String> statusLabels = const {}}) =>
      showModalBottomSheet<List<int?>>(
          context: context,
          showDragHandle: true,
          isScrollControlled: true,
          builder: (context) => SeasonPickerBottomSheet(
              seasons: seasons, statusLabels: statusLabels));

  @override
  State<SeasonPickerBottomSheet> createState() =>
      _SeasonPickerBottomSheetState();
}

class _SeasonPickerBottomSheetState extends State<SeasonPickerBottomSheet> {
  final _selected = <int>{};
  bool _all = true;

  @override
  Widget build(BuildContext context) => SafeArea(
          child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('选择季度', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 12),
              Flexible(
                  child: SingleChildScrollView(
                      child: Wrap(spacing: 8, runSpacing: 4, children: [
                DockChip(
                    label: const Text('全季'),
                    selected: _all,
                    onSelected: (value) => setState(() {
                          _all = value;
                          if (value) _selected.clear();
                        })),
                for (final season in widget.seasons)
                  DockChip(
                      label: Text([
                        season == 0 ? '特别篇' : '第 $season 季',
                        if (widget.statusLabels[season] case final label?)
                          label,
                      ].join(' · ')),
                      selected: _selected.contains(season),
                      onSelected: (value) => setState(() {
                            _all = false;
                            if (value) {
                              _selected.add(season);
                            } else {
                              _selected.remove(season);
                            }
                          })),
              ]))),
              const SizedBox(height: 14),
              DockPrimaryButton(
                  onPressed: _all || _selected.isNotEmpty
                      ? () => Navigator.pop(context,
                          _all ? <int?>[null] : (_selected.toList()..sort()))
                      : null,
                  child: const Text('确认获取')),
            ]),
      ));
}
