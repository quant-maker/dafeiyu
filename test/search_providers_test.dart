import 'dart:convert';

import 'package:feiyu/companion/search_providers.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('每家都有自己的地址和 key 头', () {
    expect(providerEndpoint('tavily'), contains('api.tavily.com'));
    expect(providerEndpoint('exa'), contains('api.exa.ai'));
    expect(providerEndpoint('brave'), contains('api.search.brave.com'));
    expect(providerEndpoint('serper'), contains('serper.dev'));
    expect(providerEndpoint('free'), isNull);

    // Brave 不吃 Bearer
    expect(providerHeaders('brave', 'k1'), containsPair('x-subscription-token', 'k1'));
    expect(providerHeaders('tavily', 'k2'), containsPair('authorization', 'Bearer k2'));
  });

  test('请求体各自对得上（字段名各家不一样，不能抄）', () {
    expect(providerBody('tavily', 'q'), containsPair('max_results', 8));
    expect(providerBody('exa', 'q'), containsPair('numResults', 8));
    expect(providerBody('serper', 'q'), containsPair('num', 8));
    expect(providerBody('brave', 'q'), isNot(contains('max_results')));
  });

  test('Tavily 的结果解析', () {
    final body = jsonEncode({
      'results': [
        {
          'title': 'Kimi 月之暗面融资',
          'url': 'https://example.com/a',
          'content': '估值半年涨了七倍',
        },
        {'title': '', 'url': 'https://example.com/b'},
      ],
    });
    final hits = parseProviderResults('tavily', body);
    expect(hits, hasLength(1));
    expect(hits.first.title, 'Kimi 月之暗面融资');
    expect(hits.first.source, 'example.com');
    expect(hits.first.snippet, contains('七倍'));
  });

  test('Brave 的结果在 web.results 里', () {
    final body = jsonEncode({
      'web': {
        'results': [
          {'title': 'Brave 结果', 'url': 'https://b.example.com/x', 'description': '摘要在这'},
        ],
      },
    });
    final hits = parseProviderResults('brave', body);
    expect(hits.single.url, 'https://b.example.com/x');
    expect(hits.single.snippet, '摘要在这');
  });

  test('Serper 的结果叫 organic，链接字段叫 link', () {
    final body = jsonEncode({
      'organic': [
        {'title': 'Google 那条', 'link': 'https://g.example.com/y', 'snippet': '一段话'},
      ],
    });
    final hits = parseProviderResults('serper', body);
    expect(hits.single.url, 'https://g.example.com/y');
    expect(hits.single.title, 'Google 那条');
  });

  test('返回不是 JSON 就空手，不要抛异常把整轮聊死', () {
    expect(parseProviderResults('tavily', '<html>502</html>'), isEmpty);
    expect(parseProviderResults('tavily', '{"results": "oops"}'), isEmpty);
    expect(parseProviderResults('nope', '{"results":[]}'), isEmpty);
  });

  test('免 key 那档不需要 key，别逼主人填', () {
    expect(providerNeedsKey('free'), isFalse);
    expect(providerNeedsKey('tavily'), isTrue);
    expect(providerNeedsKey('unknown-provider'), isFalse);
  });
}
