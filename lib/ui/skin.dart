import 'package:flutter/material.dart';

import 'tokens.dart';

/// 皮肤（主题）。
///
/// 一套皮肤不只是换个 logo：底色、主色、环境光、莲花的样子、浏览器标签上的
/// 名字都跟着换。做这件事的杠杆是 [AppPalette] 的可变静态色——换皮肤就是
/// 重新给它们赋值，然后从根上重建一次，全应用 300 多处用色的地方一起变。
///
/// 文字色（text1–4）和危险色不在皮肤范围内：可读性和"出错"的含义，
/// 不该为了好看让步。
enum MossSkin { moss, glaze }

extension MossSkinInfo on MossSkin {
  String get id => switch (this) {
        MossSkin.moss => 'moss',
        MossSkin.glaze => 'glaze',
      };

  String get name => switch (this) {
        MossSkin.moss => '苔藓',
        MossSkin.glaze => '琉璃',
      };

  /// 设置里那一行小字：讲清"换掉的是什么"，不只是颜色。
  String get blurb => switch (this) {
        MossSkin.moss => '最初的绿：石头上的苔，雨夜的玻璃。',
        MossSkin.glaze => '七彩琉璃：底色转紫，莲花会流动，灯也偏冷。',
      };

  /// 浏览器标签 / 窗口标题。
  String get webTitle => switch (this) {
        MossSkin.moss => 'Moss',
        MossSkin.glaze => 'Moss · 琉璃',
      };

  AppPalette get palette => switch (this) {
        MossSkin.moss => const AppPalette(),
        MossSkin.glaze => const AppPalette(
            ink: Color(0xFF06050A),
            surface: Color(0xFF0C0912),
            surfaceAlt: Color(0xFF141020),
            surfaceHi: Color(0xFF1E1729),
            primary: Color(0xFFC9A9FF),
            primaryDeep: Color(0xFF8E6BE0),
            primaryInk: Color(0xFF1A0C2C),
            accent: Color(0xFF7BE3D6),
            warm: Color(0xFFF2CBE8),
            warmDeep: Color(0xFFC79AC7),
            mint: Color(0xFFAFD4FF),
            line: Color(0x1AF2F5F3),
            lineStrong: Color(0x2AF2F5F3),
            bubbleSurface: Color(0xFF171122),
            bubbleMine: Color(0xFF221A31),
            composerSurface: Color(0xE60A0710),
          ),
      };

  /// 换上去之后，默认头像那朵莲要不要变成会流动的琉璃。
  bool get glazeAvatar => this == MossSkin.glaze;

  /// 环境光（场景里的两团光）：一冷一暖，按皮肤换。
  Color get glowWarm => switch (this) {
        MossSkin.moss => const Color(0xFFFFE2B8),
        MossSkin.glaze => const Color(0xFFFFC8F0),
      };

  Color get glowCool => switch (this) {
        MossSkin.moss => const Color(0xFF8FD3C4),
        MossSkin.glaze => const Color(0xFF9AD4FF),
      };
}

MossSkin skinFromId(String? id) {
  return MossSkin.values.firstWhere(
    (MossSkin s) => s.id == id,
    orElse: () => MossSkin.moss,
  );
}

/// 当前皮肤。改它要连带 [AppPalette.applySkin]——统一走 [applySkin]。
final ValueNotifier<MossSkin> activeSkin = ValueNotifier<MossSkin>(MossSkin.moss);

/// 切皮肤：先换配色，再通知重建。
void applySkin(MossSkin skin) {
  activeSkin.value = skin;
  AppPalette.applySkin(skin.palette);
}

/// 从设置里读到皮肤后调用；重复调用无副作用。
void syncSkin(String? id) {
  final MossSkin next = skinFromId(id);
  if (next == activeSkin.value) {
    AppPalette.applySkin(next.palette);
    return;
  }
  applySkin(next);
}
