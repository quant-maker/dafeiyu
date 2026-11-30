import 'dart:convert';

import 'package:http/http.dart' as http;

/// 电脑上那条 `/toolbox/dsh` 通道的客户端。
///
/// 协议是桥自己定的（见 `server/dsh.mjs`）：提交任务、增量拉日志、答审批、
/// 叫停。所有解析都在这里做成纯函数，方便单测——她手机上出问题时，能只测
/// 这些函数而不用真开一台电脑。
class ToolboxClient {
  ToolboxClient({required this.baseUrl, this.token = '', http.Client? client})
      : _http = client ?? http.Client();

  /// 例如 `http://192.168.1.7:8091`（不带末尾斜杠也行）。
  final String baseUrl;
  final String token;
  final http.Client _http;

  static const _timeout = Duration(seconds: 15);

  bool get configured => baseUrl.trim().isNotEmpty;

  Uri _uri(String path, [Map<String, String>? query]) {
    final root = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final base = Uri.parse('$root/toolbox/dsh$path');
    return query == null ? base : base.replace(queryParameters: query);
  }

  Map<String, String> _headers({bool json = false}) => <String, String>{
        if (token.trim().isNotEmpty) 'x-feiyu-token': token.trim(),
        if (json) 'content-type': 'application/json',
      };

  Future<Map<String, dynamic>> _decode(Future<http.Response> call, String what) async {
    http.Response res;
    try {
      res = await call.timeout(_timeout);
    } catch (e) {
      throw ToolboxError('连不上工具箱（$what）：检查电脑上的 server.mjs 开着、手机是不是同一局域网');
    }
    Map<String, dynamic> body;
    try {
      body = (jsonDecode(utf8.decode(res.bodyBytes, allowMalformed: true)) as Map).cast<String, dynamic>();
    } catch (_) {
      throw ToolboxError('工具箱回了个看不懂的东西（HTTP ${res.statusCode}）');
    }
    if (res.statusCode >= 400) {
      throw ToolboxError((body['error'] ?? '工具箱拒绝了这次请求（HTTP ${res.statusCode}）').toString());
    }
    return body;
  }

  /// 一眼看出通不通、忙不忙。
  Future<ToolboxState> state() async {
    final body = await _decode(_http.get(_uri('/state'), headers: _headers()), 'state');
    return ToolboxState.fromJson(body);
  }

  Future<String> submit(String prompt, {String? cwd}) async {
    final body = await _decode(
      _http.post(
        _uri('/task'),
        headers: _headers(json: true),
        body: jsonEncode(<String, Object?>{'prompt': prompt, if (cwd != null && cwd.isNotEmpty) 'cwd': cwd}),
      ),
      'task',
    );
    final id = (body['taskId'] ?? '').toString();
    if (id.isEmpty) throw ToolboxError('工具箱没给任务号');
    return id;
  }

  Future<ToolboxPage> events(int since) async {
    final body = await _decode(
      _http.get(_uri('/events', <String, String>{'since': '$since'}), headers: _headers()),
      'events',
    );
    return ToolboxPage.fromJson(body);
  }

  Future<void> answer(int requestId, String optionId) async {
    await _decode(
      _http.post(
        _uri('/answer'),
        headers: _headers(json: true),
        body: jsonEncode(<String, Object?>{'requestId': requestId, 'optionId': optionId}),
      ),
      'answer',
    );
  }

  Future<void> cancel() async {
    await _decode(_http.post(_uri('/cancel'), headers: _headers(json: true), body: '{}'), 'cancel');
  }

  void close() => _http.close();
}

class ToolboxError implements Exception {
  ToolboxError(this.message);
  final String message;
  @override
  String toString() => message;
}

/// 一条从桥上下来的事。种类不多，全是 dsh 那边真实发生的事。
enum DshEventKind {
  task,
  booting,
  ready,
  session,
  text,
  thought,
  tool,
  toolDone,
  usage,
  plan,
  config,
  permission,
  permissionAnswer,
  permissionTimeout,
  note,
  done,
  error,
  other;

  static DshEventKind parse(String raw) {
    switch (raw) {
      case 'task':
        return DshEventKind.task;
      case 'booting':
        return DshEventKind.booting;
      case 'ready':
        return DshEventKind.ready;
      case 'session':
        return DshEventKind.session;
      case 'text':
        return DshEventKind.text;
      case 'thought':
        return DshEventKind.thought;
      case 'tool':
        return DshEventKind.tool;
      case 'tool_done':
        return DshEventKind.toolDone;
      case 'usage':
        return DshEventKind.usage;
      case 'plan':
        return DshEventKind.plan;
      case 'config':
        return DshEventKind.config;
      case 'permission':
        return DshEventKind.permission;
      case 'permission_answer':
        return DshEventKind.permissionAnswer;
      case 'permission_timeout':
        return DshEventKind.permissionTimeout;
      case 'note':
        return DshEventKind.note;
      case 'done':
        return DshEventKind.done;
      case 'error':
        return DshEventKind.error;
      default:
        return DshEventKind.other;
    }
  }
}

class DshPermissionOption {
  const DshPermissionOption({required this.optionId, this.name = '', this.kind = ''});
  final String optionId;
  final String name;
  final String kind;

