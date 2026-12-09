import 'package:moss/scene/scene_stage.dart' show SceneMood;
import 'package:moss/ui/chat_app_bar.dart';
import 'package:moss/ui/composer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _phone(Widget child, {double width = 390}) {
  return MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(size: Size(width, 844)),
      child: Scaffold(
        appBar: child is ChatAppBar ? child : null,
        body: child is ChatAppBar ? const SizedBox() : Align(alignment: Alignment.bottomCenter, child: child),
      ),
    ),
  );
}

ChatAppBar _bar() => ChatAppBar(
      title: 'Moss',
      status: '在的',
      mood: SceneMood.idle,
      onFootprints: () {},
      onComfy: () {},
      onGames: () {},
      onNewChat: () {},
      onSettings: () {},
      onMultiSelect: () {},
    );

void main() {
  testWidgets('手机上顶栏收成一个「更多」，不再摆一排图标', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_phone(_bar()));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey<String>('more-menu')), findsOneWidget);
    // 桌面上那些单独的图标不该再出现（同名的 tooltip 也不该有）
    expect(find.byTooltip('设置'), findsNothing);
    expect(find.byTooltip('他的足迹'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('点开「更多」能看到六个入口', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_phone(_bar()));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('more-menu')));
    await tester.pumpAndSettle();

    expect(find.text('他的足迹'), findsOneWidget);
    expect(find.text('他的作品'), findsOneWidget);
    expect(find.text('设置'), findsOneWidget);
    expect(find.text('新会话'), findsOneWidget);
  });

  testWidgets('阈值卡在 480：479 收起，480 放开', (tester) async {
    // 这个数是给手机用的（常见 360–430dp）。Web 上被当成 980 宽的那回，
    // 就是因为没有 viewport meta —— 真机上必须落进 < 480 这一侧。
    tester.view.physicalSize = const Size(479, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_phone(_bar(), width: 479));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('more-menu')), findsOneWidget);
    expect(find.byTooltip('设置'), findsNothing);

    tester.view.physicalSize = const Size(480, 844);
    await tester.pumpWidget(_phone(_bar(), width: 480));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('more-menu')), findsNothing);
    expect(find.byTooltip('设置'), findsOneWidget);
  });

  testWidgets('手机上输入框前只有一个「＋」，发图片不再占一格', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(_phone(Composer(
      controller: controller,
      busy: false,
      listening: false,
      onImage: () {},
      onTalkStart: () {},
        onTalkEnd: (_) {},
      onSend: () {},
      onStop: () {},
      hint: '说点什么',
      onSubmitted: (_) {},
    )));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey<String>('composer-plus')), findsOneWidget);
    expect(find.byTooltip('发图片'), findsNothing);
    expect(find.byTooltip('打电话'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('桌面上该露的都露出来（不被手机那套影响）', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_phone(_bar(), width: 1280));
    await tester.pumpAndSettle();
    expect(find.byTooltip('设置'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('more-menu')), findsNothing);

    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(_phone(
      Composer(
        controller: controller,
        busy: false,
        listening: false,
        onImage: () {},
        onTalkStart: () {},
        onTalkEnd: (_) {},
        onSend: () {},
        onStop: () {},
        hint: '说点什么',
        onSubmitted: (_) {},
      ),
      width: 1280,
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('composer-plus')), findsNothing);
    expect(find.byTooltip('发图片'), findsOneWidget);
  });
}
