import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moss/main.dart';
import 'package:moss/settings/endpoint_memory.dart';
import 'package:moss/ui/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 换厂商之后，Key 还在不在。
///
/// 这些断言盯的是「跨一次重启」：每次都从 SharedPreferences 重新 load，
/// 相当于关掉 App 再打开，而不是同一页里来回切。
void main() {
  Map<String, dynamic> endpointsJson() => <String, dynamic>{
        'chat': <String, dynamic>{
          'deepseek': <String, dynamic>{
            'key': 'sk-deep',
            'baseUrl': 'https://api.deepseek.com/v1',
            'model': 'deepseek-chat',
          },
          'moonshot': <String, dynamic>{
            'key': 'sk-moon',
            'baseUrl': 'https://api.moonshot.cn/v1',
            'model': 'kimi-k3',
          },
        },
      };

  Future<void> seed(Map<String, dynamic> settings) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'moss.settings.v3': jsonEncode(settings),
    });
  }

  Future<Map<String, dynamic>> saved() async {
    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString('moss.settings.v3');
    return raw == null ? <String, dynamic>{} : jsonDecode(raw) as Map<String, dynamic>;
  }

  Future<Settings> openModelPage(WidgetTester tester, {String page = 'model'}) async {
    tester.view.physicalSize = const Size(430, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final settings = await Settings.load();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: SettingsPage(initial: settings, memory: null),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('settings-open-$page')));
    await tester.pumpAndSettle();
    return settings;
  }

  String fieldText(WidgetTester tester, String key) {
    final field = tester.widget<TextField>(find.byKey(ValueKey(key)));
    return field.controller!.text;
  }

  Future<void> pickProvider(WidgetTester tester, String contains, {int index = 0}) async {
    await tester.tap(find.byType(DropdownButtonFormField<String>).at(index));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining(contains).last);
    await tester.pumpAndSettle();
  }

  testWidgets('切到别的厂商再切回来，Key / Base / 模型都在', (tester) async {
    await seed(<String, dynamic>{
      'baseUrl': 'https://api.deepseek.com/v1',
      'apiKey': 'sk-deep',
      'model': 'deepseek-chat',
      'provider': 'deepseek',
      'endpoints': endpointsJson(),
    });
    await openModelPage(tester);
    expect(fieldText(tester, 'settings-key-chat'), 'sk-deep');

    // 切走：Kimi 那把是记过的，应当直接带出来
    await pickProvider(tester, 'Kimi');
    expect(fieldText(tester, 'settings-key-chat'), 'sk-moon');
    expect(fieldText(tester, 'settings-base-chat'), 'https://api.moonshot.cn/v1');
    expect(fieldText(tester, 'settings-model-chat'), 'kimi-k3');

    // 切回来：DeepSeek 那把也要回来
    await pickProvider(tester, 'DeepSeek');
    expect(fieldText(tester, 'settings-key-chat'), 'sk-deep');
    expect(fieldText(tester, 'settings-base-chat'), 'https://api.deepseek.com/v1');
    expect(fieldText(tester, 'settings-model-chat'), 'deepseek-chat');

    await tester.pump(const Duration(milliseconds: 900));
    await tester.pumpAndSettle();
    final j = await saved();
    expect(j['provider'], 'deepseek');
    final mem = EndpointMemory.fromJson(j['endpoints']);
    expect(mem.slotFor(EndpointMemory.chat, 'deepseek').key, 'sk-deep');
    expect(mem.slotFor(EndpointMemory.chat, 'moonshot').key, 'sk-moon');
  });

  testWidgets('没存过的厂商不会串上一家的 Key', (tester) async {
    await seed(<String, dynamic>{
      'baseUrl': 'https://api.deepseek.com/v1',
      'apiKey': 'sk-deep',
      'model': 'deepseek-chat',
      'provider': 'deepseek',
      'endpoints': endpointsJson(),
    });
    await openModelPage(tester);
    await pickProvider(tester, '智谱');
    expect(fieldText(tester, 'settings-key-chat'), '');
    expect(fieldText(tester, 'settings-base-chat'), isNot('https://api.deepseek.com/v1'));
  });

  testWidgets('下拉菜单里存过的厂商带「已存」标记', (tester) async {
    await seed(<String, dynamic>{
      'baseUrl': 'https://api.deepseek.com/v1',
      'apiKey': 'sk-deep',
      'model': 'deepseek-chat',
      'provider': 'deepseek',
      'endpoints': endpointsJson(),
    });
    await openModelPage(tester);
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    // 存过的两家带标记；没存过的不带（选中项在按钮上也会渲染一份，所以用正则）
    expect(find.textContaining(RegExp(r'DeepSeek.*已存')), findsWidgets);
    expect(find.textContaining(RegExp(r'Kimi.*已存')), findsWidgets);
    expect(find.textContaining(RegExp(r'智谱.*已存')), findsNothing);
  });

  testWidgets('忘掉这家的 Key：清空输入框，账本里也删掉', (tester) async {
    await seed(<String, dynamic>{
      'baseUrl': 'https://api.deepseek.com/v1',
      'apiKey': 'sk-deep',
      'model': 'deepseek-chat',
      'provider': 'deepseek',
      'endpoints': endpointsJson(),
    });
    await openModelPage(tester);
    expect(find.byKey(const ValueKey('settings-forget-key-chat')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('settings-forget-key-chat')));
    await tester.pumpAndSettle();
    expect(fieldText(tester, 'settings-key-chat'), '');
    expect(find.byKey(const ValueKey('settings-forget-key-chat')), findsNothing);

    final j = await saved();
    final mem = EndpointMemory.fromJson(j['endpoints']);
    expect(mem.slotFor(EndpointMemory.chat, 'deepseek').hasKey, isFalse);
    expect(mem.slotFor(EndpointMemory.chat, 'moonshot').key, 'sk-moon');
  });

  testWidgets('打完 Key 不用离开页面，700ms 后自己落盘', (tester) async {
    await seed(<String, dynamic>{
      'baseUrl': 'https://api.deepseek.com/v1',
      'apiKey': 'sk-old',
      'model': 'deepseek-chat',
      'provider': 'deepseek',
      'endpoints': <String, dynamic>{},
    });
    await openModelPage(tester);
    await tester.enterText(find.byKey(const ValueKey('settings-key-chat')), 'sk-typed');
    await tester.pump(const Duration(milliseconds: 300));
    var j = await saved();
    // 300ms 还早，盘上仍是进页面时那一份
    expect(EndpointMemory.fromJson(j['endpoints']).slotFor(EndpointMemory.chat, 'deepseek').key,
        'sk-old');

    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    j = await saved();
    expect(EndpointMemory.fromJson(j['endpoints']).slotFor(EndpointMemory.chat, 'deepseek').key,
        'sk-typed');
  });

  testWidgets('看图链路也有自己的一份：换厂商带回它存过的 Key', (tester) async {
    await seed(<String, dynamic>{
      'baseUrl': 'https://api.deepseek.com/v1',
      'apiKey': 'sk-deep',
      'model': 'deepseek-chat',
      'provider': 'deepseek',
      'visionEnabled': true,
      'visionProvider': 'moonshot',
      'visionBaseUrl': 'https://api.moonshot.cn/v1',
      'visionApiKey': 'sk-vision-zhipu',
      'visionModel': 'glm-4.5v',
      'endpoints': <String, dynamic>{
        'vision': <String, dynamic>{
          'zhipu': <String, dynamic>{
            'key': 'sk-vision-zhipu',
            'baseUrl': 'https://open.bigmodel.cn/api/paas/v4',
            'model': 'glm-4.5v',
          },
        },
      },
    });
    await openModelPage(tester, page: 'vision');
    // 当前是 moonshot，便宜行事地放着现在填的 Key
    expect(fieldText(tester, 'settings-key-vision'), 'sk-vision-zhipu');

    await pickProvider(tester, '智谱');
    expect(fieldText(tester, 'settings-key-vision'), 'sk-vision-zhipu');
    expect(fieldText(tester, 'settings-base-vision'), 'https://open.bigmodel.cn/api/paas/v4');
    expect(fieldText(tester, 'settings-model-vision'), 'glm-4.5v');
  });

  testWidgets('老存档只有 apiKeys：照样能带出 Key，并迁到账本里', (tester) async {
    await seed(<String, dynamic>{
      'baseUrl': 'https://api.deepseek.com/v1',
      'apiKey': 'sk-deep',
      'model': 'deepseek-chat',
      'provider': 'moonshot',
      'apiKeys': <String, String>{'deepseek': 'sk-deep', 'moonshot': 'sk-moon'},
    });
    final settings = await Settings.load();
    expect(settings.endpoints.slotFor(EndpointMemory.chat, 'deepseek').key, 'sk-deep');

    await openModelPage(tester);
    await pickProvider(tester, 'DeepSeek');
    expect(fieldText(tester, 'settings-key-chat'), 'sk-deep');

    await tester.pump(const Duration(milliseconds: 900));
    await tester.pumpAndSettle();
    final j = await saved();
    expect(j['apiKeys'], containsPair('deepseek', 'sk-deep'));
    expect(
      EndpointMemory.fromJson(j['endpoints']).slotFor(EndpointMemory.chat, 'deepseek').key,
      'sk-deep',
    );
  });
}
