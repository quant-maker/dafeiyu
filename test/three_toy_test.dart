import 'package:feiyu/companion/game_review.dart';
import 'package:feiyu/companion/three_toy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('three.js 脚本打进了 asset，且是 UMD（能直接用 window.THREE）', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final source = await loadThreeSource();
    expect(source.length, greaterThan(500000), reason: '六百多 KB 那个才是真的构建产物');
    expect(source, contains('THREE'));
    // 第二次读走缓存，不重复读盘
    expect(identical(await loadThreeSource(), source), isTrue);
  });

  test('模板自带占位符，用了 THREE，且过得了验收门', () {
    expect(kThreeToyTemplate, contains(kThreeMarker));
    expect(kThreeToyTemplate, contains('THREE.'));
    expect(kThreeToyTemplate, contains('shadowMap'));
    expect(kThreeToyTemplate, contains('PMREMGenerator'));
    expect(passesReview(kThreeToyTemplate), isTrue,
        reason: reviewMessage(reviewGame(kThreeToyTemplate)));
  });

  test('内联：占位符换成脚本，其余不动', () {
    const html = '<html><body><!--FEIYU_THREE--><script>new THREE.Scene()</script></body></html>';
    final out = inlineThree(html, '/*three-source*/');
    expect(out, contains('/*three-source*/'));
    expect(out, isNot(contains(kThreeMarker)));
    expect(out, contains('new THREE.Scene()'));
    // 只替换一次占位符里的那一处
    expect('<script>'.allMatches(out).length, 2);
  });

  test('没用 three.js 的页面原样返回', () {
    const html = '<html><body><canvas></canvas></body></html>';
    expect(inlineThree(html, 'X'), html);
    expect(usesThree(html), isFalse);
  });

  test('用了 THREE 却忘了占位符：直接判不合格', () {
    const html = '<html><body><script>'
        'const s=new THREE.Scene();'
        'addEventListener("pointerdown",()=>{});'
        'function l(){requestAnimationFrame(l)}l();</script></body></html>';
    final issues = reviewGame(html);
    final fatal = issues.where((i) => i.fatal).map((i) => i.message).join('|');
    expect(fatal, contains('FEIYU_THREE'));
  });

  test('three.js 没开阴影/环境反射：只提醒，不拦', () {
    const html = '<html><body><!--FEIYU_THREE--><script>'
        'const s=new THREE.Scene();'
        'addEventListener("pointerdown",()=>{});'
        'function l(){requestAnimationFrame(l)}l();</script></body></html>';
    final soft = reviewGame(html).where((i) => !i.fatal).map((i) => i.message).join('|');
    expect(soft, contains('阴影'));
    expect(soft, contains('环境反射'));
    expect(passesReview(html), isTrue);
  });
}
