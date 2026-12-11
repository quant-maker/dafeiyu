import 'package:moss/companion/chat_queue.dart';
import 'package:moss/ui/composer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('排队队列', () {
    test('先进先出，取完为空', () {
      final queue = ChatQueue();
      queue.add(const QueuedSay(text: '第一句'));
      queue.add(const QueuedSay(text: '第二句'));
      expect(queue.length, 2);
      expect(queue.take()?.text, '第一句');
      expect(queue.take()?.text, '第二句');
      expect(queue.take(), isNull);
      expect(queue.isEmpty, isTrue);
    });

    test('可以撤回中间某一句，越界不炸', () {
      final queue = ChatQueue()..add(const QueuedSay(text: 'a'))..add(const QueuedSay(text: 'b'));
      expect(queue.removeAt(0), isTrue);
      expect(queue.take()?.text, 'b');
      expect(queue.removeAt(5), isFalse);
    });

    test('带图的排队项把 image 一起带过去', () {
      final queue = ChatQueue()..add(const QueuedSay(text: '（看这张图）', image: 'AAAA'));
      final item = queue.take()!;
      expect(item.image, 'AAAA');
    });
  });

  group('他在忙的时候还能发', () {
    Widget wrap(Widget child, {double width = 390}) => MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(size: Size(width, 844)),
            child: Scaffold(body: Align(alignment: Alignment.bottomCenter, child: child)),
          ),
        );

    Composer composer(TextEditingController c, {required bool busy, VoidCallback? onSend}) => Composer(
          controller: c,
          busy: busy,
          listening: false,
          onImage: () {},
          onTalkStart: () {},
            onTalkEnd: (_) {},
          onSend: onSend ?? () {},
          onStop: () {},
          onSubmitted: (_) {},
          hint: '他还在忙，这句会排队',
        );

    testWidgets('忙且没打字：只有停止，没有发送', (tester) async {
      final c = TextEditingController();
      addTearDown(c.dispose);
      await tester.pumpWidget(wrap(composer(c, busy: true)));
      await tester.pumpAndSettle();

      expect(find.byTooltip('停止生成'), findsOneWidget);
      expect(find.byTooltip('发送'), findsNothing);
    });

    testWidgets('忙但有草稿：发送键回来了，点了就回调（＝排队）', (tester) async {
      final c = TextEditingController(text: '先别改这个');
      addTearDown(c.dispose);
      var sent = 0;
      await tester.pumpWidget(wrap(composer(c, busy: true, onSend: () => sent++)));
      await tester.pumpAndSettle();

      expect(find.byTooltip('排队发送'), findsOneWidget);
      expect(find.byTooltip('停止生成'), findsOneWidget);
      await tester.tap(find.byTooltip('排队发送'));
      await tester.pumpAndSettle();
      expect(sent, 1);
    });

    testWidgets('打字过程中发送键才出现，清空后又消失', (tester) async {
      final c = TextEditingController();
      addTearDown(c.dispose);
      await tester.pumpWidget(wrap(composer(c, busy: true)));
      await tester.pumpAndSettle();
      expect(find.byTooltip('排队发送'), findsNothing);

      await tester.enterText(find.byType(TextField), '等我一下');
      await tester.pumpAndSettle();
      expect(find.byTooltip('排队发送'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '');
      await tester.pumpAndSettle();
      expect(find.byTooltip('排队发送'), findsNothing);
    });

    testWidgets('不忙的时候仍然是普通发送 + 麦克风', (tester) async {
      final c = TextEditingController();
      addTearDown(c.dispose);
      await tester.pumpWidget(wrap(composer(c, busy: false)));
      await tester.pumpAndSettle();
      expect(find.byTooltip('发送'), findsOneWidget);
      // 麦克风按图标认：tooltip 里现在还写着「也可以点一下」，文案会变。
      expect(find.byIcon(Icons.mic_none), findsOneWidget);
      expect(find.byTooltip('停止生成'), findsNothing);
    });
  });
}
