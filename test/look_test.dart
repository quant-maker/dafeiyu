import 'package:feiyu/companion/design_kit.dart';
import 'package:feiyu/companion/figure_prompt.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('手办类请求认得出', () {
    test('要实物/模型的算', () {
      for (final String s in <String>[
        '做一个初号机的手办，越真实越好',
        '给我来一个高达模型',
        '画一个 EVA 机甲摆件',
        '我要一张产品图，写实风格',
        'photoreal figurine of a robot',
      ]) {
        expect(looksLikeFigureRequest(s), isTrue, reason: s);
      }
    });

    test('画插画/风景的不算（不能乱加摄影棚参数）', () {
      for (final String s in <String>[
        '画一只在云上睡觉的猫',
        '帮我画张风景图，黄昏',
        '做个打地鼠的小游戏',
      ]) {
        expect(looksLikeFigureRequest(s), isFalse, reason: s);
      }
    });
  });

  group('补参数', () {
    test('手办请求会补上机身/镜头/光/材质', () {
      final out = enrichFigurePrompt('a purple mecha figure', original: '做一个初号机的手办');
      expect(out, contains('collectible figure of'));
      expect(out, contains('PVC'));
      expect(out, contains('85mm'));
      expect(out, contains('softbox'));
      expect(out, contains('seamless dark grey backdrop'));
      // 原提示要保留在前面
      expect(out, startsWith('a purple mecha figure'));
    });

    test('已经带了这些参数就不重复加（多轮改图不会越堆越长）', () {
      final once = enrichFigurePrompt('x', original: '做一个手办');
      final twice = enrichFigurePrompt(once, original: '做一个手办');
      expect(twice, once);
      expect('collectible figure of'.allMatches(twice).length, 1);
    });

    test('不是手办就不动它', () {
      expect(enrichFigurePrompt('a cat on a cloud', original: '画一只猫'), 'a cat on a cloud');
    });

    test('负面词：没给就补默认，给了就并进去', () {
      final empty = figureNegative('', original: '做一个手办');
      expect(empty, contains('flat cartoon shading'));
      expect(empty, contains('blurry'));

      final mine = figureNegative('ugly, extra fingers', original: '做一个手办');
      expect(mine, startsWith('ugly, extra fingers'));
      expect(mine, contains('flat cartoon shading'));
    });

    test('中文提示里的「做一个」改成产品照口径，别被翻成插画', () {
      expect(figureAwarePrompt('做一个初号机的手办'), contains('产品照'));
      expect(figureAwarePrompt('画一只猫'), '画一只猫');
    });
  });

  group('起稿样式', () {
    test('CSS 里有配色变量、字体、按钮、卡片', () {
      expect(kDesignKitCss, contains('--gold'));
      expect(kDesignKitCss, contains('font:15px/1.5 system-ui'));
      expect(kDesignKitCss, contains('button:active'));
      expect(kDesignKitCss, contains('.card'));
      // 不许引外部资源
      expect(kDesignKitCss, isNot(contains('http')));
    });

    test('自查清单是 8 条，含「遮住标题」「层次」「截一张图」', () {
      expect(kDesignChecklist, contains('遮住标题'));
      expect(kDesignChecklist, contains('层次'));
      expect(kDesignChecklist, contains('截一张图'));
    });

    test('kLookRules 两样都带着', () {
      expect(kLookRules, contains('--panel'));
      expect(kLookRules, contains('遮住标题'));
    });
  });
}
