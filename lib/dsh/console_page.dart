import 'dart:async';

import 'package:flutter/material.dart';

import '../ui/tokens.dart';
import 'toolbox.dart';

/// 指挥台：手机上给电脑上的 DSH 派活，看着它干，需要时点头或喊停。
///
/// 刻意不做成聊天：这里的每一行都是**别人电脑上真发生的事**，所以工具调用、
/// 用量、审批都单独成条，不和他的话混在一起。他要说话，回聊天页说。
class DshConsolePage extends StatefulWidget {
  const DshConsolePage({super.key, required this.baseUrl, required this.token, this.client});

  final String baseUrl;
  final String token;

  /// 测试时注入一个假的通道，正式运行传 null 就行。
  final ToolboxClient? client;

  @override
  State<DshConsolePage> createState() => _DshConsolePageState();
}

class _DshConsolePageState extends State<DshConsolePage> {
  late final ToolboxClient _client;
  final TextEditingController _task = TextEditingController();
  final ScrollController _scroll = ScrollController();
  final List<DshEvent> _events = <DshEvent>[];

  Timer? _poll;
  int _cursor = 0;
  bool _busy = false;
  bool _ready = false;
  bool _starting = false;
  String _error = '';
  String _root = '';
  String _model = '';
  DshPermissionRequest? _waiting;
  bool _showThoughts = true;

  @override
  void initState() {
    super.initState();
    _client = widget.client ?? ToolboxClient(baseUrl: widget.baseUrl, token: widget.token);
    _poll = Timer.periodic(const Duration(milliseconds: 1100), (_) => _tick());
    _tick();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _task.dispose();
    _scroll.dispose();
    if (widget.client == null) _client.close();
    super.dispose();
  }

