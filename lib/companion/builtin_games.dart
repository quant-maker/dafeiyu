/// 内置作品：不是她写的，是 App 自带的。
///
/// 为什么单独一套：内置作品不进 `shared_preferences`（65KB 的 HTML 塞进去
/// 每次读写都要序列化一遍），而是走 Flutter asset；也不出现在「改版」流程里，
/// 她只能读，不能覆盖。
library;

import 'package:flutter/services.dart' show rootBundle;

class BuiltinGame {
  const BuiltinGame({
    required this.id,
    required this.title,
    required this.note,
    required this.asset,
    this.landscapeHint = false,
  });

  final String id;
  final String title;

  /// 列表里那一行小字。
  final String note;

  /// Flutter asset 路径。
  final String asset;

  /// 手机上横屏才看得全（射击游戏就是这样）。
  final bool landscapeHint;
}

const List<BuiltinGame> kBuiltinGames = <BuiltinGame>[
  BuiltinGame(
    id: 'builtin:dust_breach',
    title: '荒漠突围',
    note: '第一人称射击 · 不限时 · 5 种武器 · 可开无敌 · 建议横屏',
    asset: 'assets/games/dust_breach.html',
    landscapeHint: true,
  ),
];

BuiltinGame? builtinGameById(String id) {
  for (final BuiltinGame game in kBuiltinGames) {
    if (game.id == id) return game;
  }
  return null;
}

/// 读内置作品的 HTML。asset 丢了就返回空串，调用方按「打不开」处理，
/// 不要假装它能玩。
Future<String> loadBuiltinHtml(String id) async {
  final BuiltinGame? game = builtinGameById(id);
  if (game == null) return '';
  try {
    return await rootBundle.loadString(game.asset);
  } catch (_) {
    return '';
  }
}
