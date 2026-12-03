/// 定时任务存在哪儿：shared_preferences 里一段 JSON。
///
/// 没走 drift 是有意的：这张表要能跟着「重装 App 前导出的备份」一起走，
/// 而且条目少（最多几十条），不值得为它改库结构、重跑 build_runner。
library;

import 'package:shared_preferences/shared_preferences.dart';

import 'schedule.dart';

const String kScheduleKey = 'feiyu.schedules.v1';

class ScheduleStore {
  ScheduleStore({SharedPreferences? prefs}) : _prefs = prefs;

  SharedPreferences? _prefs;

  Future<SharedPreferences> _open() async => _prefs ??= await SharedPreferences.getInstance();

  Future<List<ScheduleItem>> load() async {
    final SharedPreferences prefs = await _open();
    return ScheduleItem.decodeList(prefs.getString(kScheduleKey) ?? '');
  }

  Future<void> save(List<ScheduleItem> items) async {
    final SharedPreferences prefs = await _open();
    await prefs.setString(kScheduleKey, ScheduleItem.encodeList(items));
  }
}
