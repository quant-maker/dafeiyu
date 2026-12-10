import 'dart:async';
import 'dart:typed_data';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:video_player/video_player.dart';

import '../ui/skin.dart';
import '../ui/tokens.dart';

/// Where the character currently is in her little life.
enum SceneMood { idle, listening, thinking, speaking, away }

/// The room behind the conversation.
///
/// The picture does **not** follow the phone: parallax felt seasick when held in
/// hand. It stays still; only a slow warm bloom drifts across it so the room
/// reads as lit rather than frozen.
///
/// Assets (all optional, first match wins):
///   room.webp / room.jpg / room.png  — the room
///   room.mp4                         — a looping room clip (wins over stills)
///   idle.mp4 / talk.mp4 / think.mp4  — her, for state changes
class SceneStage extends StatefulWidget {
  final SceneMood mood;
  final Widget child;
  final bool enabled;

  /// 0 = leave the room as bright as it is, 1 = nearly black.
  final double dim;

  /// Chosen room picture path (empty = auto-detect).
  final String image;

  /// 运行时生成的背景（ComfyUI 出的图 / 他挑的图）。有它就用它，忽略 [image]。
  ///
  /// 走内存而不是文件：Web 上没有可写的文件系统，写两套路径不如让调用方
  /// 存 base64 进设置，画面这边只管解码。
  final Uint8List? imageBytes;

  const SceneStage({
    super.key,
    required this.mood,
    required this.child,
    this.enabled = true,
    this.dim = .25,
    this.image = '',
    this.imageBytes,
  });

  @override
  State<SceneStage> createState() => _SceneStageState();
}

class _SceneStageState extends State<SceneStage> with TickerProviderStateMixin {
  final Map<String, VideoPlayerController> _clips = {};
  final Map<String, bool> _available = {};
  String _current = 'idle';
  String? _roomImage;

  late final AnimationController _breathe;
  late final AnimationController _fade;
  late final AnimationController _light;

  /// 默认房间：手绘的雨夜玻璃。老的那张（room.webp）还在包里，
  /// 只是排在后面——想换回去在设置里挑。
  static const _imageCandidates = [
    'assets/scene/room-glass.webp',
    'assets/scene/room.webp',
    'assets/scene/room.jpg',
    'assets/scene/room.png',
  ];

  static const _candidates = <String, String>{
    'room': 'assets/scene/room.mp4',
    'idle': 'assets/scene/idle.mp4',
    'talk': 'assets/scene/talk.mp4',
    'think': 'assets/scene/think.mp4',
    'away': 'assets/scene/away.mp4',
  };

  @override
  void initState() {
    super.initState();
    _breathe = AnimationController(vsync: this, duration: const Duration(seconds: 5))..repeat(reverse: true);
    _fade = AnimationController(vsync: this, duration: const Duration(milliseconds: 600), value: 1);
    _light = AnimationController(vsync: this, duration: const Duration(seconds: 26))..repeat();
    _loadClips();
    _detectRoomImage();
  }

  Future<void> _detectRoomImage() async {
    if (widget.imageBytes != null) {
      if (mounted) setState(() => _roomImage = '');
      return;
    }
    if (widget.image.isNotEmpty) {
      try {
        await rootBundle.load(widget.image);
        if (mounted) setState(() => _roomImage = widget.image);
        return;
      } catch (_) {
        // fall through to auto-detection
      }
    }
    for (final path in _imageCandidates) {
      try {
        await rootBundle.load(path);
        if (mounted) setState(() => _roomImage = path);
        return;
      } catch (_) {
        // try the next one
      }
    }
  }

