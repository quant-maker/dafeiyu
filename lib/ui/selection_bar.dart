import 'package:flutter/material.dart';

import 'tokens.dart';

/// 多选复制时的顶栏：退出、已选数量、全选、复制。
///
/// 独立成一个 widget 而不是私藏在页面里，一是这栏纯展示加三个回调、
/// 好测；二是页面那边的 build 已经够长了。
class SelectionBar extends StatelessWidget implements PreferredSizeWidget {
  const SelectionBar({
    super.key,
    required this.selectedCount,
    required this.total,
    required this.onExit,
    required this.onSelectAll,
    required this.onCopy,
  });

  /// 已勾了几条。
  final int selectedCount;

  /// 一共几条可以勾（空的、只有图片的不算）。
  final int total;

  final VoidCallback onExit;
  final VoidCallback onSelectAll;
  final VoidCallback onCopy;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final bool all = total > 0 && selectedCount >= total;
    return AppBar(
      backgroundColor: Colors.transparent,
      elevation: 0,
      automaticallyImplyLeading: false,
      leading: IconButton(
        key: const ValueKey('selection-exit'),
        tooltip: '退出多选',
        icon: const Icon(Icons.close_rounded),
        onPressed: onExit,
      ),
      title: Text(
        '已选 $selectedCount 条',
        key: const ValueKey('selection-count'),
        style: AppType.title.copyWith(fontSize: 16),
      ),
      actions: <Widget>[
        TextButton(
          key: const ValueKey('selection-all'),
          onPressed: (all || total == 0) ? null : onSelectAll,
          child: Text(all ? '已全选' : '全选'),
        ),
        Padding(
          padding: const EdgeInsets.only(right: 10, left: 4),
          child: FilledButton.icon(
            key: const ValueKey('selection-copy'),
            onPressed: selectedCount == 0 ? null : onCopy,
            icon: const Icon(Icons.copy_all_rounded, size: 16),
            label: const Text('复制'),
          ),
        ),
      ],
    );
  }
}