  /// 手机屏幕上只要两个键：允许 / 拒绝。
  bool get allows => kind.contains('allow') || name.contains('允许') || name.contains('allow');

  static List<DshPermissionOption> listOf(Object? raw) => ((raw as List?) ?? const <dynamic>[])
      .whereType<Map>()
      .map((e) => DshPermissionOption(
            optionId: (e['optionId'] ?? '').toString(),
            name: (e['name'] ?? '').toString(),
            kind: (e['kind'] ?? '').toString(),
          ))
      .where((o) => o.optionId.isNotEmpty)
      .toList();
}

String? _firstWhere(List<DshPermissionOption> list, bool Function(DshPermissionOption) test) {
  for (final o in list) {
    if (test(o)) return o.optionId;
  }
  return null;
}

class DshPermissionRequest {
  const DshPermissionRequest({
    required this.requestId,
    this.title = '',
    this.detail = '',
    this.options = const <DshPermissionOption>[],
  });

  final int requestId;
  final String title;
  final String detail;
  final List<DshPermissionOption> options;

  String? get allowId => _firstWhere(options, (o) => o.allows);
  String? get rejectId => _firstWhere(options, (o) => !o.allows);
}

class DshEvent {
  const DshEvent({
    required this.seq,
    required this.kind,
    this.text = '',
    this.title = '',
    this.status = '',
    this.detail = '',
    this.toolId = '',
    this.used,
    this.size,
    this.stopReason = '',
    this.permission,
  });

  final int seq;
  final DshEventKind kind;
  final String text;
  final String title;
  final String status;
  final String detail;
  final String toolId;
  final int? used;
  final int? size;
  final String stopReason;
  final DshPermissionRequest? permission;

  bool get isChatter => kind == DshEventKind.text || kind == DshEventKind.thought;

  static DshEvent fromJson(Map<String, dynamic> j) {
    final kind = DshEventKind.parse((j['kind'] ?? '').toString());
    DshPermissionRequest? permission;
    if (kind == DshEventKind.permission) {
      permission = DshPermissionRequest(
        requestId: (j['requestId'] as num?)?.toInt() ?? 0,
        title: (j['title'] ?? '').toString(),
        detail: (j['detail'] ?? '').toString(),
        options: DshPermissionOption.listOf(j['options']),
      );
    }
    return DshEvent(
      seq: (j['seq'] as num?)?.toInt() ?? 0,
      kind: kind,
      text: _shorten((j['text'] ?? '').toString()),
      title: (j['title'] ?? '').toString(),
      status: (j['status'] ?? '').toString(),
      detail: (j['detail'] ?? '').toString(),
      toolId: (j['toolId'] ?? '').toString(),
      used: (j['used'] as num?)?.toInt(),
      size: (j['size'] as num?)?.toInt(),
      stopReason: (j['stopReason'] ?? '').toString(),
      permission: permission,
    );
  }

  static String _shorten(String raw) => raw.length > 4000 ? '${raw.substring(0, 4000)}…' : raw;
}

class ToolboxPage {
  const ToolboxPage({required this.cursor, required this.busy, required this.ready, required this.events});
  final int cursor;
  final bool busy;
  final bool ready;
  final List<DshEvent> events;

  static ToolboxPage fromJson(Map<String, dynamic> j) => ToolboxPage(
        cursor: (j['cursor'] as num?)?.toInt() ?? 0,
        busy: j['busy'] == true,
        ready: j['ready'] == true,
        events: ((j['events'] as List?) ?? const <dynamic>[])
            .whereType<Map>()
            .map((e) => DshEvent.fromJson(e.cast<String, dynamic>()))
            .toList(),
      );
}

class ToolboxState {
  const ToolboxState({
    required this.ready,
    required this.busy,
    this.root = '',
    this.model = '',
    this.lastError = '',
    this.currentTask = '',
    this.pending = 0,
  });

  final bool ready;
  final bool busy;
  final String root;
  final String model;
  final String lastError;
  final String currentTask;
  final int pending;

  static ToolboxState fromJson(Map<String, dynamic> j) {
    final current = (j['current'] as Map?)?.cast<String, dynamic>();
    return ToolboxState(
      ready: j['ready'] == true,
      busy: j['busy'] == true,
      root: (j['root'] ?? '').toString(),
      model: (j['model'] ?? '').toString(),
      lastError: (j['lastError'] ?? '').toString(),
      currentTask: (current?['prompt'] ?? '').toString(),
      pending: ((j['pending'] as List?) ?? const <dynamic>[]).length,
    );
  }
}

/// 把连续的文本碎片拼成一段，别让屏幕上出现上百个气泡。
List<String> mergeTexts(Iterable<String> chunks) {
  final out = <String>[];
  final buffer = StringBuffer();
  for (final chunk in chunks) {
    if (chunk.isEmpty) continue;
    buffer.write(chunk);
  }
  final merged = buffer.toString().trim();
  if (merged.isNotEmpty) out.add(merged);
  return out;
}

/// 给她一次任务时用的默认话术——手机上直接打字也行，这句只做占位。
const String defaultTaskHint = '让电脑上的 DSH 干点什么…';
