import 'package:feiyu/companion/search.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('360 结果：拿 data-mdurl 里的真地址，不拿跳转链', () {
    const block = '''
<div class="res-list" data-result-type="normal" data-result-pos="1">
  <h3 class="res-title " > <a  href="https://www.so.com/link?m=u9DxOhzaQ" data-mdurl="https://www.qxn.gov.cn/zwgk/a.html"  rel="noopener"  target="_blank"><em>算力</em>贷:<em>算力</em>变<em>信用</em> 数字金融新赛道 - 黔西南州人民政府门户网站</a></h3>
  <p class="res-desc"><span class="gray g-c-gray">2025年12月18日&nbsp;-&nbsp;</span><span data-result-summary>在房地产<em>次贷</em>危机之后……</span></p>
</div>
<div class="res-list" data-result-type="normal" data-result-pos="2">
  <h3 class="res-title " > <a  href="https://www.so.com/link?m=w2RlWJBL" data-mdurl="https://news.qq.com/rain/a/20251218A06Q4P00"  rel="noopener" target="_blank"><em>算力次贷</em>危机:AI 基建债务潮</a></h3>
  <p class="res-desc"><span data-result-summary>矿工杠杆与清算流动性</span></p>
</div>
''';
    final hits = parse360Html(block);
    expect(hits.length, 2);
    expect(hits.first.url, 'https://www.qxn.gov.cn/zwgk/a.html');
    expect(hits.first.source, 'qxn.gov.cn');
    expect(hits.first.title, contains('数字金融新赛道'));
    expect(hits.first.title, isNot(contains('<em>')));
    expect(hits.first.snippet, contains('次贷'));
    expect(hits.last.url, 'https://news.qq.com/rain/a/20251218A06Q4P00');
  });

  test('360 结果：跳转链缺 data-mdurl 的跳过，别把 so.com 链接给她', () {
    const block = '''
<div class="res-list" data-result-type="normal">
  <h3 class="res-title"><a href="https://www.so.com/link?m=abc">没有真地址</a></h3>
</div>
''';
    expect(parse360Html(block), isEmpty);
  });

  test('搜过的引擎顺序：新闻 → DDG → 360 → 必应 RSS → 必应网页', () {
    final urls = searchUrls('算力 次贷');
    expect(urls.first, contains('news.google.com'));
    expect(urls[1], contains('duckduckgo'));
    expect(urls.any((u) => u.contains('so.com')), isTrue);
    expect(urls.any((u) => u.contains('format=rss')), isTrue);
    // RSS 必须排在必应网页版之前：网页版常年 301，RSS 这边是能用的
    final rss = urls.indexWhere((u) => u.contains('format=rss'));
    final html = urls.indexWhere((u) => u.contains('cn.bing.com/search'));
    expect(rss, lessThan(html));
  });
}
