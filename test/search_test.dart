import 'package:feiyu/companion/search.dart';
import 'package:flutter_test/flutter_test.dart';

const _gnews = '''
<?xml version="1.0" encoding="UTF-8"?>
<rss version="2.0"><channel><title>必应：kimi 虎 离职</title>
<item>
  <title>Kimi开发者关系负责人唐飞虎宣布离职，模型厂商围绕开发者的争夺持续升温 - 虎嗅网</title>
  <link>https://news.google.com/rss/articles/CBMiVEFVX3lxTE1j?oc=5</link>
  <guid isPermaLink="false">CBMiVEFVX3lxTE1j</guid>
  <pubDate>Sun, 29 Nov 2026 15:01:04 GMT</pubDate>
  <description>&lt;a href="https://news.google.com/rss/articles/CBMiVEFVX3lxTE1j?oc=5" target="_blank"&gt;Kimi开发者关系负责人唐飞虎宣布离职&lt;/a&gt;</description>
</item>
<item>
  <title>出圈没几天，“岛娘”唐飞虎宣布从Kimi离职：因过往言论 - 风闻</title>
  <link>https://news.google.com/rss/articles/CBMiW0F?oc=5</link>
  <pubDate>Sun, 29 Nov 2026 08:25:31 GMT</pubDate>
</item>
<item>
  <title>Kimi唐飞虎发长文宣布离职 喊话Anthropic“捞捞我” - 驱动之家</title>
  <link>https://news.google.com/rss/articles/CBMiWEF?oc=5</link>
  <pubDate>Sun, 29 Nov 2026 04:52:00 GMT</pubDate>
</item>
</channel></rss>
''';

const _bing = '''
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0"><channel><title>必应：唐飞虎</title>
<item>
  <title>唐飞虎 - 百度百科</title>
  <link>https://baike.baidu.com/item/%E5%94%90%E9%A3%9E%E8%99%8E</link>
  <description>唐飞虎，Kimi 开发者关系负责人。</description>
</item>
<item>
  <title>唐飞虎离职：一篇长文 &amp; 一些解读</title>
  <link>https://www.huxiu.com/article/123456.html</link>
</item>
</channel></rss>
''';

