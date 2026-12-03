import 'package:feiyu/companion/keyless_search.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('三家后端的头和请求体各自对得上', () {
    expect(keylessHeaders(kTavilyKeyless),
        containsPair('x-tavily-access-mode', 'keyless'));
    expect(keylessHeaders(kTinyfishKeyless),
        containsPair('x-tinyfish-access-mode', 'keyless'));
    expect(keylessHeaders(kExaKeyless), containsPair('accept', contains('text/event-stream')));
    // Exa 就是不带 key，别塞一个空的上去
    expect(keylessHeaders(kExaKeyless).containsKey('x-tavily-access-mode'), isFalse);

    final tavily = keylessBody(kTavilyKeyless, ' 算力 次贷 ');
    expect(tavily['query'], '算力 次贷');
    expect(tavily['max_results'], 8);

    final exa = keylessBody(kExaKeyless, 'q');
    expect(exa['method'], 'tools/call');
    expect((exa['params']! as Map)['name'], 'web_search_exa');

    final tiny = keylessBody(kTinyfishKeyless, 'q');
    expect((tiny['params']! as Map)['name'], 'search');
  });

  test('Tavily 免 key 的回包（results: url/title/content）', () {
    const body = '{"results":[{"url":"https://example.com/a","title":"月之暗面融资","content":"投前估值接近 48 亿美元"}]}';
    final hits = parseKeyless('tavily-keyless', body);
    expect(hits.single.title, '月之暗面融资');
    expect(hits.single.source, 'example.com');
    expect(hits.single.snippet, contains('48 亿美元'));
  });

  test('Exa 走 MCP：回包是 SSE，正文是 Title/URL/Highlights 文本块', () {
    const sse = 'event: message\n'
        'data: {"result":{"content":[{"type":"text","text":"Title: 月之暗面 F 轮\\n'
        'URL: https://www.thepaper.cn/newsDetail_forward_1\\n'
        'Published: 2026-07-01\\n'
        'Highlights:\\n完成超 35 亿美元融资\\n\\n---\\n\\n'
        'Title: 第二条\\nURL: https://example.com/b\\nHighlights:\\n另一段摘要"}]}}\n';
    final hits = parseKeyless('exa-keyless', sse);
    expect(hits, hasLength(2));
    expect(hits.first.url, contains('thepaper.cn'));
    expect(hits.first.title, contains('月之暗面'));
    expect(hits.first.when, '2026-07-01');
    expect(hits.first.snippet, contains('35 亿美元'));
    expect(hits.last.url, 'https://example.com/b');
  });

  test('TinyFish 走 MCP：正文里是一段 JSON', () {
    const sse = 'event: message\n'
        'data: {"result":{"content":[{"type":"text","text":"{\\"query\\":\\"q\\",'
        '\\"results\\":[{\\"title\\":\\"Tiny 结果\\",\\"url\\":\\"https://t.example.com/x\\",'
        '\\"snippet\\":\\"一段摘要\\"}]}"}]}}\n';
    final hits = parseKeyless('tinyfish-keyless', sse);
    expect(hits.single.title, 'Tiny 结果');
    expect(hits.single.url, 'https://t.example.com/x');
    expect(hits.single.snippet, '一段摘要');
  });

  test('MCP 直接回 JSON 也认（不一定非要是 SSE）', () {
    const plain = '{"jsonrpc":"2.0","result":{"content":[{"type":"text","text":'
        '"{\\"results\\":[{\\"title\\":\\"直接 JSON\\",\\"url\\":\\"https://d.example.com/1\\"}]}"}]}}';
    final hits = parseKeyless('tinyfish-keyless', plain);
    expect(hits.single.title, '直接 JSON');
  });

  test('回包坏了/空的就空手，不要抛异常', () {
    expect(parseKeyless('tavily-keyless', ''), isEmpty);
    expect(parseKeyless('tavily-keyless', '<html>502</html>'), isEmpty);
    expect(parseKeyless('exa-keyless', '{"error":{"message":"nope"}}'), isEmpty);
    expect(parseKeyless('tinyfish-keyless', '{"result":{"content":[]}}'), isEmpty);
    // 没有 http 链接的直接丢
    expect(parseKeyless('tinyfish-keyless',
        '{"result":{"content":[{"type":"text","text":"{\\"results\\":[{\\"title\\":\\"x\\",\\"url\\":\\"ftp://a\\"}]}"}]}}'),
        isEmpty);
  });
}
