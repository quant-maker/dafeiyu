import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../image/upscale_plan.dart';
import '../image/upscaler_web.dart' if (dart.library.io) '../image/upscaler_io.dart';
import 'surfaces.dart';
import 'tokens.dart';

/// 照片超分：选一张图，本机放大 4 倍。
///
/// 为什么自带模型下载而不是随包发：模型 5 MB，不是每个人都用得上；
/// 再说一遍——它跑在手机上，不是你电脑上的 ComfyUI。
class UpscalePage extends StatefulWidget {
  const UpscalePage({super.key, this.onSendToChat});

  /// 放大完可以直接发进聊天（“你看，这张清楚了”）。
  final void Function(Uint8List png)? onSendToChat;

  @override
  State<UpscalePage> createState() => _UpscalePageState();
}

class _UpscalePageState extends State<UpscalePage> {
  bool _modelReady = false;
  int _modelBytes = 0;
  bool _downloading = false;
  double _downloadProgress = 0;

  Uint8List? _source;
  Uint8List? _result;
  bool _busy = false;
  double _progress = 0;
  String _step = '';
  String? _error;
  int _srcW = 0;
  int _srcH = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_refreshModel());
  }

  Future<void> _refreshModel() async {
    final ready = await UpscaleModel.ready();
    final bytes = await UpscaleModel.bytes();
    if (!mounted) return;
    setState(() {
      _modelReady = ready;
      _modelBytes = bytes;
    });
  }

  Future<void> _download() async {
    setState(() {
      _downloading = true;
      _downloadProgress = 0;
      _error = null;
    });
    try {
      await UpscaleModel.download(onProgress: (p) {
        if (mounted) setState(() => _downloadProgress = p);
      });
      await _refreshModel();
    } catch (e) {
      if (mounted) setState(() => _error = '下载失败：$e');
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  Future<void> _pick(ImageSource source) async {
    setState(() => _error = null);
    final XFile? file = await ImagePicker().pickImage(source: source);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    setState(() {
      _source = bytes;
      _result = null;
      _srcW = 0;
      _srcH = 0;
    });
    await _readSize(bytes);
  }

  Future<void> _readSize(Uint8List bytes) async {
    // 只为了在界面上显示「原图 4000×3000 → 实际处理 768×576」，
    // 免得用户以为真的把 4000 像素放大了。
    final size = await decodeImageSize(bytes);
    if (!mounted || size == null) return;
    setState(() {
      _srcW = size.$1;
      _srcH = size.$2;
    });
  }

  Future<void> _run() async {
    final bytes = _source;
    if (bytes == null) return;
    setState(() {
      _busy = true;
      _progress = 0;
      _step = '准备中…';
      _error = null;
      _result = null;
    });
    try {
      final Uint8List png = await ImageUpscaler.upscale(
        bytes,
        onProgress: (p, done, total) {
          if (!mounted) return;
          setState(() {
            _progress = p;
            _step = '正在放大 $done/$total 块';
          });
        },
      );
      if (!mounted) return;
      setState(() {
        _result = png;
        _step = '';
        _progress = 1;
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ({int width, int height}) planned =
        (_srcW > 0 && _srcH > 0) ? plannedInputSize(_srcW, _srcH) : (width: 0, height: 0);
    return Scaffold(
      backgroundColor: AppPalette.surface,
      appBar: AppBar(
        title: const Text('照片超分'),
        backgroundColor: AppPalette.surface,
        foregroundColor: AppPalette.text1,
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.l),
        children: <Widget>[
          SectionCard(
            title: '模型',
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(
                    _modelReady ? Icons.check_circle_outline : Icons.cloud_download_outlined,
                    size: 18,
                    color: _modelReady ? AppPalette.primary : AppPalette.text3,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _modelReady
                          ? '已就绪（${(_modelBytes / 1048576).toStringAsFixed(1)} MB）· Real-ESRGAN general-x4v3'
                          : '没下载 · 约 ${(UpscaleModel.approxBytes / 1048576).round()} MB · 只要下一次',
                      style: AppType.bodySmall.copyWith(color: AppPalette.text2),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '这个模型是「手机上跑得动」那一档：1.2M 参数。效果比 x4plus 弱，'
                '但 x4plus 有 60 多 MB，手机 CPU 上一张图要分钟级。'
                '超过 ${kMaxInputSide}px 的图会先缩到 ${kMaxInputSide}px 再放大，'
                '不然要等太久——所以「放大 4 倍」是相对处理后的尺寸说的。',
                style: AppType.caption.copyWith(color: AppPalette.text3, height: 1.6),
              ),
              const SizedBox(height: 10),
              if (!_modelReady)
                FilledButton.icon(
                  onPressed: _downloading ? null : _download,
                  icon: _downloading
                      ? SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            value: _downloadProgress == 0 ? null : _downloadProgress,
                          ),
                        )
                      : const Icon(Icons.download, size: 16),
                  label: Text(_downloading
                      ? '下载中 ${(_downloadProgress * 100).round()}%'
                      : '下载模型'),
                ),
            ],
          ),
          const SizedBox(height: 16),
          SectionCard(
            title: '选图',
            children: <Widget>[
              Row(
                children: <Widget>[
                  OutlinedButton.icon(
                    onPressed: _busy ? null : () => _pick(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined, size: 16),
                    label: const Text('从相册选'),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : () => _pick(ImageSource.camera),
                    icon: const Icon(Icons.photo_camera_outlined, size: 16),
                    label: const Text('拍一张'),
                  ),
                ],
              ),
              if (_srcW > 0) ...<Widget>[
                const SizedBox(height: 8),
                Text(
                  '原图 $_srcW×$_srcH'
                  '${planned.width != _srcW ? ' → 先缩到 ${planned.width}×${planned.height}' : ''}'
                  ' → 输出 ${planned.width * kUpscaleFactor}×${planned.height * kUpscaleFactor}',
                  style: AppType.caption.copyWith(color: AppPalette.text3),
                ),
              ],
              if (_source != null) ...<Widget>[
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadii.m),
                  child: Image.memory(_source!, height: 160, fit: BoxFit.cover),
                ),
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: (!_modelReady || _busy) ? null : _run,
                  icon: const Icon(Icons.auto_fix_high, size: 16),
                  label: Text(_modelReady ? '放大 4 倍' : '先下模型'),
                ),
              ],
            ],
          ),
          if (_busy) ...<Widget>[
            const SizedBox(height: 16),
            LinearProgressIndicator(value: _progress == 0 ? null : _progress),
            const SizedBox(height: 6),
            Text(_step, style: AppType.caption.copyWith(color: AppPalette.text3)),
            const SizedBox(height: 6),
            Text(
              '手机上大概每块 0.2~0.5 秒：${planTileCountForSize(planned.width, planned.height)} 块，'
              '估计 ${(planTileCountForSize(planned.width, planned.height) * 0.3).ceil()} 秒上下。'
              '中途别锁屏，这版没做后台继续。',
              style: AppType.caption.copyWith(color: AppPalette.text3, height: 1.5),
            ),
          ],
          if (_error != null) ...<Widget>[
            const SizedBox(height: 16),
            Text(_error!, style: AppType.bodySmall.copyWith(color: AppPalette.danger)),
          ],
          if (_result != null) ...<Widget>[
            const SizedBox(height: 16),
            SectionCard(
              title: '结果',
              children: <Widget>[
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadii.m),
                  child: Image.memory(_result!, fit: BoxFit.contain),
                ),
                const SizedBox(height: 8),
                Text(
                  '${(_result!.length / 1048576).toStringAsFixed(1)} MB PNG',
                  style: AppType.caption.copyWith(color: AppPalette.text3),
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    if (widget.onSendToChat != null)
                      FilledButton.icon(
                        onPressed: () {
                          widget.onSendToChat!(_result!);
                          Navigator.pop(context);
                        },
                        icon: const Icon(Icons.chat_bubble_outline, size: 16),
                        label: const Text('发给他'),
                      ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _run,
                      icon: const Icon(Icons.refresh, size: 16),
                      label: const Text('再来一次'),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// 只读图片头拿宽高，不解码整张图。
Future<(int, int)?> decodeImageSize(Uint8List bytes) async {
  try {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final desc = await ui.ImageDescriptor.encoded(buffer);
    final size = (desc.width, desc.height);
    buffer.dispose();
    return size;
  } catch (_) {
    return null;
  }
}
