/// 免 key 的「第一方」搜索：照 `lovehin/dsh-websearch-keyless` 那套做法。
///
/// 它用的不是「抓结果页」，而是三家本来就给模型用的搜索接口的**免 key 模式**：
///   Tavily    POST https://api.tavily.com/search      （头 X-Tavily-Access-Mode: keyless）
///   Exa       POST https://mcp.exa.ai/mcp             （MCP，不带 key）
///   TinyFish  POST https://agent.tinyfish.ai/mcp      （头 X-TinyFish-Access-Mode: keyless）
///
/// 实测（本机，2026-12-03）：三家都 200，1.5~2.2 秒，返回的是真标题 + 正文摘要，
/// 比抓 360 的 HTML 干净得多，也不怕人家改版。所以它排在最前面，抓页面只当兜底。
library;

import 'dart:convert';

import 'search.dart';

/// 一家免 key 后端。
class KeylessBackend {
  const KeylessBackend({required this.id, required this.label, required this.url});

  final String id;
  final String label;
  final String url;
}

const KeylessBackend kTavilyKeyless =
    KeylessBackend(id: 'tavily-keyless', label: 'Tavily（免 key）', url: 'https://api.tavily.com/search');
const KeylessBackend kExaKeyless =
    KeylessBackend(id: 'exa-keyless', label: 'Exa（免 key）', url: 'https://mcp.exa.ai/mcp');
const KeylessBackend kTinyfishKeyless =
    KeylessBackend(id: 'tinyfish-keyless', label: 'TinyFish（免 key）', url: 'https://agent.tinyfish.ai/mcp');

/// 顺序即优先级：一家失败/超时/空手就换下一家。
const List<KeylessBackend> kKeylessBackends = <KeylessBackend>[
  kTavilyKeyless,
  kExaKeyless,
  kTinyfishKeyless,
];

/// 上游把 UA 认成了 opencode——照抄，别自作聪明换一个。
const String kKeylessUserAgent = 'opencode/1.0';

Map<String, String> keylessHeaders(KeylessBackend backend) {
  switch (backend.id) {
    case 'tavily-keyless':
      // 免 key 的口子就靠这个头；不带它就 401
      return <String, String>{
        'x-tavily-access-mode': 'keyless',
        'x-client-name': 'opencode2',
      };
    case 'tinyfish-keyless':
      return <String, String>{
        'accept': 'application/json, text/event-stream',
        'x-tinyfish-access-mode': 'keyless',
      };
    default:
      return <String, String>{'accept': 'application/json, text/event-stream'};
  }
}

Map<String, Object?> keylessBody(KeylessBackend backend, String query, {int count = 8}) {
  switch (backend.id) {
    case 'tavily-keyless':
      return <String, Object?>{
        'query': query.trim(),
        'search_depth': 'basic',
        'chunks_per_source': 3,
        'max_results': count,
      };
    case 'exa-keyless':
      return <String, Object?>{
        'jsonrpc': '2.0',
        'id': 1,
        'method': 'tools/call',
        'params': <String, Object?>{
          'name': 'web_search_exa',
          'arguments': <String, Object?>{'query': query.trim(), 'numResults': count},
        },
      };
    default:
      return <String, Object?>{
        'jsonrpc': '2.0',
        'id': 1,
        'method': 'tools/call',
        'params': <String, Object?>{
          'name': 'search',
          'arguments': <String, Object?>{'query': query.trim()},
        },
      };
  }
}

/// 解析一家免 key 后端的回包。
List<SearchHit> parseKeyless(String backendId, String body, {int limit = 8}) {
  final String text = body.trim();
  if (text.isEmpty) return const <SearchHit>[];
  switch (backendId) {
    case 'tavily-keyless':
      return _tavilyHits(text, limit);
    case 'exa-keyless':
      final String payload = _mcpText(_mcpDecode(text)) ?? '';
      return payload.isEmpty ? const <SearchHit>[] : exaBlocksToHits(payload, limit: limit);
    default:
      final String payload = _mcpText(_mcpDecode(text)) ?? '';
      return payload.isEmpty ? const <SearchHit>[] : tinyfishHits(payload, limit: limit);
  }
}

List<SearchHit> _tavilyHits(String text, int limit) {
  final Object? decoded = _tryJson(text);
  if (decoded is! Map) return const <SearchHit>[];
  final Object? rows = decoded['results'];
  if (rows is! List) return const <SearchHit>[];
  return _toHits(rows, (Map row) {
    return (
      url: '${row['url'] ?? ''}',
      title: '${row['title'] ?? ''}',
      snippet: '${row['content'] ?? row['raw_content'] ?? ''}',
    );
  }, limit);
}

