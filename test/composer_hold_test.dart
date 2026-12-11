import 'package:moss/ui/composer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget child) => MaterialApp(
      home: MediaQuery(
        data: const MediaQueryData(size: Size(390, 844)),
        child: Scaffold(
          body: Align(alignment: Alignment.bottomCenter, child: child),
        ),
      ),
    );

Composer _composer({
  required void Function(bool cancelled) onEnd,
  VoidCallback? onStart,
}) =>
    Composer(
      controller: TextEditingController(),
      busy: false,
      listening: false,
      onImage: () {},
      onTalkStart: onStart ?? () {},
      onTalkEnd: onEnd,
      onSend: () {},
      onStop: () {},
      onSubmitted: (_) {},
    );

void main() {
  testWidgets('按下就开始录，松手＝发送', (tester) async {
    var started = 0;
    bool? cancelled;
    await tester.pumpWidget(_wrap(_composer(
      onStart: () => started++,
      onEnd: (bool c) => cancelled = c,
    )));
    await tester.pumpAndSettle();

    final Finder mic = find.byIcon(Icons.mic_none);
    expect(mic, findsOneWidget, reason: '麦克风按钮就在输入框右边');

    final TestGesture g = await tester.startGesture(tester.getCenter(mic));
    await tester.pump();
    expect(started, 1, reason: '按下的瞬间就该开始录，不用等长按 500ms');

    await g.up();
    await tester.pump();
    expect(cancelled, isFalse);
  });

  testWidgets('往上一拖再松手＝取消', (tester) async {
    bool? cancelled;
    await tester.pumpWidget(_wrap(_composer(onEnd: (bool c) => cancelled = c)));
    await tester.pumpAndSettle();

    final Offset start = tester.getCenter(find.byIcon(Icons.mic_none));
    final TestGesture g = await tester.startGesture(start);
    await g.moveTo(start + const Offset(0, -90));
    await tester.pump();
    await g.up();
    await tester.pump();
    expect(cancelled, isTrue);
  });

  testWidgets('指针被系统打断不算发送（按取消处理）', (tester) async {
    bool? cancelled;
    await tester.pumpWidget(_wrap(_composer(onEnd: (bool c) => cancelled = c)));
    await tester.pumpAndSettle();

    final TestGesture g =
        await tester.startGesture(tester.getCenter(find.byIcon(Icons.mic_none)));
    await g.cancel();
    await tester.pump();
    expect(cancelled, isTrue);
  });
}
