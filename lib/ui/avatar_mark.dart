import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'tokens.dart';

/// A themed avatar badge used throughout the app chrome.
///
/// With no [imageBase64] it renders the bundled vector badge
/// (`assets/avatar/default_avatar.svg`). With a user-supplied base64 image it
/// renders that image instead, always cropped to a circle.
class AvatarMark extends StatelessWidget {
  const AvatarMark({
    super.key,
    this.size = 34,
    this.ring = true,
    this.glow = false,
    this.imageBase64,
    this.glaze = false,
  });

  /// Edge length of the square mark in logical pixels.
  final double size;

  /// Whether to draw the 1px jade rim.
  final bool ring;

  /// Whether to wrap the mark in the soft primary glow.
  final bool glow;

  /// Optional base64-encoded user image (no `data:` prefix).
  final String? imageBase64;

  /// 琉璃：默认的绿莲换成一层会缓慢流动的七彩。自己传了头像就不生效——
  /// 那是主人的脸，不该被上色。
  final bool glaze;

  @override
  Widget build(BuildContext context) {
    final bool hasOwnImage = imageBase64 != null && imageBase64!.isNotEmpty;
    final Widget content = (glaze && !hasOwnImage)
        ? _GlazeLotus(size: size)
        : _AvatarImage(base64: imageBase64, size: size);

    final Widget framed = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppPalette.ink,
        border: ring
            ? Border.all(
                color: AppPalette.primary.withValues(alpha: .30),
                width: 1,
              )
            : null,
      ),
      child: ClipOval(child: content),
    );

    final Widget sized = SizedBox(
      width: size,
      height: size,
      child: glow
          ? DecoratedBox(
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: AppShadows.glow,
              ),
              child: framed,
            )
          : framed,
    );

    return Semantics(
      image: true,
      label: 'Moss',
      child: ExcludeSemantics(child: sized),
    );
  }
}

/// 琉璃莲花：底子还是那张矢量莲，外面罩一层缓慢转动的七彩渐变。
///
/// 不用新素材——`srcATop` 只换颜色、保留莲花本来的形状和透明度，
/// 所以它还是"苔藓的那朵莲"，只是材质变成了会反光的琉璃。
class _GlazeLotus extends StatefulWidget {
  const _GlazeLotus({required this.size});

  final double size;

  @override
  State<_GlazeLotus> createState() => _GlazeLotusState();
}

class _GlazeLotusState extends State<_GlazeLotus>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin;

  @override
  void initState() {
    super.initState();
    _spin = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 18),
    )..repeat();
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _spin,
      builder: (BuildContext context, Widget? child) {
        return Stack(
          fit: StackFit.expand,
          children: <Widget>[
            // 不能上 srcATop：这朵莲的 SVG 自带一个深色圆底，srcATop 会把
            // 整块圆都刷成渐变（试过，出来是一张纯色饼）。用 hue 只换色相、
            // 保留原来的明暗和饱和度——花瓣才会上色，深底仍是深底。
            ShaderMask(
              blendMode: BlendMode.hue,
              shaderCallback: (Rect rect) => SweepGradient(
                transform: GradientRotation(_spin.value * 2 * 3.141592653589793),
                colors: const <Color>[
                  Color(0xFF8FE3C9),
                  Color(0xFF9AD4FF),
                  Color(0xFFCDA9FF),
                  Color(0xFFFFB6D2),
                  Color(0xFFFFE6A6),
                  Color(0xFF8FE3C9),
                ],
              ).createShader(rect),
              child: child,
            ),
            // 一层极淡的高光，给"琉璃"一点厚度感。
            IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    center: const Alignment(-.35, -.45),
                    radius: .85,
                    colors: <Color>[
                      Colors.white.withValues(alpha: .14),
                      Colors.white.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
      child: _defaultSvg(widget.size),
    );
  }
}

Widget _defaultSvg(double size) {
  return SvgPicture.asset(
    'assets/avatar/default_avatar.svg',
    width: size,
    height: size,
    fit: BoxFit.cover,
  );
}

/// Decodes [base64] exactly once per payload, not on every rebuild.
class _AvatarImage extends StatefulWidget {
  const _AvatarImage({required this.base64, required this.size});

  final String? base64;
  final double size;

  @override
  State<_AvatarImage> createState() => _AvatarImageState();
}

class _AvatarImageState extends State<_AvatarImage> {
  Uint8List? _bytes;

  @override
  void initState() {
    super.initState();
    _decode();
  }

  @override
  void didUpdateWidget(covariant _AvatarImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.base64 != widget.base64) {
      _decode();
    }
  }

  void _decode() {
    final String? raw = widget.base64;
    if (raw == null || raw.isEmpty) {
      _bytes = null;
      return;
    }
    try {
      _bytes = base64Decode(raw);
    } on FormatException {
      _bytes = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final Uint8List? bytes = _bytes;
    if (bytes == null) {
      return _defaultSvg(widget.size);
    }
    return Image.memory(
      bytes,
      fit: BoxFit.cover,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => _defaultSvg(widget.size),
    );
  }
}
