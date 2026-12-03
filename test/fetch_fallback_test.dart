import 'package:feiyu/companion/fetch_fallback.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('GitHub 文件页先换成 raw，再换 jsdelivr', () {
    final attempts = fetchAttempts('https://github.com/quant-maker/dafeiyu/blob/main/README.md');
    expect(attempts.first, 'https://github.com/quant-maker/dafeiyu/blob/main/README.md');
    expect(attempts, contains('https://raw.githubusercontent.com/quant-maker/dafeiyu/main/README.md'));
    expect(attempts, contains('https://cdn.jsdelivr.net/gh/quant-maker/dafeiyu@main/README.md'));
  });

  test('已经是 raw 的，补 jsdelivr', () {
    final attempts = fetchAttempts('https://raw.githubusercontent.com/a/b/main/x.md');
    expect(attempts, contains('https://cdn.jsdelivr.net/gh/a/b@main/x.md'));
  });

  test('普通网页最后一定有代抓兜底', () {
    final attempts = fetchAttempts('https://example.com/a?b=1');
    expect(attempts.first, 'https://example.com/a?b=1');
    expect(attempts.last, startsWith('https://api.allorigins.win/raw?url='));
    // 参数被完整编码，不能被截断
    expect(attempts.last, contains(Uri.encodeComponent('https://example.com/a?b=1')));
  });

  test('已经换过路要看得出来，别装作一次成功', () {
    expect(usedFallback('https://github.com/u/r', 'https://raw.githubusercontent.com/u/r/main/a'), isTrue);
    expect(usedFallback('https://example.com', 'https://example.com'), isFalse);
  });

  test('全都不通时，报错点到具体是哪几家', () {
    final msg = fetchFailure(<String>[
      'https://github.com/u/r/blob/main/x',
      'https://raw.githubusercontent.com/u/r/main/x',
      'https://api.allorigins.win/raw?url=x',
    ]);
    expect(msg, contains('github.com'));
    expect(msg, contains('raw.githubusercontent.com'));
    expect(msg, contains('api.allorigins.win'));
    expect(msg, contains('都没取到'));
  });
}