void main() {
  group('Google News RSS', () {
    test('标题去掉「 - 来源」，日期收成月-日', () {
      final hits = parseGoogleNewsRss(_gnews);
      expect(hits, hasLength(3));
      expect(hits.first.title, startsWith('Kimi开发者关系负责人唐飞虎宣布离职'));
      expect(hits.first.title, isNot(contains('虎嗅网')));
      expect(hits.first.source, '虎嗅网');
      expect(hits.first.when, '11-29');
      expect(hits[1].source, '风闻');
      expect(hits[2].source, '驱动之家');
    });

    test('跳转链接不给她（抓不到正文，别装成能引用）', () {
      final hits = parseGoogleNewsRss(_gnews);
      expect(hits.every((h) => h.url.isEmpty), isTrue);
    });

    test('limit 生效', () {
      expect(parseGoogleNewsRss(_gnews, limit: 1), hasLength(1));
    });

    test('空串 / 垃圾数据不炸', () {
      expect(parseGoogleNewsRss(''), isEmpty);
      expect(parseGoogleNewsRss('<html>not rss</html>'), isEmpty);
    });
  });

  group('Bing RSS', () {
    test('保留原站链接与站点名', () {
      final hits = parseBingRss(_bing);
      expect(hits, hasLength(2));
      expect(hits.first.title, '唐飞虎 - 百度百科');
      expect(hits.first.source, 'baike.baidu.com');
      expect(hits.first.url, startsWith('https://baike.baidu.com/'));
      expect(hits[1].title, contains('&'));
      expect(hits[1].source, 'huxiu.com');
    });
  });

  group('必应网页版 HTML', () {
    const html = '''
<div id="b_results">
<li class="b_algo"><div class="b_tpcn"><a href="https://www.sohu.com/a/1107948150" h="ID=SERP,1">
<h2><a href="https://www.sohu.com/a/1107948150_115318">刚出圈就离职！Kimi唐飞虎宣布离开月之暗面</a></h2></a></div>
<div class="b_caption"><p class="b_lineclamp2">11月27日晚，月之暗面Kimi开发者关系负责人唐飞虎在社交平台发文…&ensp;&#0183;</p></div></li>
<li class="b_algo"><h2><a href="https://news.qq.com/rain/a/20261129A09ZAN00?x=1&amp;y=2">Kimi“岛娘”唐飞虎发文确认</a></h2>
<p>他喊话 Anthropic“捞捞我”。</p></li>
<li class="b_algo"><h2><a href="https://baike.baidu.com/item/%E5%94%90">唐朝（中国历史朝代）_百度百科</a></h2><p>唐朝…</p></li>
</div>
''';

    test('拔出标题、链接、摘要', () {
      final hits = parseBingHtml(html);
      expect(hits, hasLength(3));
      expect(hits.first.title, '刚出圈就离职！Kimi唐飞虎宣布离开月之暗面');
      expect(hits.first.url, 'https://www.sohu.com/a/1107948150_115318');
      expect(hits.first.source, 'sohu.com');
      expect(hits.first.snippet, contains('唐飞虎在社交平台发文'));
      // &ensp; / &#0183; 不能留着进她的嘴
      expect(hits.first.snippet, isNot(contains('&ensp;')));
      expect(hits.first.snippet, isNot(contains('&#0183;')));
    });

    test('href 里的 &amp; 还原成 &', () {
      final hits = parseBingHtml(html);
      expect(hits[1].url, contains('&y=2'));
    });

    test('关键词过滤后只剩沾边的', () {
      final kept = onlyRelevant(parseBingHtml(html), '唐飞虎 离职');
      expect(kept.map((h) => h.title), [
        '刚出圈就离职！Kimi唐飞虎宣布离开月之暗面',
        'Kimi“岛娘”唐飞虎发文确认',
      ]);
    });

    test('空 HTML 返回空', () {
      expect(parseBingHtml(''), isEmpty);
      expect(parseBingHtml('<html><body>没有结果</body></html>'), isEmpty);
    });
  });

  group('网页结果的去噪', () {
    test('标题里一个关键词都没有的泛结果被丢掉', () {
      final hits = <SearchHit>[
        const SearchHit(title: '唐朝（中国历史朝代）_百度百科', source: 'baike.baidu.com', url: 'https://x/1'),
        const SearchHit(title: 'Kimi唐飞虎发长文宣布离职', source: 'sohu.com', url: 'https://x/2'),
        const SearchHit(title: '第三代唐EV —— byd.com', source: 'byd.com', url: 'https://x/3'),
      ];
      final kept = onlyRelevant(hits, '唐飞虎 离职');
      expect(kept, hasLength(1));
      expect(kept.first.title, contains('Kimi唐飞虎'));
    });

    test('关键词对不上时宁可为空，也不塞垃圾', () {
      const hits = <SearchHit>[
        SearchHit(title: '月（汉语文字）_百度百科', url: 'https://x/1'),
      ];
      expect(onlyRelevant(hits, '月之暗面 离职'), isEmpty);
    });

    test('没有关键词就原样返回', () {
      const hits = <SearchHit>[SearchHit(title: '随便什么', url: 'https://x/1')];
      expect(onlyRelevant(hits, '  '), hasLength(1));
    });

    test('英文大小写不敏感', () {
      const hits = <SearchHit>[SearchHit(title: 'Kimi K3 发布', url: 'https://x/1')];
      expect(onlyRelevant(hits, 'kimi'), hasLength(1));
    });
  });

  group('拼给模型看的那段话', () {
    test('新闻和网页分开列，并提醒别编链接', () {
      final text = formatSearchResult(
        query: '唐飞虎 离职',
        news: parseGoogleNewsRss(_gnews),
        web: parseBingRss(_bing),
      );
      expect(text, contains('搜「唐飞虎 离职」的结果'));
      expect(text, contains('新闻'));
      expect(text, contains('1. Kimi开发者关系负责人唐飞虎宣布离职'));
      expect(text, contains('虎嗅网'));
      expect(text, contains('11-29'));
      expect(text, contains('4. 唐飞虎 - 百度百科 —— baike.baidu.com'));
      expect(text, contains('https://baike.baidu.com/'));
      expect(text, contains('别替它编一个网址'));
    });

    test('什么都没有就让她老实说没查到', () {
      final text = formatSearchResult(query: '不存在的东西', news: const [], web: const []);
      expect(text, contains('没有任何结果'));
      expect(text, contains('别编'));
    });
  });

  group('搜索地址', () {
    test('新闻 + DDG + 360 + 必应，查询词编码正确', () {
      final urls = searchUrls('唐飞虎 离职');
      expect(urls[0], contains('news.google.com'));
      // 2026-11：必应从这台机器是无限 301，DDG 顶上第一条线；360 接着兜
      expect(urls[1], contains('html.duckduckgo.com'));
      expect(urls.any((u) => u.contains('so.com')), isTrue);
      expect(urls.last, contains('cn.bing.com'));
      for (final u in urls) {
        expect(u, contains(Uri.encodeQueryComponent('唐飞虎 离职')));
        expect(() => Uri.parse(u), returnsNormally);
      }
    });
  });

  group('DuckDuckGo HTML', () {
    // 真页面里长这样：链接是 //duckduckgo.com/l/?uddg=<真地址> 的壳
    const ddg = '''
<div class="result results_links results_links_deep web-result ">
  <div class="links_main links_deep result__body">
    <h2 class="result__title">
      <a rel="nofollow" class="result__a" href="//duckduckgo.com/l/?uddg=https%3A%2F%2Foriginal.ifeng.com%2Fc%2F8yRQ9iZjKBl&amp;rut=3864">唐飞虎宣布离职 喊话Anthropic</a>
    </h2>
    <a class="result__snippet" href="#">月之暗面（Kimi）开发者关系负责人唐飞虎在社交平台X发布长文。</a>
  </div>
</div>
<div class="result results_links">
  <h2 class="result__title">
    <a rel="nofollow" class="result__a" href="https://zhuanlan.zhihu.com/p/211053129">唐飞虎离开Kimi，离职原因引发关注</a>
  </h2>
  <a class="result__snippet" href="#">几天前他穿着蓝白女仆装出席圆桌。</a>
</div>
''';

    test('拆掉 uddg 壳，拿到真地址', () {
      final hits = parseDdgHtml('唐飞虎 离职'.isEmpty ? ddg : ddg);
      expect(hits, isNotEmpty);
      expect(hits.first.url, 'https://original.ifeng.com/c/8yRQ9iZjKBl');
      expect(hits.first.title, contains('唐飞虎'));
      expect(hits.first.snippet, contains('月之暗面'));
    });

    test('没有 uddg 的普通链接原样保留', () {
      final hits = parseDdgHtml(ddg);
      expect(hits.length, 2);
      expect(hits[1].url, 'https://zhuanlan.zhihu.com/p/211053129');
      expect(hits[1].source, 'zhuanlan.zhihu.com');
    });

    test('被反爬挡住时（202 的 anomaly 页）返回空', () {
      expect(parseDdgHtml('<html><body>Unfortunately, bots use DuckDuckGo</body></html>'),
          isEmpty);
      expect(parseDdgHtml(''), isEmpty);
    });

    test('limit 生效', () {
      expect(parseDdgHtml(ddg, limit: 1).length, 1);
    });
  });

  group('百度移动版 HTML', () {
    const baidu = '''
<div class="c-container result-op" mu="https://news.qq.com/rain/a/20261129A09ZAN00">
  <div class="c-title">唐飞虎发文确认离职_腾讯新闻</div>
  <div class="c-abstract">11月27日晚，月之暗面开发者关系负责人唐飞虎在社交平台发文。</div>
</div>
<div class="c-container">
  <div class="c-title">没有真地址的结果</div>
</div>
''';

    test('从 mu 拿真地址、c-title 拿标题、c-abstract 拿摘要', () {
      final hits = parseBaiduHtml(baidu);
      expect(hits, hasLength(1));
      expect(hits.first.url, 'https://news.qq.com/rain/a/20261129A09ZAN00');
      expect(hits.first.title, contains('唐飞虎'));
      expect(hits.first.snippet, contains('11月27日'));
      expect(hits.first.source, 'news.qq.com');
    });

    test('撞上「百度安全验证」就当空手，别把验证页当结果', () {
      expect(parseBaiduHtml('<title>百度安全验证</title><div class="c-container">'), isEmpty);
      expect(parseBaiduHtml('<div>网络不给力，请稍后重试</div>'), isEmpty);
    });
  });

  group('Tavily（填了 key 的那条线）', () {
    const body = '{"results":['
        '{"title":"唐飞虎宣布离职","url":"https://original.ifeng.com/c/8yRQ9","content":"月之暗面开发者关系负责人唐飞虎发文。","score":0.9},'
        '{"title":"没有链接的条目","url":"","content":"x"},'
        '{"title":"唐飞虎离开Kimi","url":"https://zhuanlan.zhihu.com/p/2","content":"穿女仆装出席圆桌"}'
        ']}';

    test('标题、真地址、摘要都取出来', () {
      final hits = parseTavilyJson(body);
      expect(hits, hasLength(2));
      expect(hits.first.url, 'https://original.ifeng.com/c/8yRQ9');
      expect(hits.first.source, 'original.ifeng.com');
      expect(hits.first.snippet, contains('月之暗面'));
    });

    test('坏 key / 坏 JSON 不炸，返回空', () {
      expect(parseTavilyJson('{"error":"invalid api key"}'), isEmpty);
      expect(parseTavilyJson('not json'), isEmpty);
      expect(parseTavilyJson(''), isEmpty);
    });

    test('摘要太长会截断', () {
      final long = 'x' * 400;
      final hits = parseTavilyJson(
        '{"results":[{"title":"t","url":"https://a.b/c","content":"$long"}]}',
      );
      expect(hits.single.snippet.length, lessThan(200));
    });
  });

  group('JSON 往返（Web 走 server 的 /search）', () {
    test('字段原样回来', () {
      final hit = SearchHit.fromJson(const <String, dynamic>{
        'title': '标题',
        'source': '虎嗅网',
        'url': '',
        'when': '11-29',
      });
      expect(hit.title, '标题');
      expect(hit.source, '虎嗅网');
      expect(hit.when, '11-29');
      expect(hit.toJson()['title'], '标题');
    });
  });
}
