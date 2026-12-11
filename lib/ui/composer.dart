import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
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
    required this.onTalkStart,
    required this.onTalkEnd,
    required this.onSend,
    required this.onStop,
    required this.onSubmitted,
    this.focusNode,
    this.hint = '跟 Moss 说点什么…',
    this.inCall = false,
    this.onCall,
    this.onHangup,
  });

  final TextEditingController controller;

  /// Owned by the page so focus survives rebuilds (and can be handed back
  /// after a send — submitting a `send`-action TextField drops focus).
  final FocusNode? focusNode;
  final bool busy;
  final bool listening;
  final VoidCallback onImage;
  /// 按住麦克风开始录音；松手时回调（上滑取消传 true）。
  /// 微信那套语义：按住说、松手发、往上拖取消。按两次那种交互没人用得顺手。
  final VoidCallback onTalkStart;
  final void Function(bool cancelled) onTalkEnd;
  final VoidCallback onSend;
  final VoidCallback onStop;
  final ValueChanged<String>? onSubmitted;
  final String hint;

  /// True while the hands-free call loop is running.
  final bool inCall;
  final VoidCallback? onCall;
  final VoidCallback? onHangup;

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
                  // 他忙的时候仍然能打字：一打字，发送键就回来（发出去＝排队），
                  // 停止键一直在旁边。以前这里只有「停止」，等于把话堵回去了。
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: controller,
                    builder: (BuildContext context, TextEditingValue value, _) {
                      final bool hasDraft = value.text.trim().isNotEmpty;
                      return Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          if (!busy)
                            _HoldToTalkButton(
                              listening: listening,
                              onStart: onTalkStart,
                              onEnd: onTalkEnd,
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

/// 按住说话：按下开始录，松手发送，往上拖过阈值松手＝取消。
///
/// 为什么不用长按手势识别器：`onLongPress` 要等 500ms 才触发，
/// 手指按下去那半秒的空白正是「按了没反应」的来源。这里用
/// `onTapDown/onTapUp/onTapCancel` + 拖动位移自己算，
/// 按下去的瞬间就开始录。
class _HoldToTalkButton extends StatefulWidget {
  const _HoldToTalkButton({
    required this.listening,
    required this.onStart,
    required this.onEnd,
  });

  final bool listening;
  final VoidCallback onStart;
  final void Function(bool cancelled) onEnd;

  @override
  State<_HoldToTalkButton> createState() => _HoldToTalkButtonState();
}

class _HoldToTalkButtonState extends State<_HoldToTalkButton> {
  bool _holding = false;
  bool _cancelling = false;

  /// 手指往上移这么多（逻辑像素）就算「取消」。
  static const double _cancelDy = -56;

  void _begin() {
    if (_holding) return;
    setState(() {
      _holding = true;
      _cancelling = false;
    });
    widget.onStart();
  }

  void _update(Offset position) {
    if (!_holding) return;
    final bool now = position.dy < _cancelDy;
    if (now != _cancelling) setState(() => _cancelling = now);
  }

  void _finish() {
    if (!_holding) return;
    final bool cancelled = _cancelling;
    setState(() {
      _holding = false;
      _cancelling = false;
    });
    widget.onEnd(cancelled);
  }

  void _abort() {
    if (!_holding) return;
    setState(() {
      _holding = false;
      _cancelling = false;
    });
    widget.onEnd(true);
  }

  @override
  Widget build(BuildContext context) {
    final bool active = _holding || widget.listening;
    final Color color = _cancelling
        ? AppPalette.danger
        : (active ? AppPalette.primary : AppPalette.text2);
    return Listener(
      onPointerDown: (PointerDownEvent _) => _begin(),
      onPointerMove: (PointerMoveEvent e) => _update(e.localPosition),
      onPointerUp: (PointerUpEvent _) => _finish(),
      onPointerCancel: (PointerCancelEvent _) => _abort(),
      child: Tooltip(
        message: _holding
            ? (_cancelling ? '松手取消' : '松手发送，上滑取消')
            : '按住说话；也可以点一下开始，说完再点一下',
        child: SizedBox(
          width: 42,
          height: 42,
          child: Center(
            child: AnimatedScale(
              scale: _holding ? 1.18 : 1,
              duration: const Duration(milliseconds: 120),
              child: Icon(
                _cancelling ? Icons.close_rounded : Icons.mic_none,
                size: 21,
                color: color,
              ),
            ),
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
      icon: Icon(Icons.add_circle_outline, size: 22, color: AppPalette.text2),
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
