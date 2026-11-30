import 'package:feiyu/dsh/console_page.dart';
import 'package:feiyu/dsh/toolbox.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 一个假的工具箱：脚本化「先空、再干活、最后问你要不要放行」。
class FakeToolbox extends ToolboxClient {
  FakeToolbox() : super(baseUrl: 'http://127.0.0.1:8091', token: 't');

  final List<String> submitted = <String>[];
  final List<String> answered = <String>[];
  int cursor = 0;
  bool busy = false;
  bool ready = true;
  List<DshEvent> pending = <DshEvent>[];

  @override
  Future<ToolboxState> state() async => ToolboxState(
        ready: ready,
        busy: busy,
        root: 'C:\\work',
        model: 'jk/dsv4.1-flash',
      );

  @override
  Future<ToolboxPage> events(int since) async {
    final fresh = pending.where((e) => e.seq > since).toList();
    if (fresh.isNotEmpty) {
      cursor = fresh.last.seq;
      pending = <DshEvent>[];
    }
    return ToolboxPage(cursor: cursor, busy: busy, ready: ready, events: fresh);
  }

  @override
  Future<String> submit(String prompt, {String? cwd, Map<String, String>? provider, int? budgetMs}) async {
    submitted.add(prompt);
    busy = true;
    pending = <DshEvent>[
      DshEvent(seq: 1, kind: DshEventKind.task, text: prompt),
      const DshEvent(seq: 2, kind: DshEventKind.tool, title: 'glob', status: 'in_progress'),
    ];
    return 'task-1';
  }

  @override
  Future<void> answer(int requestId, String optionId) async {
    answered.add('$requestId:$optionId');
    pending = <DshEvent>[
      const DshEvent(
        seq: 9,
        kind: DshEventKind.permissionAnswer,
        title: '允许一次',
      ),
    ];
  }

  @override
  Future<void> cancel() async {
    busy = false;
  }

  @override
  void close() {}
}

DshPermissionRequest askPermission() => const DshPermissionRequest(
      requestId: 12,
      title: '写文件 notes.md',
      detail: '{"path":"notes.md"}',
      options: <DshPermissionOption>[
        DshPermissionOption(optionId: 'allow_once', name: '允许一次', kind: 'allow_once'),
        DshPermissionOption(optionId: 'reject_once', name: '拒绝', kind: 'reject_once'),
      ],
    );

Future<void> open(WidgetTester tester, FakeToolbox fake) async {
  await tester.pumpWidget(MaterialApp(home: DshConsolePage(baseUrl: 'x', token: 't', client: fake)));
  await tester.pump();
}

Future<void> closePage(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 2));
}

void main() {
  testWidgets('空的时候说清楚这里是干什么的', (tester) async {
    final fake = FakeToolbox();
    await open(tester, fake);
    expect(find.text('这里指挥的是电脑上的 DSH'), findsOneWidget);
    expect(find.text('待命'), findsOneWidget);
    await closePage(tester);
  });

  testWidgets('派活：输入框清空、任务和工具调用出现在列表里', (tester) async {
    final fake = FakeToolbox();
    await open(tester, fake);
    await tester.enterText(find.byType(TextField), '跑一遍测试');
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1200));

    expect(fake.submitted, <String>['跑一遍测试']);
    expect(find.text('跑一遍测试'), findsWidgets);
    expect(find.text('glob'), findsOneWidget);
    expect(find.text('进行中'), findsOneWidget);
    await closePage(tester);
  });

  testWidgets('审批卡出现，点「允许」回传 optionId', (tester) async {
    final fake = FakeToolbox();
    await open(tester, fake);
    fake.pending = <DshEvent>[
      DshEvent(seq: 3, kind: DshEventKind.permission, permission: askPermission()),
    ];
    await tester.pump(const Duration(milliseconds: 1300));
    await tester.pump();

    expect(find.text('它想动一下手：写文件 notes.md'), findsOneWidget);
    await tester.tap(find.text('允许'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1300));

    expect(fake.answered, <String>['12:allow_once']);
    await closePage(tester);
  });

  testWidgets('干活时发送键变灰、出现叫停', (tester) async {
    final fake = FakeToolbox();
    await open(tester, fake);
    await tester.enterText(find.byType(TextField), '改个文件');
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1200));

    expect(find.byTooltip('叫停'), findsOneWidget);
    expect(find.text('在电脑上干活'), findsOneWidget);
    await closePage(tester);
  });

  testWidgets('连不上时把话说清楚', (tester) async {
    final fake = FakeToolbox()..ready = false;
    await open(tester, fake);
    expect(find.text('待命'), findsNothing);
    expect(find.textContaining('正在连电脑'), findsOneWidget);
    await closePage(tester);
  });
}
