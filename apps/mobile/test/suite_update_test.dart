import 'package:dockdesk/core/network/network_exceptions.dart';
import 'package:dockdesk/features/desktop/presentation/widgets/suite_update_tile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('unconfigured suite and legacy errors offer no update action',
      (tester) async {
    var legacy = false;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SuiteUpdateDialog(request: ({String? target, required bool local}) async {
          if (legacy) throw const NetworkException('旧版节点');
          return {'configured': false};
        }),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('未配置合仓目录'), findsOneWidget);
    legacy = true;
    await tester.tap(find.text('重新检查'));
    await tester.pumpAndSettle();
    expect(find.text('旧版节点'), findsOneWidget);
    expect(find.text('更新 Dockge'), findsNothing);
  });

  testWidgets('compares commits, confirms, and reconnects after replacement',
      (tester) async {
    final commands = <String>[];
    var polls = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SuiteUpdateDialog(request: ({String? target, required bool local}) async {
          if (target != null) {
            commands.add(target);
            return {'accepted': true, 'restarting': true};
          }
          if (local && polls++ == 0) throw const NetworkException('重启中');
          return {
            'configured': true,
            'currentSha': 'aaaaaaaa123',
            'latestSha': 'bbbbbbbb123',
            'hasUpdate': true,
            'latestMessage': '版本摘要',
            if (polls > 1)
              'lastResult': {'target': 'dockge', 'ok': true, 'message': '替换成功'},
          };
        }),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('aaaaaaaa'), findsOneWidget);
    expect(find.textContaining('版本摘要'), findsOneWidget);
    expect(find.text('更新官方 PanSou'), findsOneWidget);
    await tester.tap(find.text('更新巡影（Scout）'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(commands, isEmpty);
    await tester.tap(find.text('更新 Dockge'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认更新'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('正在平滑重启并重连...'), findsOneWidget);
    expect(commands, ['dockge']);
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.textContaining('替换成功'), findsOneWidget);
  });
}