  Future<void> _loadClips() async {
    for (final entry in _candidates.entries) {
      try {
        final controller = VideoPlayerController.asset(entry.value);
        await controller.initialize();
        await controller.setLooping(true);
        await controller.setVolume(0);
        _clips[entry.key] = controller;
        _available[entry.key] = true;
        if (entry.key == 'room' || entry.key == 'idle') unawaited(controller.play());
      } catch (_) {
        _available[entry.key] = false;
      }
    }
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(covariant SceneStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The picker can change which picture is used while the stage is alive.
    if (oldWidget.image != widget.image ||
        !identical(oldWidget.imageBytes, widget.imageBytes)) {
      _roomImage = null;
      _detectRoomImage();
    }
    final want = switch (widget.mood) {
      SceneMood.idle => 'idle',
      SceneMood.listening => 'idle',
      SceneMood.thinking => 'think',
      SceneMood.speaking => 'talk',
      SceneMood.away => 'away',
    };
    _switchTo(want);
  }

  void _switchTo(String key) {
    if (key == _current) return;
    final next = _clips[key];
    if (next == null) return;
    final prev = _clips[_current];
    _current = key;
    _fade.reverse().then((_) {
      prev?.pause();
      next.seekTo(Duration.zero);
      next.play();
      if (mounted) _fade.forward();
    });
  }

  @override
  void dispose() {
    _light.dispose();
    _breathe.dispose();
    _fade.dispose();
    for (final c in _clips.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    return Stack(
      fit: StackFit.expand,
      children: [
        _background(),
        if (_available['idle'] == true) _character(),
        _lighting(),
        _atmosphere(),
        widget.child,
      ],
    );
  }

  Widget _background() {
    // 主人说封面顶到边了：整张背景缩 3%，四周留一线呼吸。
    //
    // 缩完露出来的那 3% 一定要自己画：外层如果不铺，露的是页面外面的底
    // （手机上就是一圈白边，0.70 犯过）。这里铺两层——先深色打底，
    // 再垫一张放大的模糊自己，看起来像画面溢出到边框，而不是少了一块。
    final bool video = _available['room'] == true;
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        ColoredBox(color: AppPalette.ink),
        if (!video) _backdropBlur(),
        Transform.scale(scale: .97, child: _backgroundContent()),
      ],
    );
  }

  /// 边框底下那张模糊的底图（只跟静态图有关，视频不复制一份）。
  Widget _backdropBlur() {
    final Uint8List? bytes = widget.imageBytes;
    final String? image = _roomImage;
    final Widget child = bytes != null
        ? Image.memory(
            bytes,
            fit: BoxFit.cover,
            alignment: Alignment.center,
            filterQuality: FilterQuality.low,
          )
        : image != null
            ? Image.asset(
                image,
                fit: BoxFit.cover,
                alignment: Alignment.center,
                filterQuality: FilterQuality.low,
              )
            : const ColoredBox(color: Color(0xFF0B0E10));
    return ClipRect(
      child: Opacity(
        opacity: .55,
        child: ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: 26, sigmaY: 26, tileMode: TileMode.decal),
          child: Transform.scale(scale: 1.12, child: child),
        ),
      ),
    );
  }

  Widget _backgroundContent() {
    if (_available['room'] == true) return _video('room');
    final bytes = widget.imageBytes;
    if (bytes != null) {
      return Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: Color(0xFF0B0E10)),
          Image.memory(
            bytes,
            fit: BoxFit.cover,
            alignment: Alignment.center,
            filterQuality: FilterQuality.medium,
            errorBuilder: (_, __, ___) => CustomPaint(painter: _RoomPainter(breathe: _breathe)),
          ),
        ],
      );
    }
    final image = _roomImage;
    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: Color(0xFF0B0E10)),
        if (image != null)
          Image.asset(
            image,
            fit: BoxFit.cover,
            alignment: Alignment.center,
            filterQuality: FilterQuality.medium,
            errorBuilder: (_, __, ___) => CustomPaint(painter: _RoomPainter(breathe: _breathe)),
          )
        else
          CustomPaint(painter: _RoomPainter(breathe: _breathe)),
      ],
    );
  }

  Widget _character() {
    return Positioned.fill(
      child: AnimatedBuilder(
        animation: _fade,
        builder: (context, _) => Opacity(
          opacity: _fade.value.clamp(0.0, 1.0),
          child: _video(_current),
        ),
      ),
    );
  }

  Widget _video(String key) {
    final controller = _clips[key];
    if (controller == null) return const SizedBox.shrink();
    return FittedBox(
      fit: BoxFit.cover,
      child: SizedBox(
        width: controller.value.size.width,
        height: controller.value.size.height,
        child: VideoPlayer(controller),
      ),
    );
  }

  /// Slow ambient light: a warm bloom drifting across the room plus a soft cool
  /// fill from the other side. No parallax, nothing that follows the hand.
  Widget _lighting() {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _light,
        builder: (context, _) {
          final t = _light.value * 2 * math.pi;
          final dx = math.sin(t) * .18;
          final dy = math.cos(t * .7) * .09;
          final pulse = .5 + .5 * math.sin(t * 1.3);
          return Stack(
            fit: StackFit.expand,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(dx, dy - .35),
                    radius: 1.25,
                    colors: [
                      activeSkin.value.glowWarm.withValues(alpha: .08 + pulse * .05),
                      activeSkin.value.glowWarm.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(-.7, .25),
                    radius: .95,
                    colors: [
                      activeSkin.value.glowCool.withValues(alpha: .04 + pulse * .03),
                      activeSkin.value.glowCool.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// A gentle edge darkening so white text keeps its contrast.
  Widget _atmosphere() {
    final d = widget.dim.clamp(0.0, 1.0);
    final top = (.08 + d * .58).clamp(0.0, .92);
    final mid = (.03 + d * .42).clamp(0.0, .92);
    final bottom = (.12 + d * .58).clamp(0.0, .92);
    return IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.black.withValues(alpha: top),
              Colors.black.withValues(alpha: mid),
              Colors.black.withValues(alpha: bottom),
            ],
            stops: const [0.0, 0.48, 1.0],
          ),
        ),
      ),
    );
  }
}

