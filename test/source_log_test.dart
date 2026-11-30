import 'package:feiyu/companion/source_log.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

SourceNote note(
  String title,
  String snippet, {
  String url = '',
  String query = '',
  DateTime? at,
}) =>
    SourceNote(
      title: title,
      url: url,
      snippet: snippet,
      query: query,
      at: at ?? DateTime(2026, 11, 30, 15, 4),
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  group('记下读过的东西', () {
    test('空档案里什么也找不到', () async {
      final log = SourceLog.empty();
      expect(log.length, 0);
      expect(log.find('16.9%'), isEmpty);
    });

    test('记住了就能按关键词找回来', () async {
      final log = SourceLog.empty();
      await log.remember(<SourceNote>[
        note('AI 版金融创新：CDO vs CCO', '算力信用被做成可交易的结构，16.9% 的折价率',
            url: 'https://wallstreetcn.com/a/1', query: '算力 次贷'),
      ]);
      expect(log.length, 1);
      final hits = log.find('16.9%');
      expect(hits, hasLength(1));
      expect(hits.single.url, 'https://wallstreetcn.com/a/1');
    });

    test('中文连写也能对上：算力信用次贷 → 正文里的「算力」「次贷」', () async {
      final log = SourceLog.empty();
      await log.remember(<SourceNote>[
        note('租算力的生意', '数据中心把未来的算力预售出去，这笔账能不能兑现要打问号'),
        note('次贷是怎么回事', '2008 年的次贷，和现在的算力预售不是一回事'),
      ]);
      final hits = log.find('算力 次贷');
      expect(hits.length, greaterThanOrEqualTo(2));
      // 两个词都沾的那条排前面
      expect(hits.first.snippet, contains('算力'));
    });

    test('地址相同的只留一条，但摘要更全的会更新上来', () async {
      final log = SourceLog.empty();
      await log.remember(<SourceNote>[
        note('标题', '短', url: 'https://a.com/x'),
      ]);
      await log.remember(<SourceNote>[
        note('标题', '长一点的摘要，包含了 16.9% 这个数', url: 'https://a.com/x'),
      ]);
      expect(log.length, 1);
      expect(log.find('16.9%'), hasLength(1));
    });

    test('完全不沾的不丢进来', () async {
      final log = SourceLog.empty();
      await log.remember(<SourceNote>[note('吃鱼的做法', '清蒸最好吃')]);
      expect(log.find('量子计算'), isEmpty);
      expect(log.find('清蒸'), hasLength(1));
    });

    test('能存能读，重开也还在', () async {
      final first = SourceLog.empty();
      await first.remember(<SourceNote>[
        note('存下来的一条', '关于算力信用的 16.9%', url: 'https://b.com/y'),
      ]);
      final second = await SourceLog.load();
      expect(second.length, 1);
      expect(second.find('算力信用').single.url, 'https://b.com/y');
    });

    test('坏存档当空的，不炸', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        SourceLog.key: 'not json at all',
      });
      final log = await SourceLog.load();
      expect(log.length, 0);
    });

    test('最多留 240 条，新的在前', () async {
      final log = SourceLog.empty();
      await log.remember(<SourceNote>[
        for (var i = 0; i < 300; i++)
          note('第 $i 条', '摘要 $i', url: 'https://c.com/$i',
              at: DateTime(2026, 11, 1).add(Duration(minutes: i))),
      ]);
      expect(log.length, SourceLog.maxItems);
      expect(log.items.first.title, '第 299 条');
    });

    test('空手的那次也留档：能查到「我搜过什么、为什么没成」', () async {
      final log = SourceLog.empty();
      await log.remember(<SourceNote>[
        note('搜过：算力信用 次贷 16.9%', '这次没搜到东西（DuckDuckGo、百度（安全验证））',
            query: '算力信用 次贷 16.9%'),
      ]);
      final hits = log.find('算力信用');
      expect(hits, hasLength(1));
      expect(hits.single.snippet, contains('没搜到'));
      expect(log.find('16.9%'), isNotEmpty);
    });

    test('心跳刷到的标题也查得到，而且带链接', () async {
      final log = SourceLog.empty();
      await log.remember(<SourceNote>[
        note('整个周末，硅谷都在刷屏这封信', '华尔街见闻',
            url: 'https://wallstreetcn.com/articles/3750000', query: '（我自己刷到的）'),
      ]);
      final hit = log.find('硅谷 刷屏').single;
      expect(hit.url, contains('wallstreetcn.com'));
      expect(hit.query, '（我自己刷到的）');
    });

    test('给她的那行带日期和地址', () {
      final n = note('标题在这', '摘要', url: 'https://d.com/z',
          at: DateTime(2026, 11, 5, 9, 7));
      expect(n.label, contains('11-05 09:07'));
      expect(n.label, contains('https://d.com/z'));
    });
  });
}