  Future<void> _tick() async {
    if (!mounted) return;
    try {
      final state = await _client.state();
      if (!mounted) return;
      setState(() {
        _ready = state.ready;
        _busy = state.busy;
        _root = state.root;
        _model = state.model;
        if (state.lastError.isNotEmpty) _error = state.lastError;
      });
      final page = await _client.events(_cursor);
      if (!mounted) return;
      if (page.events.isNotEmpty) {
        setState(() {
          _events.addAll(page.events);
          _cursor = page.cursor;
          _busy = page.busy;
          _ready = page.ready;
          _error = '';
        });
        _syncPermission();
        _scrollToEnd();
      }
    } on ToolboxError catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = '$e');
    }
  }

  void _syncPermission() {
    DshPermissionRequest? waiting;
    for (final e in _events.reversed) {
      if (e.kind == DshEventKind.permission) {
        waiting = e.permission;
        break;
      }
      if (e.kind == DshEventKind.permissionAnswer || e.kind == DshEventKind.permissionTimeout) break;
    }
    if (waiting != null && _waiting?.requestId == waiting.requestId) return;
    setState(() => _waiting = waiting);
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _send() async {
    final text = _task.text.trim();
    if (text.isEmpty || _busy || _starting) return;
    setState(() {
      _starting = true;
      _error = '';
    });
    try {
      await _client.submit(text);
      if (!mounted) return;
      _task.clear();
      setState(() => _busy = true);
      _scrollToEnd();
    } on ToolboxError catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  Future<void> _answer(DshPermissionRequest request, {required bool allow}) async {
    final id = allow ? request.allowId : request.rejectId;
    if (id == null) return;
    setState(() => _waiting = null);
    try {
      await _client.answer(request.requestId, id);
    } on ToolboxError catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    }
  }

  Future<void> _cancel() async {
    try {
      await _client.cancel();
    } on ToolboxError catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = !_ready
        ? (_error.isEmpty ? '正在连电脑…' : '连不上')
        : (_busy ? '在电脑上干活' : '待命');
    return Scaffold(
      backgroundColor: AppPalette.ink,
      appBar: AppBar(
        backgroundColor: AppPalette.surface,
        elevation: 0,
        titleSpacing: 8,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                Text('指挥台', style: AppType.title.copyWith(color: AppPalette.text1)),
                const SizedBox(width: 8),
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: _error.isNotEmpty
                        ? AppPalette.danger
                        : (_ready ? (_busy ? AppPalette.warm : AppPalette.mint) : AppPalette.text3),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    status,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.caption.copyWith(color: AppPalette.text3),
                  ),
                ),
              ],
            ),
            Text(
              _root.isEmpty ? '电脑上的 DSH' : _root,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppType.caption.copyWith(color: AppPalette.text4, fontSize: 10),
            ),
          ],
        ),
        actions: <Widget>[
          IconButton(
            tooltip: _showThoughts ? '不看他怎么想' : '看他在想什么',
            onPressed: () => setState(() => _showThoughts = !_showThoughts),
            icon: Icon(
              _showThoughts ? Icons.psychology_alt_outlined : Icons.psychology_outlined,
              size: 19,
              color: _showThoughts ? AppPalette.primary : AppPalette.text3,
            ),
          ),
          if (_busy)
            IconButton(
              tooltip: '叫停',
              onPressed: _cancel,
              icon: const Icon(Icons.stop_circle_outlined, size: 20, color: AppPalette.danger),
            ),
        ],
      ),
      body: Column(
        children: <Widget>[
          if (_error.isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              color: AppPalette.danger.withValues(alpha: .12),
              child: Text(_error, style: AppType.caption.copyWith(color: AppPalette.danger)),
            ),
          Expanded(
            child: _events.isEmpty
                ? _EmptyHint(model: _model, root: _root)
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
                    itemCount: _events.length,
                    itemBuilder: (context, i) => _EventTile(
                      event: _events[i],
                      showThoughts: _showThoughts,
                    ),
                  ),
          ),
          if (_waiting != null)
            _PermissionCard(
              request: _waiting!,
              onAllow: () => _answer(_waiting!, allow: true),
              onReject: () => _answer(_waiting!, allow: false),
            ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: _task,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      style: AppType.body.copyWith(color: AppPalette.text1),
                      decoration: InputDecoration(
                        hintText: _busy ? '上一个还没干完…' : defaultTaskHint,
                        hintStyle: AppType.body.copyWith(color: AppPalette.text4),
                        filled: true,
                        fillColor: Colors.white.withValues(alpha: .05),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide(color: Colors.white.withValues(alpha: .08)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide(color: Colors.white.withValues(alpha: .08)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide(color: AppPalette.primary.withValues(alpha: .45)),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: (_busy || _starting) ? null : _send,
                    style: IconButton.styleFrom(
                      backgroundColor: AppPalette.primary.withValues(alpha: _busy ? .18 : .92),
                      foregroundColor: AppPalette.ink,
                      fixedSize: const Size(46, 46),
                    ),
                    icon: _starting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: AppPalette.ink),
                          )
                        : const Icon(Icons.send_rounded, size: 20),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint({required this.model, required this.root});
  final String model;
  final String root;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.terminal_rounded, size: 34, color: AppPalette.primary.withValues(alpha: .5)),
            const SizedBox(height: 14),
            Text(
              '这里指挥的是电脑上的 DSH',
              textAlign: TextAlign.center,
              style: AppType.body.copyWith(color: AppPalette.text2),
            ),
            const SizedBox(height: 8),
            Text(
              '它有自己的工具、自己的脑子，能干完一整件事再回来说结果。\n'
              '要动手前它会问，你在这里点头或者拒绝。',
              textAlign: TextAlign.center,
              style: AppType.caption.copyWith(color: AppPalette.text3, height: 1.6),
            ),
            if (model.isNotEmpty) ...<Widget>[
              const SizedBox(height: 14),
              Text(model, style: AppType.caption.copyWith(color: AppPalette.text4)),
            ],
          ],
        ),
      ),
    );
  }
}

class _EventTile extends StatefulWidget {
  const _EventTile({required this.event, required this.showThoughts});
  final DshEvent event;
  final bool showThoughts;

  @override
  State<_EventTile> createState() => _EventTileState();
}

