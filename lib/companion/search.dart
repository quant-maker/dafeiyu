/// 上网搜东西：把 RSS 搜索结果的 XML 变成能塞进提示词的一小段话。
///
/// 纯函数（见 test/search_test.dart）：App 端直接抓、Web 端走 server 的
/// /search 反代，两条路都落到同一个 [SearchHit] 上。
library;

import 'dart:convert';

class SearchHit {
  const SearchHit({
    required this.title,
    this.source = '',
    this.url = '',
    this.when = '',
    this.snippet = '',
  });

  final String title;

  /// 媒体名 / 站点名，比如「虎嗅网」「baike.baidu.com」。
  final String source;

  /// 原始链接。Google News 给的是跳转链接，抓不到正文，所以留空。
  final String url;

  /// 只保留 MM-DD，跨年也够用；不知道就空着。
  final String when;

  /// 搜索结果里那两行摘要——她能拿来答的内容就在这儿。
  final String snippet;

  Map<String, String> toJson() => <String, String>{
        'title': title,
        'source': source,
        'url': url,
        'when': when,
        'snippet': snippet,
      };

  factory SearchHit.fromJson(Map<String, dynamic> json) => SearchHit(
        title: (json['title'] ?? '').toString(),
        source: (json['source'] ?? '').toString(),
        url: (json['url'] ?? '').toString(),
        when: (json['when'] ?? '').toString(),
        snippet: (json['snippet'] ?? '').toString(),
      );

  @override
  String toString() => 'SearchHit($title | $source | $when | $url)';
}

/// Google News 的 RSS：标题后面带「 - 来源」，链接是 news.google.com 的跳转。
/// 跳转要 JS 才能落地，抓不到正文，所以 url 留空——宁可没有链接，也别给她
/// 一个打不开的地址让她以为能引用。
List<SearchHit> parseGoogleNewsRss(String xml, {int limit = 6}) {
  final hits = <SearchHit>[];
  for (final block in _items(xml)) {
    var title = _xmlText(_tag(block, 'title'));
    if (title.isEmpty) continue;
    var source = '';
    final dash = title.lastIndexOf(' - ');
    if (dash > 8) {
      source = title.substring(dash + 3).trim();
      title = title.substring(0, dash).trim();
    }
    final link = _xmlText(_tag(block, 'link'));
    final url = link.startsWith('http') && !link.contains('news.google.com') ? link : '';
    if (source.isEmpty) source = _hostOf(url);
    hits.add(SearchHit(
      title: title,
      source: source,
      url: url,
      when: _whenOf(_xmlText(_tag(block, 'pubDate'))),
    ));
    if (hits.length >= limit) break;
  }
  return hits;
}

/// DuckDuckGo 的 HTML 版（html.duckduckgo.com）。
///
/// 2026-11 实测：必应被墙到无限 301（`cn.bing.com` 和 `www.bing.com` 都跳死），
/// 搜狗/猫悄给验证码，只有 DDG 的 html 版还给十来个能读的结果。所以它现在是
/// 网页搜索的第一条线，必应退到后面当备用。
///
/// 它的链接是 `//duckduckgo.com/l/?uddg=<真实地址>` 的跳转壳，得拆出来，
/// 不然她拿去 fetch_url 只会抓到 DDG 的一跳页。
List<SearchHit> parseDdgHtml(String html, {int limit = 6}) {
  if (html.isEmpty) return const <SearchHit>[];
  final hits = <SearchHit>[];
  final linkRe = RegExp(
    r'<a[^>]*class="result__a"[^>]*href="([^"]+)"[^>]*>([\s\S]*?)</a>',
  );
  for (final m in linkRe.allMatches(html)) {
    final url = decodeDdgUrl(m.group(1)!);
    final title = _xmlText(m.group(2)!);
    if (title.isEmpty || !url.startsWith('http')) continue;
    // 摘要紧跟在标题后面，取这一条之后最近的那个 result__snippet
    final rest = html.substring(m.end);
    final snip = RegExp(r'class="result__snippet"[^>]*>([\s\S]*?)</a>')
        .firstMatch(rest);
    var snippet = snip == null ? '' : _xmlText(snip.group(1)!).trim();
    if (snippet.length > 160) snippet = '${snippet.substring(0, 160)}…';
    hits.add(SearchHit(
      title: title,
      source: _hostOf(url),
      url: url,
      snippet: snippet,
    ));
    if (hits.length >= limit) break;
  }
  return hits;
}