/// A room drawn with code, used when no photo is available.
class _RoomPainter extends CustomPainter {
  _RoomPainter({required this.breathe}) : super(repaint: breathe);
  final Animation<double> breathe;
  final math.Random _rnd = math.Random(7);

  @override
  void paint(Canvas canvas, Size size) {
    final t = breathe.value;
    final w = size.width;
    final h = size.height;
    final horizon = h * 0.66;

    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, horizon),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF17302C), Color(0xFF122420), Color(0xFF0E1917)],
        ).createShader(Rect.fromLTWH(0, 0, w, horizon)),
    );

    final floor = Rect.fromLTWH(0, horizon, w, h - horizon);
    canvas.drawRect(
      floor,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF2A2118), Color(0xFF17120D)],
        ).createShader(floor),
    );
    final plank = Paint()
      ..color = const Color(0xFF000000).withValues(alpha: .28)
      ..strokeWidth = 1;
    for (var i = -6; i <= 6; i++) {
      canvas.drawLine(Offset(w * .5 + i * w * .06, horizon), Offset(w * .5 + i * w * .11, h), plank);
    }

    final win = Rect.fromLTWH(w * .60, h * .10, w * .34, h * .40);
    canvas.drawRect(
      win,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF8FD3C4), Color(0xFF4F9E8F), Color(0xFF23423D)],
        ).createShader(win),
    );
    canvas.drawRect(
      win,
      Paint()
        ..color = const Color(0xFF0B1412)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5,
    );

    final sofa = Rect.fromLTWH(w * .14, h * .58, w * .52, h * .20);
    canvas.drawRRect(
      RRect.fromRectAndRadius(sofa, const Radius.circular(22)),
      Paint()..color = const Color(0xFF243A35),
    );

    final lampX = w * .10;
    final lampTop = h * .34;
    canvas.drawLine(
      Offset(lampX, lampTop + 16),
      Offset(lampX, h * .72),
      Paint()
        ..color = const Color(0xFF3A3A44)
        ..strokeWidth = 3,
    );
    canvas.drawCircle(
      Offset(lampX, lampTop + 2),
      90 + t * 14,
      Paint()
        ..shader = RadialGradient(
          colors: [const Color(0x44FFD9A0), const Color(0x11FFD9A0), const Color(0x00FFD9A0)],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(Rect.fromCircle(center: Offset(lampX, lampTop), radius: 104 + t * 14)),
    );

    final grain = Paint();
    for (var i = 0; i < 800; i++) {
      grain.color = Colors.white.withValues(alpha: _rnd.nextDouble() * .05);
      canvas.drawCircle(Offset(_rnd.nextDouble() * w, _rnd.nextDouble() * h), _rnd.nextDouble() * .9, grain);
    }
  }

  @override
  bool shouldRepaint(covariant _RoomPainter old) => false;
}
