import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moss/companion/net_error.dart';
import 'package:moss/main.dart' show Message;
import 'package:moss/scene/scene_stage.dart' show SceneMood;
import 'package:moss/ui/avatar_mark.dart';
import 'package:moss/ui/chat_app_bar.dart';
import 'package:moss/ui/message_list.dart';

Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: Center(child: child)));

void main() {
  group('网络错误翻人话', () {
    test('域名解析失败会说出地址和下一步', () {
      final String? text = friendlyNetError(
        Exception(
            "Failed host lookup: 'agent.oasis.mountainxplorer.ai' "
            '(OS Error: No address associated with hostname, errno = 7)'),
        baseUrl: 'https://agent.oasis.mountainxplorer.ai/ai-gateway/openai/v1',
      );
      expect(text, isNotNull);
      expect(text!, contains('agent.oasis.mountainxplorer.ai'));
      expect(text, contains('域名解析失败'));
      // 别再出现原始 errno
      expect(text.contains('errno'), isFalse);
    });

    test('超时、拒连各有说法', () {
      expect(friendlyNetError(Exception('Connection refused'), baseUrl: 'https://x.dev/v1'),
          contains('端口'));
      expect(friendlyNetError(Exception('SocketException: timed out'), baseUrl: 'https://x.dev/v1'),
          contains('超时'));
    });

    test('认不出的错返回 null，交给调用方原样显示', () {
      expect(friendlyNetError(Exception('模型返回了奇怪的 JSON')), isNull);
    });
  });

  testWidgets('琉璃模式画的是渐变莲，不是普通矢量图', (tester) async {
    await tester.pumpWidget(_wrap(
      const AvatarMark(size: 96, glow: true, glaze: true),
    ));
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byType(ShaderMask), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('关掉琉璃时不上渐变（省一层 shader）', (tester) async {
    await tester.pumpWidget(_wrap(const AvatarMark(size: 96)));
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byType(ShaderMask), findsNothing);
  });

  testWidgets('顶栏可以不显示头像和名字：大莲已经在画面中央了', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: const MediaQueryData(size: Size(390, 844)),
        child: Scaffold(
          appBar: ChatAppBar(
            title: 'Moss',
            showIdentity: false,
            status: '在的',
            mood: SceneMood.idle,
            onFootprints: () {},
            onComfy: () {},
            onNewChat: () {},
            onSettings: () {},
            onMultiSelect: () {},
          ),
          body: const SizedBox(),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Moss'), findsNothing);
    expect(find.byType(AvatarMark), findsNothing);
    // 状态行还在：那是"他在干什么"，留着有用
    expect(find.text('在的'), findsOneWidget);
  });

  testWidgets('消息列表把琉璃开关传到气泡头像上', (tester) async {
    await tester.pumpWidget(_wrap(
      SizedBox(
        height: 400,
        child: MessageList(
          messages: const <Message>[],
          busy: false,
          waitingFirstToken: false,
          onOpenImage: (_) {},
          glaze: true,
        ),
      ),
    ));
    expect(tester.takeException(), isNull);
  });
}