/// 把 DDG 的 `//duckduckgo.com/l/?uddg=...` 壳拆成真地址。
String decodeDdgUrl(String href) {
  var raw = _unescape(href.trim());
  if (raw.startsWith('//')) raw = 'https:$raw';
  final uri = Uri.tryParse(raw);
  if (uri == null) return raw;
  final target = uri.queryParameters['uddg'];
  if (target != null && target.startsWith('http')) return target;
  return raw;
}

/// Tavily 的搜索 API 返回（`{"results":[{"title","url","content"}]}`）。
///
/// 这条线是给「抓网页这条路彻底被挡」的那种网络准备的：填一个 key，搜索就从
/// 碰运气变成有把握。没填 key 的时候一切照旧走抓取。
List<SearchHit> parseTavilyJson(String body, {int limit = 6}) {
  if (body.trim().isEmpty) return const <SearchHit>[];
  final Object? decoded;
  try {
    decoded = jsonDecode(body);
  } catch (_) {
    return const <SearchHit>[];
  }
  if (decoded is! Map) return const <SearchHit>[];
  final raw = decoded['results'];
  if (raw is! List) return const <SearchHit>[];
  final hits = <SearchHit>[];
  for (final item in raw) {
    if (item is! Map) continue;
    final title = (item['title'] ?? '').toString().trim();
    final url = (item['url'] ?? '').toString().trim();
    if (title.isEmpty || !url.startsWith('http')) continue;
    var snippet = (item['content'] ?? '').toString().trim();
    if (snippet.length > 160) snippet = '${snippet.substring(0, 160)}…';
    hits.add(SearchHit(
      title: title,
      source: _hostOf(url),
      url: url,
      snippet: snippet,
    ));
    if (hits.length >= limit) break;
  }
  return hits;
}

/// 百度移动版（m.baidu.com）：真地址大多在 `mu="…"` 上，壳是 `/from=…` 跳转。
List<SearchHit> parseBaiduHtml(String html, {int limit = 6}) {
  if (html.isEmpty) return const <SearchHit>[];
  if (html.contains('百度安全验证') || html.contains('网络不给力')) {
    return const <SearchHit>[];
  }
  final hits = <SearchHit>[];
  for (final block in html.split('c-container').skip(1)) {
    final mu = RegExp(r'mu="(https?://[^"]+)"').firstMatch(block);
    final head = RegExp(r'class="c-title[^"]*"[^>]*>([\s\S]*?)</(?:div|a)>')
        .firstMatch(block);
    if (head == null) continue;
    final title = _xmlText(head.group(1)!);
    final url = mu?.group(1)?.replaceAll('&amp;', '&') ?? '';
    if (title.isEmpty || !url.startsWith('http')) continue;
    final abs = RegExp(r'class="c-abstract[^"]*"[^>]*>([\s\S]*?)</div>')
        .firstMatch(block);
    var snippet = abs == null ? '' : _xmlText(abs.group(1)!).trim();
    if (snippet.length > 160) snippet = '${snippet.substring(0, 160)}…';
    hits.add(SearchHit(
      title: title,
      source: _hostOf(url),
      url: url,
      snippet: snippet,
    ));
    if (hits.length >= limit) break;
  }
  return hits;
}

/// 必应网页版（cn.bing.com）的 HTML 结果。
///
/// RSS 那条路会被 302 到 cn.bing.com、手机上还常被当成爬虫拦掉；直接解析
/// 服务端渲染好的 `b_algo` 块反而更稳，而且**带摘要**——她能拿来答的东西在这里。
List<SearchHit> parseBingHtml(String html, {int limit = 6}) {
  if (html.isEmpty) return const <SearchHit>[];
  final hits = <SearchHit>[];
  final blockRe = RegExp(r'<li class="b_algo"[\s\S]*?</li>');
  for (final block in blockRe.allMatches(html)) {
    final chunk = block.group(0)!;
    final head = RegExp(r'<h2[^>]*>\s*<a[^>]*href="([^"]+)"[^>]*>([\s\S]*?)</a>')
        .firstMatch(chunk);
    if (head == null) continue;
    final url = _unescape(head.group(1)!).trim();
    final title = _xmlText(head.group(2)!);
    if (title.isEmpty || !url.startsWith('http')) continue;
    final para = RegExp(r'<p[^>]*>([\s\S]*?)</p>').firstMatch(chunk);
    final snippet = para == null ? '' : _xmlText(para.group(1)!).trim();
    hits.add(SearchHit(
      title: title,
      source: _hostOf(url),
      url: url,
      snippet: snippet.length > 160 ? '${snippet.substring(0, 160)}…' : snippet,
    ));
    if (hits.length >= limit) break;
  }
  return hits;
}