class _EventTileState extends State<_EventTile> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final e = widget.event;
    switch (e.kind) {
      case DshEventKind.thought:
        if (!widget.showThoughts) return const SizedBox.shrink();
        return _line(
          Icons.bubble_chart_outlined,
          e.text,
          color: AppPalette.text4,
          italic: true,
          maxLines: _expanded ? null : 2,
          onTap: () => setState(() => _expanded = !_expanded),
        );
      case DshEventKind.text:
        return Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 4),
          child: SelectableText(
            e.text,
            style: AppType.body.copyWith(color: AppPalette.text1, height: 1.65),
          ),
        );
      case DshEventKind.tool:
        return Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(
            children: <Widget>[
              Icon(Icons.build_circle_outlined, size: 15, color: AppPalette.warm.withValues(alpha: .8)),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  e.title.isEmpty ? '动手' : e.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.caption.copyWith(color: AppPalette.warm),
                ),
              ),
              Text(
                e.status == 'completed' ? '完成' : '进行中',
                style: AppType.caption.copyWith(color: AppPalette.text4, fontSize: 10),
              ),
            ],
          ),
        );
      case DshEventKind.toolDone:
        if (e.text.isEmpty) return const SizedBox.shrink();
        final body = _expanded ? e.text : _firstLines(e.text, 3);
        return InkWell(
          onTap: () => setState(() => _expanded = !_expanded),
          child: Container(
            margin: const EdgeInsets.only(top: 4, left: 22),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .04),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              body,
              style: AppType.caption.copyWith(
                color: AppPalette.text3,
                fontFamily: 'monospace',
                fontSize: 11,
                height: 1.45,
              ),
            ),
          ),
        );
      case DshEventKind.usage:
        final used = e.used;
        if (used == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            '上下文 ${(used / 1000).toStringAsFixed(1)}k',
            style: AppType.caption.copyWith(color: AppPalette.text4, fontSize: 10),
          ),
        );
      case DshEventKind.task:
        return Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 6),
          child: Row(
            children: <Widget>[
              Icon(Icons.north_east_rounded, size: 14, color: AppPalette.primary),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  e.text.isEmpty ? e.title : e.text,
                  style: AppType.body.copyWith(color: AppPalette.primary, height: 1.5),
                ),
              ),
            ],
          ),
        );
      case DshEventKind.done:
        return Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 6),
          child: Text(
            e.stopReason == 'cancelled' ? '—— 叫停了 ——' : '—— 干完了 ——',
            style: AppType.caption.copyWith(color: AppPalette.text4),
          ),
        );
      case DshEventKind.error:
        return _line(Icons.error_outline, e.text, color: AppPalette.danger, maxLines: null);
      case DshEventKind.note:
      case DshEventKind.booting:
      case DshEventKind.ready:
        return _line(Icons.circle_outlined, e.text, color: AppPalette.text4);
      case DshEventKind.permission:
        return _line(
          Icons.lock_open_rounded,
          '要你点头：${e.permission?.title ?? e.title}',
          color: AppPalette.warm,
        );
      case DshEventKind.permissionAnswer:
        return _line(Icons.check_circle_outline, '你放行了（${e.title})', color: AppPalette.mint);
      case DshEventKind.permissionTimeout:
        return _line(Icons.timer_off_outlined, '你没理，按拒绝处理了', color: AppPalette.text4);
      case DshEventKind.session:
      case DshEventKind.plan:
      case DshEventKind.config:
      case DshEventKind.other:
        return const SizedBox.shrink();
    }
  }

  static String _firstLines(String text, int n) {
    final lines = text.split('\n');
    if (lines.length <= n) return text;
    return '${lines.take(n).join('\n')}\n…';
  }

  Widget _line(
    IconData icon,
    String text, {
    required Color color,
    bool italic = false,
    int? maxLines,
    VoidCallback? onTap,
  }) {
    final child = Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, size: 13, color: color.withValues(alpha: .8)),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              text,
              maxLines: maxLines,
              overflow: maxLines == null ? null : TextOverflow.ellipsis,
              style: AppType.caption.copyWith(
                color: color,
                height: 1.5,
                fontStyle: italic ? FontStyle.italic : FontStyle.normal,
              ),
            ),
          ),
        ],
      ),
    );
    return onTap == null ? child : InkWell(onTap: onTap, child: child);
  }
}

class _PermissionCard extends StatelessWidget {
  const _PermissionCard({required this.request, required this.onAllow, required this.onReject});

  final DshPermissionRequest request;
  final VoidCallback onAllow;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      decoration: BoxDecoration(
        color: AppPalette.warm.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppPalette.warm.withValues(alpha: .3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '它想动一下手：${request.title}',
            style: AppType.body.copyWith(color: AppPalette.warm),
          ),
          if (request.detail.isNotEmpty) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              request.detail,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: AppType.caption.copyWith(color: AppPalette.text3, fontFamily: 'monospace'),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              TextButton(
                onPressed: request.rejectId == null ? null : onReject,
                child: Text('拒绝', style: AppType.caption.copyWith(color: AppPalette.text3)),
              ),
              const Spacer(),
              FilledButton(
                onPressed: request.allowId == null ? null : onAllow,
                style: FilledButton.styleFrom(
                  backgroundColor: AppPalette.warm,
                  foregroundColor: AppPalette.ink,
                  visualDensity: VisualDensity.compact,
                ),
                child: const Text('允许'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
