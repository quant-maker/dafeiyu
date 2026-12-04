import 'package:feiyu/companion/game.dart';
import 'package:feiyu/companion/game_store.dart';
import 'package:feiyu/ui/games_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeStore extends GameStore {
  _FakeStore(this.games);

  final List<Game> games;

  @override
  Future<List<Game>> list() async => games;

  @override
  Future<int> mergeSameTitle() async => 0;

  @override
  Future<void> remove(String id) async {}
}

Widget _app(Widget child) => MaterialApp(home: child);

void main() {
  testWidgets('没有作品时说清怎么让她做，而不是一个空白页', (tester) async {
    await tester.pumpWidget(_app(GamesPage(store: _FakeStore(const <Game>[]))));
    await tester.pumpAndSettle();
    // 内置作品有十几件占满首屏，「她做的」这一节在下面。
    await tester.scrollUntilVisible(
      find.textContaining('还没有'),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining('还没有'), findsOneWidget);
  });

  testWidgets('有作品就列出来，标题和说明都在', (tester) async {
    final game = Game(
      id: 'g1',
      title: '接住小鱼',
      html: '<p>x</p>',
      note: '点屏幕移动',
      createdAt: DateTime(2026, 12, 3),
    );
    await tester.pumpWidget(_app(GamesPage(store: _FakeStore(<Game>[game]))));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey<String>('game-g1')),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('接住小鱼'), findsOneWidget);
    expect(find.text('点屏幕移动'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('game-g1')), findsOneWidget);
  });
}