/// Bing 网页搜索的 RSS：链接是原站，没有时间。
List<SearchHit> parseBingRss(String xml, {int limit = 6}) {
  final hits = <SearchHit>[];
  for (final block in _items(xml)) {
    final title = _xmlText(_tag(block, 'title'));
    final link = _xmlText(_tag(block, 'link'));
    if (title.isEmpty || !link.startsWith('http')) continue;
    hits.add(SearchHit(title: title, source: _hostOf(link), url: link));
    if (hits.length >= limit) break;
  }
  return hits;
}

/// 360 搜索（so.com）。
///
/// 好处有两个：国内直连稳定（实测 200，7 条结果），而且它的跳转 `<a>` 上带着
/// `data-mdurl`——真地址不用再从 `so.com/link?m=…` 里解，省一层且不会解错。
/// 摘要就在 `p.res-desc` 里。
List<SearchHit> parse360Html(String html, {int limit = 6}) {
  if (html.isEmpty) return const <SearchHit>[];
  final hits = <SearchHit>[];
  final blocks = html.split('class="res-list"');
  for (final chunk in blocks.skip(1)) {
    final head = RegExp(r'<a[^>]*data-mdurl="([^"]+)"[^>]*>([\s\S]*?)</a>').firstMatch(chunk);
    if (head == null) continue;
    final url = _unescape(head.group(1)!).trim();
    final title = _xmlText(head.group(2)!).trim();
    if (title.isEmpty || !url.startsWith('http')) continue;
    final desc = RegExp(r'<p class="res-desc"[^>]*>([\s\S]*?)</p>').firstMatch(chunk);
    final snippet = desc == null ? '' : _xmlText(desc.group(1)!).trim();
    hits.add(SearchHit(
      title: title,
      source: _hostOf(url),
      url: url,
      snippet: snippet.length > 160 ? '${snippet.substring(0, 160)}…' : snippet,
    ));
    if (hits.length >= limit) break;
  }
  return hits;
}

/// 只留下标题真的沾边的网页结果。
///
/// 必应中文搜索爱塞泛结果：搜「唐飞虎」能给你「唐朝_百度百科」「唐 EV」。
/// 关键词一个都不出现在标题里的，就别拿去浪费她的上下文和你的信任。
List<SearchHit> onlyRelevant(List<SearchHit> hits, String query) {
  final tokens = query
      .split(RegExp(r'[\s,，、，]+'))
      .map((t) => t.trim().toLowerCase())
      .where((t) => t.isNotEmpty)
      .toList();
  if (tokens.isEmpty) return hits;
  final kept = hits.where((h) {
    final title = h.title.toLowerCase();
    return tokens.any((t) => title.contains(t));
  }).toList();
  return kept;
}

/// 要抓的两条 RSS（顺序固定：先新闻、再网页）。
List<String> searchUrls(String query, {int newsLimit = 6, int webLimit = 5}) {
  final q = Uri.encodeQueryComponent(query.trim());
  return <String>[
    'https://news.google.com/rss/search?q=$q&hl=zh-CN&gl=CN&ceid=CN:zh-Hans',
    // 网页那一路：DDG 的 html 版排第一（必应现在从这边访问是无限 301）。
    // 顺序有意义——先试通的那条，后面的只在前面的空手时才算失败。
    'https://html.duckduckgo.com/html/?q=$q&kl=cn-zh',
    // 360 排在必应前面：实测这边 so.com 直连稳定返回结果，必应常年 301。
    'https://www.so.com/s?q=$q',
    // 必应 RSS 是最后一条：干净、但中文结果偏泛，只当兜底。
    'https://www.bing.com/search?q=$q&format=rss',
    'https://cn.bing.com/search?q=$q&count=$webLimit&setlang=zh-CN',
  ];
}

