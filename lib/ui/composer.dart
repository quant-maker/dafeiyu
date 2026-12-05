import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_svg/flutter_svg.dart';

import 'surfaces.dart';
import 'tokens.dart';

/// Chat input bar: a single frosted-glass layer holding the image, text,
/// microphone, and send/stop controls.
class Composer extends StatelessWidget {
  const Composer({
    super.key,
    required this.controller,
    required this.busy,
    required this.listening,
    required this.onImage,
    required this.onMic,
    required this.onSend,
    required this.onStop,
    required this.onSubmitted,
    this.focusNode,
    this.hint = '和大肥鱼说点什么…',
    this.inCall = false,
    this.onCall,
    this.onHangup,
    this.talkMode = false,
    this.onTalkStart,
    this.onTalkEnd,
    this.talkActive = false,
  });

  final TextEditingController controller;

  /// Owned by the page so focus survives rebuilds (and can be handed back
  /// after a send — submitting a `send`-action TextField drops focus).
  final FocusNode? focusNode;
  final bool busy;
  final bool listening;
  final VoidCallback onImage;
  final VoidCallback onMic;
  final VoidCallback onSend;
  final VoidCallback onStop;
  final ValueChanged<String>? onSubmitted;
  final String hint;

  /// True while the hands-free call loop is running.
  final bool inCall;
  final VoidCallback? onCall;
  final VoidCallback? onHangup;

  /// 微信式按住说话：长按麦克风开始录，松开发送，往上滑取消。
  /// 浏览器上用普通的点一下开始/再点一下结束更顺手，所以默认关闭。
  final bool talkMode;
  final VoidCallback? onTalkStart;

  /// [cancelled] 为 true 表示手指滑出取消区，这条不该发出去。
  final ValueChanged<bool>? onTalkEnd;
  final bool talkActive;

  @override
  Widget build(BuildContext context) {
    // 手机上输入框只剩几十 dp 宽，打三个字就换行：把「发图片 / 打电话」
    // 收进一个「＋」，只留麦克风和发送。
    final bool compact = MediaQuery.sizeOf(context).width < 480;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
      child: SafeArea(
        top: false,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadii.pill),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              decoration: BoxDecoration(
                color: AppPalette.composerSurface,
                borderRadius: BorderRadius.circular(AppRadii.pill),
                border: Border.all(
                  color: AppPalette.lineStrong.withValues(alpha: .10),
                ),
                boxShadow: AppShadows.soft,
              ),
              child: Row(
                children: <Widget>[
                  if (compact)
                    _PlusMenu(
                      onImage: busy ? null : onImage,
                      onCall: busy || inCall ? null : onCall,
                    )
                  else
                    GhostIconButton(
                      icon: Icons.add_photo_alternate_outlined,
                      tooltip: '发图片',
                      onPressed: busy ? null : onImage,
                    ),
                  Expanded(
                    child: TextField(
                      controller: controller,
                      focusNode: focusNode,
                      minLines: 1,
                      maxLines: 5,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (String value) {
                        final bool keepFocus = focusNode?.hasFocus ?? false;
                        onSubmitted?.call(value);
                        // 回车发送后 Flutter 会把输入框的焦点收走，下一句就得
                        // 先点一下。发送前有焦点，就在这里还回去。
                        if (keepFocus && focusNode != null) {
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (focusNode!.context != null) {
                              focusNode!.requestFocus();
                            }
                          });
                        }
                      },
                      style: AppType.body.copyWith(
                        color: AppPalette.text1,
                        fontSize: 14.5,
                      ),
                      decoration: InputDecoration(
                        hintText: hint,
                        hintStyle: AppType.caption.copyWith(
                          color: AppPalette.text3,
                        ),
                        border: InputBorder.none,
                        filled: false,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                    ),
                  ),
                  if (!inCall && !compact)
                    GhostIconButton(
                      icon: Icons.call_outlined,
                      tooltip: '打电话',
                      size: 36,
                      onPressed: busy ? null : onCall,
                    ),
                  // 她忙的时候仍然能打字：一打字，发送键就回来（发出去＝排队），
                  // 停止键一直在旁边。以前这里只有「停止」，等于把话堵回去了。
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: controller,
                    builder: (BuildContext context, TextEditingValue value, _) {
                      final bool hasDraft = value.text.trim().isNotEmpty;
                      return Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          if (!busy && talkMode)
                            _TalkButton(
                              active: talkActive,
                              onStart: onTalkStart,
                              onEnd: onTalkEnd,
                            )
                          else if (!busy)
                            GhostIconButton(
                              icon: listening
                                  ? Icons.stop_circle_outlined
                                  : Icons.mic_none,
                              tooltip: listening ? '停止' : '说话',
                              color: listening ? AppPalette.primary : null,
                              onPressed: onMic,
                            ),
                          if (inCall)
                            _HangupButton(onHangup: onHangup)
                          else if (busy) ...<Widget>[
                            GhostIconButton(
                              icon: Icons.stop_circle,
                              tooltip: '停止生成',
                              color: AppPalette.danger,
                              onPressed: onStop,
                            ),
                            if (hasDraft) _PressableSend(onSend: onSend, tooltip: '排队发送'),
                          ] else
                            _PressableSend(onSend: onSend),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 微信式「按住说话」按钮：长按开始录，松开发送，往上滑（或往左滑）取消。
class _TalkButton extends StatefulWidget {
  const _TalkButton({required this.active, this.onStart, this.onEnd});

  final bool active;
  final VoidCallback? onStart;
  final ValueChanged<bool>? onEnd;

  @override
  State<_TalkButton> createState() => _TalkButtonState();
}

class _TalkButtonState extends State<_TalkButton> {
  bool _pressing = false;
  bool _cancelArmed = false;

  /// 滑出这么远才算取消——太灵敏会误伤，太钝又滑不动。
  static const double _cancelDy = -56;
  static const double _cancelDx = -72;

  void _start(LongPressStartDetails _) {
    if (widget.onStart == null) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _pressing = true;
      _cancelArmed = false;
    });
    widget.onStart!.call();
  }

  void _move(LongPressMoveUpdateDetails d) {
    final double dy = d.offsetFromOrigin.dy;
    final double dx = d.offsetFromOrigin.dx;
    final bool armed = dy < _cancelDy || dx < _cancelDx;
    if (armed != _cancelArmed) {
      HapticFeedback.selectionClick();
      setState(() => _cancelArmed = armed);
    }
  }

  void _finish({required bool forcedCancel}) {
    if (!_pressing) return;
    final bool cancelled = forcedCancel || _cancelArmed;
    setState(() {
      _pressing = false;
      _cancelArmed = false;
    });
    widget.onEnd?.call(cancelled);
  }

  @override
  Widget build(BuildContext context) {
    final bool recording = widget.active || _pressing;
    final Color bg = _cancelArmed
        ? AppPalette.danger
        : recording
            ? AppPalette.primary
            : Colors.transparent;
    final Color fg = _cancelArmed || recording ? Colors.white : AppPalette.text2;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPressStart: _start,
      onLongPressMoveUpdate: _move,
      onLongPressEnd: (_) => _finish(forcedCancel: false),
      onLongPressCancel: () => _finish(forcedCancel: true),
      child: Tooltip(
        message: recording ? (_cancelArmed ? '松手取消' : '松手发送') : '按住说话',
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: bg,
            border: Border.all(
              color: recording ? Colors.transparent : AppPalette.lineStrong.withValues(alpha: .18),
            ),
          ),
          child: Icon(
            _cancelArmed
                ? Icons.close_rounded
                : recording
                    ? Icons.graphic_eq_rounded
                    : Icons.mic_none,
            size: 21,
            color: fg,
          ),
        ),
      ),
    );
  }
}

