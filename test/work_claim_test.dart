import 'package:feiyu/companion/work_claim.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('明确的交付说法都认得出来', () {
    for (final String s in <String>[
      '做好了：「接鱼」，id=g1759。上面那条卡片点开就能玩。',
      '做完了！你看卡片。',
      '存好了，这回真的在作品里了。',
      '做好了，你可以去作品里玩了。',
    ]) {
      expect(claimsWorkDone(s), isTrue, reason: s);
    }
  });

  test('没做成、被退回、让她再改，都不算谎报', () {
    for (final String s in <String>[
      '没存成：没过验收（3 处不合格）。',
      '这个还没做好，我改完再交。',
      '不能发布，得先把输入加上。',
      '再发布之前我得先跑一遍自查。',
      '我去作品里看了一下，上次那版是好的。',
      '今天想聊点什么？',
    ]) {
      expect(claimsWorkDone(s), isFalse, reason: s);
    }
  });
}
