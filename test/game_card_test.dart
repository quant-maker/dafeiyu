import 'package:feiyu/companion/game_marker.dart';
import 'package:feiyu/main.dart' show Message;
import 'package:feiyu/ui/message_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('聊天里的作品卡片显示标题和「点开玩」，点一下回调 id', (tester) async {
    String? opened;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MessageList(
            messages: <Message>[Message('assistant', gameMessage('g1', '接住小鱼'))],
            busy: false,
            waitingFirstToken: false,
            onOpenImage: (_) {},
            onOpenGame: (String id) => opened = id,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('接住小鱼'), findsOneWidget);
    expect(find.textContaining('点开玩'), findsOneWidget);
    await tester.tap(find.textContaining('接住小鱼'));
    await tester.pump();
    expect(opened, 'g1');
  });

  testWidgets('普通消息不显示「点开玩」，也不会被当成卡片', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MessageList(
            messages: <Message>[Message('assistant', '做好了，在设置里点开。')],
            busy: false,
            waitingFirstToken: false,
            onOpenImage: (_) {},
            onOpenGame: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('点开玩'), findsNothing);
  });
}