/// 拼成一段给模型看的话。宁可短，别把上下文塞满。
String formatSearchResult({
  required String query,
  required List<SearchHit> news,
  required List<SearchHit> web,
}) {
  if (news.isEmpty && web.isEmpty) {
    return '搜「${query.trim()}」没有任何结果。要么换个关键词，要么直说没查到——别编。';
  }
  final buffer = StringBuffer('搜「${query.trim()}」的结果：');
  if (news.isNotEmpty) {
    buffer..writeln()..writeln('新闻（按相关度，只到标题这一级）：');
    for (var i = 0; i < news.length; i++) {
      final h = news[i];
      final meta = <String>[if (h.source.isNotEmpty) h.source, if (h.when.isNotEmpty) h.when].join(' · ');
      buffer.writeln('${i + 1}. ${h.title}${meta.isEmpty ? '' : '（$meta）'}');
    }
  }
  if (web.isNotEmpty) {
    buffer
      ..writeln()
      ..writeln('可直接抓取的网页（要细节就 fetch_url 打开）：');
    var n = news.length;
    for (final h in web) {
      n++;
      buffer.writeln('$n. ${h.title} —— ${h.source}');
      if (h.snippet.isNotEmpty) buffer.writeln('   ${h.snippet}');
      buffer.writeln('   ${h.url}');
    }
  }
  buffer.writeln('新闻条目没有原始链接，别替它编一个网址；细节以你抓到的网页原文为准。');
  return buffer.toString().trim();
}

// ---------------- 内部：很小的 XML 处理，不引依赖 ----------------

Iterable<String> _items(String xml) {
  final out = <String>[];
  var from = 0;
  while (true) {
    final start = xml.indexOf('<item>', from);
    if (start < 0) break;
    var end = xml.indexOf('</item>', start);
    if (end < 0) end = xml.length;
    out.add(xml.substring(start + 6, end));
    from = end;
  }
  return out;
}

String _tag(String block, String name) {
  final start = block.indexOf('<$name>');
  if (start < 0) return '';
  final end = block.indexOf('</$name>', start);
  if (end < 0) return '';
  return block.substring(start + name.length + 2, end);
}

/// 去掉 CDATA / 标签 / 实体。
String _xmlText(String raw) {
  var s = raw.trim();
  if (s.startsWith('<![CDATA[') && s.endsWith(']]>')) {
    s = s.substring(9, s.length - 3);
  }
  s = s.replaceAll(RegExp(r'<[^>]*>'), '');
  // 必应的摘要里还混着 &ensp; / &#0183; 这类实体，不去掉就进她的嘴了。
  s = s.replaceAllMapped(
    RegExp(r'&#(x?[0-9a-fA-F]+);'),
    (m) {
      final raw = m.group(1)!;
      final code = raw.startsWith('x') || raw.startsWith('X')
          ? int.tryParse(raw.substring(1), radix: 16)
          : int.tryParse(raw);
      if (code == null || code <= 0 || code > 0x10ffff) return ' ';
      return String.fromCharCode(code);
    },
  );
  s = s
      .replaceAll('&ensp;', ' ')
      .replaceAll('&emsp;', ' ')
      .replaceAll('&middot;', '·')
      .replaceAll('&#39;', "'")
      .replaceAll('&#8217;', '’')
      .replaceAll('&quot;', '"')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&');
  return s.replaceAll(RegExp(r'\s+'), ' ').trim();
}

String _unescape(String raw) => raw
    .replaceAll('&amp;', '&')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'");

String _hostOf(String url) {
  if (url.isEmpty) return '';
  try {
    final host = Uri.parse(url).host;
    return host.startsWith('www.') ? host.substring(4) : host;
  } catch (_) {
    return '';
  }
}

/// 'Sun, 29 Nov 2026 15:01:04 GMT' → '11-29'。
String _whenOf(String pubDate) {
  const months = <String>[
    'jan', 'feb', 'mar', 'apr', 'may', 'jun',
    'jul', 'aug', 'sep', 'oct', 'nov', 'dec',
  ];
  final parts = pubDate.replaceAll(',', ' ').split(RegExp(r'\s+'));
  if (parts.length < 4) return '';
  final day = int.tryParse(parts[1]);
  final month = months.indexOf(parts[2].toLowerCase()) + 1;
  if (day == null || month <= 0) return '';
  return '${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
}
