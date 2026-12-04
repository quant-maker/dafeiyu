import 'package:feiyu/companion/builtin_games.dart';
import 'package:feiyu/companion/game_review.dart';
import 'package:feiyu/ui/games_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('内置作品 id 唯一，asset 路径都在 assets/games/ 下', () {
    final ids = kBuiltinGames.map((g) => g.id).toSet();
    expect(ids.length, kBuiltinGames.length);
    for (final g in kBuiltinGames) {
      expect(g.asset, startsWith('assets/games/'));
      expect(g.title.trim(), isNotEmpty);
      expect(g.note.trim(), isNotEmpty);
    }
    expect(builtinGameById('builtin:dust_breach'), isNotNull);
    expect(builtinGameById('nope'), isNull);
  });

  test('内置游戏的 HTML 能读出来，而且过得了自己的验收门', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final html = await loadBuiltinHtml('builtin:dust_breach');
    expect(html.length, greaterThan(30000), reason: 'asset 没打进包就会是空串');
    expect(html, contains('</html>'));
    // 内置作品也该经得起我们给她设的同一道门：有输入、有帧循环、无外链。
    expect(passesReview(html), isTrue,
        reason: reviewMessage(reviewGame(html)));
    expect(html, isNot(contains('https://')));
    expect(html, isNot(contains('http://')));
  });

  test('读不存在的内置 id 返回空串，不抛异常', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    expect(await loadBuiltinHtml('builtin:none'), '');
  });

  testWidgets('列表里内置作品单独一节，且不给她做的那些混进去', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await tester.pumpWidget(const MaterialApp(home: GamesPage()));
    await tester.pumpAndSettle();

    expect(find.text('内置'), findsOneWidget);
    expect(find.text('荒漠突围'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('builtin-builtin:dust_breach')),
        findsOneWidget);
    // 内置的不该有删除按钮
    expect(find.byTooltip('删掉'), findsNothing);
    expect(find.text('她做的'), findsOneWidget);
    expect(find.textContaining('做个游戏'), findsOneWidget);
  });
}
