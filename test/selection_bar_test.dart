import 'package:feiyu/ui/selection_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _bar({
  int selected = 0,
  int total = 3,
  VoidCallback? onExit,
  VoidCallback? onSelectAll,
  VoidCallback? onCopy,
}) {
  return MaterialApp(
    home: Scaffold(
      appBar: SelectionBar(
        selectedCount: selected,
        total: total,
        onExit: onExit ?? () {},
        onSelectAll: onSelectAll ?? () {},
        onCopy: onCopy ?? () {},
      ),
      body: const SizedBox.shrink(),
    ),
  );
}

void main() {
  testWidgets('数量写在标题里', (WidgetTester tester) async {
    await tester.pumpWidget(_bar(selected: 2));
    expect(find.text('已选 2 条'), findsOneWidget);
  });

  testWidgets('一条没选，复制按不动', (WidgetTester tester) async {
    bool copied = false;
    await tester.pumpWidget(_bar(selected: 0, onCopy: () => copied = true));
    final FilledButton button =
        tester.widget<FilledButton>(find.byKey(const ValueKey('selection-copy')));
    expect(button.onPressed, isNull);
    expect(copied, isFalse);
  });

  testWidgets('选了就能点复制，且只回调一次', (WidgetTester tester) async {
    int hits = 0;
    await tester.pumpWidget(_bar(selected: 2, onCopy: () => hits++));
    await tester.tap(find.byKey(const ValueKey('selection-copy')));
    await tester.pumpAndSettle();
    expect(hits, 1);
  });

  testWidgets('全选：没选满之前可点，选满后变「已全选」并禁用', (WidgetTester tester) async {
    int all = 0;
    await tester.pumpWidget(_bar(selected: 1, total: 3, onSelectAll: () => all++));
    await tester.tap(find.byKey(const ValueKey('selection-all')));
    await tester.pumpAndSettle();
    expect(all, 1);

    await tester.pumpWidget(_bar(selected: 3, total: 3));
    await tester.pumpAndSettle();
    expect(find.text('已全选'), findsOneWidget);
    final TextButton button =
        tester.widget<TextButton>(find.byKey(const ValueKey('selection-all')));
    expect(button.onPressed, isNull);
  });

  testWidgets('X 退出多选', (WidgetTester tester) async {
    int exits = 0;
    await tester.pumpWidget(_bar(selected: 2, onExit: () => exits++));
    await tester.tap(find.byKey(const ValueKey('selection-exit')));
    await tester.pumpAndSettle();
    expect(exits, 1);
  });

  testWidgets('没有可复制的消息时不算已全选', (WidgetTester tester) async {
    await tester.pumpWidget(_bar(selected: 0, total: 0));
    expect(find.text('已全选'), findsNothing);
    final TextButton button =
        tester.widget<TextButton>(find.byKey(const ValueKey('selection-all')));
    expect(button.onPressed, isNull, reason: '没东西可选，按钮不该好使');
  });
}
