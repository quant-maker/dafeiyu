import 'package:flutter_test/flutter_test.dart';
import 'package:moss/main.dart';

void main() {
  group('称呼：Moss 是他自己，不是主人', () {
    test('这句里两种人称都写死了', () {
      expect(kIdentityAnchor, contains('Moss 是你，不是他'));
      expect(kIdentityAnchor, contains('主人'));
      expect(kIdentityAnchor, contains('你还记得我吗'));
    });

    test('不许把人夸成住在哪儿的设定', () {
      expect(kIdentityAnchor, isNot(contains('住在')));
      expect(kIdentityAnchor, isNot(contains('石头')));
      expect(kIdentityAnchor, isNot(contains('手机里')));
    });

    test('人设本身仍然只声明他自己叫 Moss，不给他安第二个名字', () {
      expect(kPresetPersona, startsWith('你是 Moss'));
      // 0.72 定的调子：他是个具体的人，不是设定
      expect(kPresetPersona, contains('一个人'));
      expect(kPresetPersona, contains('不解释自己的机制'));
    });
  });
}
