import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moss/main.dart';
import 'package:moss/ui/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 设置页的规矩：
/// 1. 进来先看到目录，不是一条上百行的大滚动；
/// 2. 每个入口自带「现在是什么」，不用点进去才知道；
/// 3. 改完不用点保存——换页、退回目录、离开都会自动存。
void main() {
  Future<void> pumpSettings(WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: SettingsPage(
          initial: Settings(
            baseUrl: 'https://api.deepseek.com/v1',
            apiKey: 'sk-test',
            model: 'deepseek-chat',
            persona: 'Moss',
          ),
          memory: null,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('进来先看到目录，入口一个不少', (WidgetTester tester) async {
    await pumpSettings(tester);

    for (final key in <String>[
      'settings-open-model',
      'settings-open-voice',
      'settings-open-vision',
      'settings-open-tools',
      'settings-open-skills',
      'settings-open-self',
      'settings-open-scene',
      'settings-open-memory',
      'settings-open-diag',
      'settings-open-about',
    ]) {
      expect(find.byKey(ValueKey(key)), findsOneWidget, reason: '缺入口 $key');
    }

    // 目录上不该直接摆着任何一张配置卡
    expect(find.byKey(const ValueKey('settings-section-model')), findsNothing);
    expect(find.byKey(const ValueKey('settings-section-voice')), findsNothing);
  });

  testWidgets('每个入口带着当前配置，不用点进去看', (WidgetTester tester) async {
    await pumpSettings(tester);

    expect(find.text('DeepSeek · deepseek-chat'), findsOneWidget);
    expect(find.text('看图关 · 视频关'), findsOneWidget);
    expect(find.text('不念 · 本机识别'), findsOneWidget);
  });

  testWidgets('点进去只显示那一页，返回回到目录', (WidgetTester tester) async {
    await pumpSettings(tester);

    await tester.tap(find.byKey(const ValueKey('settings-open-model')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('settings-section-model')), findsOneWidget);
    expect(find.text('模型与密钥'), findsWidgets, reason: '标题要跟着变');

    await tester.tap(find.byKey(const ValueKey('settings-back-home')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('settings-open-model')), findsOneWidget);
    expect(find.byKey(const ValueKey('settings-section-model')), findsNothing);
  });

  testWidgets('「语音」那张巨型卡拆成了两页', (WidgetTester tester) async {
    await pumpSettings(tester);

    await tester.tap(find.byKey(const ValueKey('settings-open-voice')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('settings-section-voice')), findsOneWidget);
    expect(find.byKey(const ValueKey('settings-section-vision')), findsNothing);
    expect(find.text('看图模型'), findsNothing, reason: '看图那半不该跟着语音页');

    await tester.tap(find.byKey(const ValueKey('settings-back-home')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('settings-open-vision')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('settings-section-vision')), findsOneWidget);
    expect(find.text('看图模型'), findsOneWidget);
    expect(find.byKey(const ValueKey('settings-section-voice')), findsNothing);
  });

  testWidgets('改完不用点保存：换页就存下来了', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await pumpSettings(tester);

    await tester.tap(find.byKey(const ValueKey('settings-open-memory')));
    await tester.pumpAndSettle();

    // 关掉「自动记忆」
    final toggle = find.text('自动记忆');
    expect(toggle, findsOneWidget);
    final row = find.ancestor(of: toggle, matching: find.byType(Row)).first;
    await tester.tap(find.descendant(of: row, matching: find.byType(Switch)).evaluate().isEmpty
        ? toggle
        : find.descendant(of: row, matching: find.byType(Switch)).first);
    await tester.pumpAndSettle();

    // 回目录 → 这一步会写盘
    await tester.tap(find.byKey(const ValueKey('settings-back-home')));
    await tester.pumpAndSettle();

    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString('moss.settings.v3');
    expect(raw, isNotNull, reason: '换页就该自动存一次');
    final saved = jsonDecode(raw!) as Map<String, dynamic>;
    expect(saved['memoryEnabled'], isFalse, reason: '刚才关掉的开关要落盘');
  });

  testWidgets('「保存」按钮立刻落盘，并回一句话', (WidgetTester tester) async {
    // 主人报过"自动保存好像没生效"：这时需要一个点了就有反馈的按钮。
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await pumpSettings(tester);

    await tester.tap(find.byKey(const ValueKey('settings-save')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('已保存，回到聊天就生效'), findsOneWidget);

    final sp = await SharedPreferences.getInstance();
    expect(sp.getString('moss.settings.v3'), isNotNull);
  });

  testWidgets('琉璃莲花的开关会写进设置', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await pumpSettings(tester);

    await tester.tap(find.byKey(const ValueKey('settings-open-self')));
    await tester.pumpAndSettle();

    final switchTile = find.byKey(const ValueKey('settings-glaze'));
    expect(switchTile, findsOneWidget);
    await tester.tap(find.descendant(of: switchTile, matching: find.byType(Switch)));
    // 琉璃是全应用唯一一直在动的装饰，pumpAndSettle 会等不到头。
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString('moss.settings.v3');
    expect(raw, isNotNull);
    final saved = jsonDecode(raw!) as Map<String, dynamic>;
    expect(saved['glazeAvatar'], isTrue);
  });
}