/// The 42px red hang-up button shown while in a call.
class _HangupButton extends StatelessWidget {
  const _HangupButton({required this.onHangup});

  final VoidCallback? onHangup;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 42,
      height: 42,
      child: IconButton(
        tooltip: '挂断',
        onPressed: onHangup,
        padding: EdgeInsets.zero,
        style: IconButton.styleFrom(
          fixedSize: const Size(42, 42),
          minimumSize: const Size(42, 42),
          backgroundColor: AppPalette.danger,
          hoverColor: AppPalette.danger.withValues(alpha: .88),
          highlightColor: AppPalette.danger.withValues(alpha: .78),
          shape: const CircleBorder(),
        ),
        icon: const Icon(
          Icons.call_end_rounded,
          size: 20,
          color: Colors.white,
        ),
      ),
    );
  }
}

/// The 42px outlined send button with a subtle press-in feedback.
class _PressableSend extends StatefulWidget {
  const _PressableSend({required this.onSend, this.tooltip = '发送'});

  final VoidCallback onSend;
  final String tooltip;

  @override
  State<_PressableSend> createState() => _PressableSendState();
}

class _PressableSendState extends State<_PressableSend> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _setPressed(true),
      onTapCancel: () => _setPressed(false),
      onTapUp: (_) => _setPressed(false),
      onTap: widget.onSend,
      child: AnimatedScale(
        scale: _pressed ? .96 : 1,
        duration: const Duration(milliseconds: 120),
        child: Tooltip(
          message: widget.tooltip,
          child: Container(
            width: 42,
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppPalette.ink,
              border: Border.all(
                color: AppPalette.primary.withValues(alpha: .35),
                width: 1,
              ),
            ),
            child: SizedBox(
              width: 20,
              height: 20,
              child: SvgPicture.asset(
                'assets/icons/send.svg',
                fit: BoxFit.contain,
                colorFilter: ColorFilter.mode(
                  AppPalette.primary,
                  BlendMode.srcIn,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 手机上的「＋」：发图片和打电话收在这里。
class _PlusMenu extends StatelessWidget {
  const _PlusMenu({required this.onImage, required this.onCall});

  final VoidCallback? onImage;
  final VoidCallback? onCall;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      key: const ValueKey<String>('composer-plus'),
      tooltip: '更多',
      padding: EdgeInsets.zero,
      icon: const Icon(Icons.add_circle_outline, size: 22, color: AppPalette.text2),
      color: AppPalette.surfaceHi,
      onSelected: (String value) {
        if (value == 'image') onImage?.call();
        if (value == 'call') onCall?.call();
      },
      itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
        const PopupMenuItem<String>(
          value: 'image',
          child: Row(
            children: <Widget>[
              Icon(Icons.add_photo_alternate_outlined, size: 19, color: AppPalette.text2),
              SizedBox(width: 12),
              Text('发图片'),
            ],
          ),
        ),
        const PopupMenuItem<String>(
          value: 'call',
          child: Row(
            children: <Widget>[
              Icon(Icons.call_outlined, size: 19, color: AppPalette.text2),
              SizedBox(width: 12),
              Text('打电话'),
            ],
          ),
        ),
      ],
    );
  }
}
