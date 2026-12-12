import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../storage/prefs_store.dart';

enum Accent {
  blue('经典蓝', Color(0xFF3B82F6)),
  cyan('极光青', Color(0xFF06B6D4)),
  green('翡翠绿', Color(0xFF10B981)),
  purple('暮光紫', Color(0xFF8B5CF6)),
  amber('琥珀橙', Color(0xFFF59E0B));

  const Accent(this.label, this.seed);
  final String label;
  final Color seed;
}

final accentProvider =
    AsyncNotifierProvider<AccentController, Accent>(AccentController.new);

class AccentController extends AsyncNotifier<Accent> {
  @override
  Future<Accent> build() async {
    final name = await ref.watch(prefsStoreProvider).read('appearance.accent');
    return Accent.values.where((value) => value.name == name).firstOrNull ??
        Accent.blue;
  }

  Future<void> select(Accent accent) async {
    state = AsyncData(accent);
    await ref.read(prefsStoreProvider).write('appearance.accent', accent.name);
  }
}
