import 'package:feiyu/main.dart' show Message;
import 'package:feiyu/ui/message_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(
  List<Message> messages, {
  bool selectionMode = false,
  Set<int> selected = const <int>{},
  void Function(int)? onToggle,
  void Function(int)? onStart,
}) {
  return MaterialApp(
    home: Scaffold(
      body: SizedBox(
        height: 800,
        child: MessageList(
          messages: messages,
          busy: false,
          waitingFirstToken: false,
          onOpenImage: (_) {},
          selectionMode: selectionMode,
          selected: selected,
          onToggleSelected: onToggle,
          onStartSelection: onStart,
        ),
      ),
    ),
  );
}

void main() {
  final messages = <Message>[
    Message('user', '第一条：她搜索失败了',
        at: DateTime(2026, 11, 30, 15, 1)),
    Message('assistant', '第二条：必应这次连不上',
        at: DateTime(2026, 11, 30, 15, 2)),
  ];

  testWidgets('多选里点一条是选中/取消，不再是打开图片', (WidgetTester tester) async {
    final tapped = <int>[];
    await tester.pumpWidget(_host(
      messages,
      selectionMode: true,
      selected: const <int>{0},
      onToggle: tapped.add,
    ));
    await tester.pumpAndSettle();
    // 多选时气泡内容是 IgnorePointer，点位置就行——点的是那一层的检测器
    await tester.tapAt(tester.getCenter(find.text('第二条：必应这次连不上')));
    await tester.pumpAndSettle();
    expect(tapped, <int>[1]);
  });

  testWidgets('选中的那条有勾，没选的是空心圈', (WidgetTester tester) async {
    await tester.pumpWidget(_host(
      messages,
      selectionMode: true,
      selected: const <int>{0},
      onToggle: (_) {},
    ));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
    expect(find.byIcon(Icons.radio_button_unchecked), findsOneWidget);
  });

  testWidgets('不在多选时没有勾选圈，也不拦截点击', (WidgetTester tester) async {
    await tester.pumpWidget(_host(messages, onStart: (_) {}));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check_circle_rounded), findsNothing);
    expect(find.byIcon(Icons.radio_button_unchecked), findsNothing);
  });
}
