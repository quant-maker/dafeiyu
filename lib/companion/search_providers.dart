/// 搜索提供方：照 DSH 的做法，把「搜什么」和「谁去搜」拆开。
///
/// DSH 里 `web_search` 工具本身不抓任何搜索引擎，它只调 `ctx.web.search()`；
/// 真正干活的是可插拔的 provider（`deepseek-search-api`、`exa`、`deepseek-official`
/// 等），换一家只改配置。Moss 之前把「抓 360 的 HTML」写死在流程里，
/// 哪家页面一改版就全废——这不是他笨，是结构没分层。
///
/// 实测（本机，2026-12）：api.deepseek.com 被断连（和 github 同一类问题），
/// 但 api.tavily.com / api.exa.ai / api.search.brave.com / google.serper.dev
/// 都能连上（401/402/422 = 通，只是没 key）。所以「填 key 走 API，没 key 抓页面」
/// 是这边唯一说得通的两层。
library;

import 'dart:convert';

import 'search.dart';

/// 能选的搜索后端。
class SearchProvider {
  const SearchProvider({
    required this.id,
    required this.label,
    required this.needsKey,
    required this.hint,
  });

  final String id;
  final String label;
  final bool needsKey;

  /// 设置里显示的一句话说明。
  final String hint;
}

const List<SearchProvider> kSearchProviders = <SearchProvider>[
  SearchProvider(
    id: 'free',
    label: '免 key',
    needsKey: false,
    hint: '先用 Tavily / Exa / TinyFish 的免 key 接口，都不行才抓结果页（360 等）。',
  ),
  SearchProvider(
    id: 'tavily',
    label: 'Tavily',
    needsKey: true,
    hint: '专门给模型用的搜索 API，带摘要；免费额度够个人用。',
  ),
  SearchProvider(
    id: 'exa',
    label: 'Exa',
    needsKey: true,
    hint: '语义搜索，英文内容强。',
  ),
  SearchProvider(
    id: 'brave',
    label: 'Brave',
    needsKey: true,
    hint: '独立索引，中文一般；免费额度少。',
  ),
  SearchProvider(
    id: 'serper',
    label: 'Serper',
    needsKey: true,
    hint: '走 Google 结果，中文准；按次计费。',
  ),
];

String providerLabel(String id) {
  for (final SearchProvider p in kSearchProviders) {
    if (p.id == id) return p.label;
  }
  return kSearchProviders.first.label;
}

/// 没填、填错、或者根本不需要 key 的，都当「免 key」处理。
bool providerNeedsKey(String id) {
  for (final SearchProvider p in kSearchProviders) {
    if (p.id == id) return p.needsKey;
  }
  return false;
}

/// 这一家要用哪个地址。
String? providerEndpoint(String id) {
  switch (id) {
    case 'tavily':
      return 'https://api.tavily.com/search';
    case 'exa':
      return 'https://api.exa.ai/search';
    case 'brave':
      return 'https://api.search.brave.com/res/v1/web/search';
    case 'serper':
      return 'https://google.serper.dev/search';
    default:
      return null;
  }
}

/// 一次要几条：DSH 默认 8 条、最多 4 个 query，这边跟它对齐。
Map<String, Object?> providerBody(String id, String query, {int count = 8}) {
  final String q = query.trim();
  switch (id) {
    case 'tavily':
      return <String, Object?>{
        'query': q,
        'max_results': count,
        'search_depth': 'basic',
        'include_answer': false,
      };
    case 'exa':
      return <String, Object?>{
        'query': q,
        'numResults': count,
        'type': 'auto',
        'contents': <String, Object?>{'text': false},
      };
    case 'serper':
      return <String, Object?>{'q': q, 'num': count};
    default:
      return <String, Object?>{'q': q, 'count': count};
  }
}

/// Brave 的 key 走 `X-Subscription-Token`，其它几家走 Bearer。
Map<String, String> providerHeaders(String id, String key) {
  switch (id) {
    case 'brave':
      return <String, String>{'x-subscription-token': key};
    default:
      return <String, String>{'authorization': 'Bearer $key'};
  }
}

/// 把各家的 JSON 收成同一份 [SearchHit]。
///
/// 解析失败不抛异常——宁可少几条结果，也别让一次格式变脸把他整轮聊死。
List<SearchHit> parseProviderResults(String id, String body, {int limit = 8}) {
  final Object? decoded = _tryDecode(body);
  if (decoded is! Map) return const <SearchHit>[];
  List<Object?> rowsOf(Object? raw) => raw is List ? raw : const <Object?>[];
  final List<Object?> rows;
  switch (id) {
    case 'exa':
      rows = rowsOf(decoded['results']);
      break;
    case 'brave':
      final Object? web = decoded['web'];
      rows = rowsOf(web is Map ? web['results'] : null);
      break;
    case 'serper':
      rows = rowsOf(decoded['organic']);
      break;
    case 'tavily':
    default:
      rows = rowsOf(decoded['results']);
  }
  final hits = <SearchHit>[];
  for (final Object? row in rows) {
    if (row is! Map) continue;
    final String url = '${row['url'] ?? row['link'] ?? ''}'.trim();
    final String title = '${row['title'] ?? row['name'] ?? ''}'.trim();
    if (!url.startsWith('http') || title.isEmpty) continue;
    final String snippet =
        '${row['content'] ?? row['text'] ?? row['snippet'] ?? row['description'] ?? ''}'.trim();
    hits.add(SearchHit(
      title: title,
      source: Uri.tryParse(url)?.host.replaceFirst('www.', '') ?? '',
      url: url,
      snippet: snippet.length > 200 ? '${snippet.substring(0, 200)}…' : snippet,
    ));
    if (hits.length >= limit) break;
  }
  return hits;
}

Object? _tryDecode(String body) {
  try {
    return jsonDecode(body);
  } catch (_) {
    return null;
  }
}