/// MCP 的回包可能是纯 JSON，也可能是 SSE（`event: message` + `data: {...}`）。
Map? _mcpDecode(String text) {
  final Object? direct = _tryJson(text);
  if (direct is Map && (direct.containsKey('result') || direct.containsKey('error'))) {
    return direct;
  }
  for (final String line in text.split(RegExp(r'\r?\n'))) {
    final String t = line.trim();
    if (!t.startsWith('data:')) continue;
    final String data = t.substring(5).trim();
    if (data.isEmpty || data == '[DONE]') continue;
    final Object? parsed = _tryJson(data);
    if (parsed is Map && (parsed.containsKey('result') || parsed.containsKey('error'))) {
      return parsed;
    }
  }
  return null;
}

/// 取 MCP 结果里第一段 text。
String? _mcpText(Map? payload) {
  if (payload == null) return null;
  final Object? error = payload['error'];
  if (error != null) return null;
  final Object? result = payload['result'];
  if (result is! Map) return null;
  final Object? content = result['content'];
  if (content is! List) return null;
  for (final Object? block in content) {
    if (block is Map && block['type'] == 'text' && block['text'] is String) {
      return block['text'] as String;
    }
  }
  return null;
}

/// Exa 把结果写成一段带 `---` 分隔的文本：Title / URL / Published / Highlights。
List<SearchHit> exaBlocksToHits(String text, {int limit = 8}) {
  final hits = <SearchHit>[];
  for (final String block in text.split(RegExp(r'\r?\n\r?\n---\r?\n\r?\n'))) {
    final String? url = _field(block, 'URL');
    if (url == null || !url.startsWith('http')) continue;
    final String title = _field(block, 'Title') ?? '';
    final String published = _field(block, 'Published') ?? '';
    final String snippet = _highlights(block);
    hits.add(SearchHit(
      title: title.isEmpty ? url : title,
      source: Uri.tryParse(url)?.host.replaceFirst('www.', '') ?? '',
      url: url,
      when: published,
      snippet: snippet.length > 200 ? '${snippet.substring(0, 200)}…' : snippet,
    ));
    if (hits.length >= limit) break;
  }
  return hits;
}

String? _field(String block, String name) {
  final RegExpMatch? m = RegExp('^$name:\\s*(.+)\$', multiLine: true).firstMatch(block);
  return m?.group(1)?.trim();
}

String _highlights(String block) {
  final RegExpMatch? m =
      RegExp(r'^(?:Highlights|Text):\s*\n?([\s\S]*)$', multiLine: true).firstMatch(block);
  if (m == null) return '';
  return m.group(1)!.replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// TinyFish 的 text 块是一段 JSON：{"results":[{"title","url","snippet","date"}]}
List<SearchHit> tinyfishHits(String payload, {int limit = 8}) {
  final Object? decoded = _tryJson(payload);
  if (decoded is! Map) return const <SearchHit>[];
  final Object? rows = decoded['results'];
  if (rows is! List) return const <SearchHit>[];
  return _toHits(rows, (Map row) {
    return (
      url: '${row['url'] ?? ''}',
      title: '${row['title'] ?? ''}',
      snippet: '${row['snippet'] ?? row['content'] ?? ''}',
    );
  }, limit);
}

typedef _Fields = ({String url, String title, String snippet});

List<SearchHit> _toHits(List<Object?> rows, _Fields Function(Map) read, int limit) {
  final hits = <SearchHit>[];
  for (final Object? row in rows) {
    if (row is! Map) continue;
    final _Fields f = read(row);
    if (!f.url.startsWith('http') || f.title.trim().isEmpty) continue;
    final String snippet = f.snippet.replaceAll(RegExp(r'\s+'), ' ').trim();
    hits.add(SearchHit(
      title: f.title.trim(),
      source: Uri.tryParse(f.url)?.host.replaceFirst('www.', '') ?? '',
      url: f.url.trim(),
      snippet: snippet.length > 200 ? '${snippet.substring(0, 200)}…' : snippet,
    ));
    if (hits.length >= limit) break;
  }
  return hits;
}

Object? _tryJson(String text) {
  try {
    return jsonDecode(text);
  } catch (_) {
    return null;
  }
}
