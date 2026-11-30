import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../main.dart' show Message;
import 'bubble.dart';
import 'tokens.dart';

/// Formats [at] as `HH:mm`, prefixed with `M月d日 ` when it is not today.
/// Hand-rolled to avoid a dependency on `intl`.
String _timeLabel(DateTime at) {
  final DateTime now = DateTime.now();
  final bool today =
      at.year == now.year && at.month == now.month && at.day == now.day;
  final String hh = at.hour.toString().padLeft(2, '0');
  final String mm = at.minute.toString().padLeft(2, '0');
  return today ? '$hh:$mm' : '${at.month}月${at.day}日 $hh:$mm';
}

/// Scrollable chat history rendered as a list of [MessageBubble]s.
///
/// The list owns no state: the owning page supplies the messages, streaming
/// flags and the image-open callback.
class MessageList extends StatelessWidget {
  const MessageList({
    super.key,
    required this.messages,
    required this.busy,
    required this.waitingFirstToken,
    required this.onOpenImage,
    this.padding,
    this.controller,
    this.avatarBase64,
    this.userAvatarBase64,
    this.selectionMode = false,
    this.selected = const <int>{},
    this.onToggleSelected,
    this.onStartSelection,
  });

  final List<Message> messages;
  final bool busy;
  final bool waitingFirstToken;
  final void Function(String) onOpenImage;
  final EdgeInsets? padding;
  final ScrollController? controller;
  final String? avatarBase64;
  final String? userAvatarBase64;

  /// 多选模式：长按一条进来，之后点谁选谁，顶部那条栏负责复制。
  final bool selectionMode;
  final Set<int> selected;
  final void Function(int index)? onToggleSelected;
  final void Function(int index)? onStartSelection;

  @override
  Widget build(BuildContext context) {
    final EdgeInsets effectivePadding =
        padding ??
        EdgeInsets.fromLTRB(
          0,
          MediaQuery.of(context).padding.top,
          0,
          20,
        );

    return ListView.builder(
      controller: controller,
      padding: effectivePadding,
      itemCount: messages.length,
      itemBuilder: (BuildContext context, int i) {
        final Message m = messages[i];
        final bool mine = m.role == 'user';
        final bool typing =
            !mine && busy && waitingFirstToken && m.content.isEmpty;
        final bool showName =
            !mine && (i == 0 || messages[i - 1].role != 'assistant');
        final bool showTime =
            i == 0 ||
            m.at.difference(messages[i - 1].at).inMinutes >= 5;
        final double gap;
        if (i == 0) {
          gap = 0;
        } else if (messages[i - 1].role == m.role) {
          gap = 4;
        } else {
          gap = 14;
        }

        final String? b64 = m.imageBase64;
        final Widget? image = b64 == null
            ? null
            : _MessageImage(
                key: ValueKey<String>(b64),
                base64: b64,
                width: mine ? 170 : 260,
                onTap: () => onOpenImage(b64),
              );
        final bool isLast = i == messages.length - 1;
        final bool showCaret =
            isLast && busy && !waitingFirstToken && m.role == 'assistant';

        Widget bubble = MessageBubble(
          content: m.content,
          mine: mine,
          showName: showName,
          image: image,
          typing: typing,
          trailing: showCaret ? const StreamingCaret() : null,
          avatarBase64: avatarBase64,
          userAvatarBase64: userAvatarBase64,
        );
        if (isLast) {
          bubble = TweenAnimationBuilder<double>(
            key: ValueKey<Message>(messages.last),
            tween: Tween<double>(begin: .6, end: 1),
            duration: AppDurations.entrance,
            curve: Curves.easeOutCubic,
            builder: (BuildContext context, double v, Widget? child) {
              return Opacity(
                opacity: v,
                child: Transform.translate(
                  offset: Offset(0, 6 * (1 - v)),
                  child: child,
                ),
              );
            },
            child: bubble,
          );
        }

        if (selectionMode || onStartSelection != null) {
          final bool picked = selected.contains(i);
          // 多选时气泡里的可选文本会把点击吃掉（它在监听自己的选择手势），
          // 所以先把内容让出去，让这一层拿点击——这时候本来也不需要选字。
          final Widget content = selectionMode ? IgnorePointer(child: bubble) : bubble;
          bubble = GestureDetector(
            behavior: HitTestBehavior.opaque,
            onLongPress: () {
              if (selectionMode) {
                onToggleSelected?.call(i);
              } else {
                onStartSelection?.call(i);
              }
            },
            onTap: selectionMode ? () => onToggleSelected?.call(i) : null,
            child: Stack(
              children: <Widget>[
                if (picked)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: ColoredBox(
                        color: AppPalette.primary.withValues(alpha: .10),
                      ),
                    ),
                  ),
                content,
                if (selectionMode)
                  Positioned(
                    top: 6,
                    left: mine ? null : 10,
                    right: mine ? 10 : null,
                    child: IgnorePointer(
                      child: Icon(
                        picked
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_unchecked,
                        size: 18,
                        color: picked ? AppPalette.primary : AppPalette.text3,
                      ),
                    ),
                  ),
              ],
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (showTime)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Center(
                  child: Text(
                    _timeLabel(m.at),
                    key: ValueKey<String>('time-$i'),
                    style: AppType.caption.copyWith(color: AppPalette.text3),
                  ),
                ),
              ),
            Padding(
              padding: EdgeInsets.only(top: gap),
              child: bubble,
            ),
          ],
        );
      },
    );
  }
}

/// Decodes its base64 image exactly once, then reuses the bytes on rebuild.
class _MessageImage extends StatefulWidget {
  const _MessageImage({
    super.key,
    required this.base64,
    required this.width,
    required this.onTap,
  });

  final String base64;
  final double width;
  final VoidCallback onTap;

  @override
  State<_MessageImage> createState() => _MessageImageState();
}

class _MessageImageState extends State<_MessageImage> {
  late Uint8List _bytes;

  @override
  void initState() {
    super.initState();
    _bytes = base64Decode(widget.base64);
  }

  @override
  void didUpdateWidget(_MessageImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.base64 != oldWidget.base64) {
      _bytes = base64Decode(widget.base64);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      child: Image.memory(
        _bytes,
        width: widget.width,
        fit: BoxFit.contain,
      ),
    );
  }
}
