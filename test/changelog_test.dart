import 'package:feiyu/companion/changelog.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('她会知道自己这一版改了什么，不会把老功能说成新变化', () {
    final note = versionNote(facts: 12, footprints: 30);
    expect(note, contains('你现在是 v$kFeiyuVersion'));
    // 只报最近几版，别把半年的账全倒出来——断言当前版本出现即可。
    expect(note, contains(kChangeNotes.first.version));
    expect(note, contains('别把老功能说成新变化'));
  });

  test('记性不许自己打等级，要按真实条数说', () {
    final note = versionNote(facts: 12, footprints: 30);
    expect(note, contains('没有「记性等级」'));
    expect(note, contains('记着 12 条关于他的事'));
    expect(note, contains('30 条足迹'));
  });

  test('记忆关掉时就不提条数', () {
    final note = versionNote(facts: 0, footprints: 0, memoryEnabled: false);
    expect(note, isNot(contains('记性等级')));
    expect(note, isNot(contains('条关于他的事')));
  });

  test('改动清单只带最近几版，别把半年的账全倒出来', () {
    final note = versionNote(facts: 3, footprints: 3);
    final listed = kChangeNotes.where((e) => note.contains('v${e.version}：')).length;
    expect(listed, lessThanOrEqualTo(3));
  });
}
