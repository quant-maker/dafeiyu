import 'package:flutter/material.dart';

import '../diag/vision_probe.dart';
import 'surfaces.dart';
import 'tokens.dart';

/// 「这个模型能看图吗」——一行按钮 + 结论，模型/看图两处都能挂。
///
/// 为什么放这里而不是自动测：探测要真发一次请求（花钱、要等一两秒），
/// 而且用户可能正在改 Key，自动测会一路报错。手动按一下最省事。
class VisionProbeTile extends StatefulWidget {
  const VisionProbeTile({
    super.key,
    required this.resolve,
    this.title = '能看图吗',
    this.subtitle = '发一张当场画出来的图（几个黑圆），只问几个圆。答对就是真看得见。',
    this.onReport,
  });

  /// 按的时候才去读输入框：用户可能刚改完 Key 还没失焦。
  final ({String baseUrl, String apiKey, String model}) Function() resolve;

  final String title;
  final String subtitle;

  /// 测完回调：设置页把它记进探测缓存，下次发图前就知道这条链路行不行。
  final void Function(VisionProbeReport report)? onReport;

  @override
  State<VisionProbeTile> createState() => _VisionProbeTileState();
}

class _VisionProbeTileState extends State<VisionProbeTile> {
  bool _busy = false;
  VisionProbeReport? _report;

  Future<void> _run() async {
    if (_busy) return;
    final target = widget.resolve();
    if (target.baseUrl.trim().isEmpty) {
      setState(() => _report = VisionProbeReport(
            outcome: VisionProbeOutcome.unreachable,
            expected: 0,
            millis: 0,
            imageBytes: 0,
            error: 'Base URL 没填',
          ));
      return;
    }
    if (target.model.trim().isEmpty) {
      setState(() => _report = VisionProbeReport(
            outcome: VisionProbeOutcome.unreachable,
            expected: 0,
            millis: 0,
            imageBytes: 0,
            error: '模型名没填',
          ));
      return;
    }
    setState(() {
      _busy = true;
      _report = null;
    });
    final report = await probeVision(
      baseUrl: target.baseUrl.trim(),
      apiKey: target.apiKey.trim(),
      model: target.model.trim(),
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _report = report;
    });
    widget.onReport?.call(report);
  }

  @override
  Widget build(BuildContext context) {
    final report = _report;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(widget.title, style: AppType.body),
                  const SizedBox(height: 2),
                  Text(widget.subtitle, style: AppType.caption.copyWith(color: AppPalette.text3)),
                ],
              ),
            ),
            const SizedBox(width: 12),
            TextButton.icon(
              onPressed: _busy ? null : _run,
              icon: _busy
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.visibility_outlined, size: 18),
              label: Text(_busy ? '正在测…' : '测一下'),
            ),
          ],
        ),
        if (report != null) ...<Widget>[
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (report.png != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.memory(
                    report.png!,
                    width: 56,
                    height: 56,
                    gaplessPlayback: true,
                    filterQuality: FilterQuality.medium,
                  ),
                ),
              const SizedBox(width: 10),
              Expanded(
                child: InlineNotice(
                  tone: report.outcome == VisionProbeOutcome.sees
                      ? NoticeTone.success
                      : report.outcome == VisionProbeOutcome.unreachable
                          ? NoticeTone.info
                          : NoticeTone.danger,
                  message: report.summary,
                  onDismiss: () => setState(() => _report = null),
                ),
              ),
            ],
          ),
          if (report.ok && report.reply.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 66),
              child: Text(
                '他原话：${report.reply.trim()}',
                style: AppType.caption.copyWith(color: AppPalette.text3),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
      ],
    );
  }
}
