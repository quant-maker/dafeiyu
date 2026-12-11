/// 一份「文件为主、系统存储每次也写」的键值存储。
///
/// 为什么要这个东西：0.74 设置、0.77 对话、0.78.1 作品，三次都是同一个病——
/// 数据只写 `SharedPreferences`，而那条 Pigeon 通道在主人手机上会整条断掉，
/// 断的时候**不报错**，读到的就是空。每次都是"他说某一块丢了，我再单独修那一块"，
/// 结果一共踩了三次。
///
/// 现在规矩统一在一处：
/// * 写：文件写一份（`kv/<key>.json`），prefs 存原文再写一份，哪条成了都算存住；
/// * 读：先文件，文件没有才看 prefs（老数据就是这条路），读到了顺手迁进文件；
/// * 删：文件写 `null`（明确表示"这条不存在"），prefs 一起删；
/// * 文件层在 `flutter test` 里整层短路 → 测试自动走 prefs mock，老测试不用改。
///
/// 以后新增任何"要活过重启"的本地数据，都走这里，别再自己 `getInstance()`。
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:shared_preferences/shared_preferences.dart';

import 'settings_file.dart';

class KvStore {
  KvStore._();

  /// 注入缝（测试用）。默认就是真实的文件层。
  static Future<String?> Function(String name) reader = readNamedJson;
  static Future<SettingsWriteResult> Function(String name, String json) writer =
      writeNamedJson;

  /// 注入缝：测试里换成一个会抛的实现，就能模拟"通道全断"。
  static Future<SharedPreferences> Function()? prefsLoader;

  /// 键名转文件名：只保留字母数字和 `._-`，其余压成下划线。
  static String fileName(String key) =>
      'kv/${key.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_')}.json';

  static Future<SharedPreferences?> _prefs() async {
    try {
      final Future<SharedPreferences> Function() loader =
          prefsLoader ?? SharedPreferences.getInstance;
      return await loader();
    } catch (e) {
      debugPrint('[moss] kv prefs 通道不可用：$e');
      return null;
    }
  }

  /// 读文件层；返回 `(found, value)`，`found=false` 表示文件里没有这条。
  static Future<({bool found, String? value})> _readFile(String key) async {
    try {
      final String? raw = await reader(fileName(key));
      if (raw == null || raw.trim().isEmpty) {
        return (found: false, value: null);
      }
      final Object? decoded = jsonDecode(raw);
      if (decoded is String) return (found: true, value: decoded);
      // `null` 是"明确删掉了"，别再回头找 prefs，不然删了又冒出来。
      return (found: true, value: null);
    } catch (e) {
      debugPrint('[moss] kv 文件读不了（$key）：$e');
      return (found: false, value: null);
    }
  }

  static Future<bool> _writeFile(String key, String? value) async {
    try {
      final SettingsWriteResult r = await writer(
        fileName(key),
        jsonEncode(value),
      );
      return r.ok;
    } catch (e) {
      debugPrint('[moss] kv 文件写不进去（$key）：$e');
      return false;
    }
  }

  static Future<bool> _writePrefs(String key, String? value) async {
    final SharedPreferences? p = await _prefs();
    if (p == null) return false;
    try {
      if (value == null) {
        await p.remove(key);
        return true;
      }
      return await p.setString(key, value);
    } catch (e) {
      debugPrint('[moss] kv prefs 写不进去（$key）：$e');
      return false;
    }
  }

  /// 读一条字符串。文件优先，其次 prefs（读到就迁进文件）。
  static Future<String?> getString(String key) async {
    final ({bool found, String? value}) file = await _readFile(key);
    if (file.found) return file.value;

    final SharedPreferences? p = await _prefs();
    if (p == null) return null;
    String? raw;
    try {
      raw = p.getString(key);
    } catch (e) {
      debugPrint('[moss] kv prefs 读不了（$key）：$e');
      return null;
    }
    if (raw != null) {
      // 老数据只在 prefs 里：顺手搬一份到文件，以后不靠那条通道。
      unawaited(_writeFile(key, raw));
    }
    return raw;
  }

  /// 写一条字符串：两条路都写，哪条成了都算存住。
  static Future<bool> setString(String key, String value) async {
    final bool fileOk = await _writeFile(key, value);
    final bool prefsOk = await _writePrefs(key, value);
    return fileOk || prefsOk;
  }

  static Future<void> remove(String key) async {
    await _writeFile(key, null);
    await _writePrefs(key, null);
  }

  /// 字符串列表（内部就是一段 JSON 数组的字符串）。
  static Future<List<String>?> getStringList(String key) async {
    final String? raw = await getString(key);
    if (raw == null) return null;
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is List) {
        return <String>[for (final Object? e in decoded) '$e'];
      }
    } catch (_) {}
    return null;
  }

  static Future<bool> setStringList(String key, List<String> value) =>
      setString(key, jsonEncode(value));
}
