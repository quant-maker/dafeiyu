/// 定时任务存在哪儿：shared_preferences 里一段 JSON。
///
/// 没走 drift 是有意的：这张表要能跟着「重装 App 前导出的备份」一起走，
/// 而且条目少（最多几十条），不值得为它改库结构、重跑 build_runner。
library;

import '../settings/kv_store.dart';

import 'schedule.dart';

const String kScheduleKey = 'moss.schedules.v1';

class ScheduleStore {
  const ScheduleStore();

  Future<List<ScheduleItem>> load() async =>
      ScheduleItem.decodeList(await KvStore.getString(kScheduleKey) ?? '');

  Future<void> save(List<ScheduleItem> items) async {
    await KvStore.setString(kScheduleKey, ScheduleItem.encodeList(items));
  }
}
