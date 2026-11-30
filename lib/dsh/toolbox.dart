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

  Future<String> submit(
    String prompt, {
    String? cwd,
    Map<String, String>? provider,
    int? budgetMs,
  }) async {
    final body = await _decode(
      _http.post(
        _uri('/task'),
        headers: _headers(json: true),
        body: jsonEncode(<String, Object?>{
          'prompt': prompt,
          if (cwd != null && cwd.isNotEmpty) 'cwd': cwd,
          // 让电脑上的 DSH 直接借用主人这边的网关/模型，不用他再去配环境变量
          if (provider != null && provider.isNotEmpty) 'provider': provider,
          // 时间预算：到点桥那边会自己踩刹车，不用等我们撒手
          if (budgetMs != null && budgetMs > 0) 'budgetMs': budgetMs,
        }),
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

  /// 告诉桥：它想提权时自动放行还是拦住。老版本桥没有这个端点，会抛错，调用方自己兜。
  Future<void> setAutoApprove(bool allow) async {
    await _decode(
      _http.post(
        _uri('/auto'),
        headers: _headers(json: true),
        body: jsonEncode(<String, Object?>{'allow': allow}),
      ),
      'auto',
    );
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
    this.cursor = 0,
  });

  final bool ready;
  final bool busy;
  final String root;
  final String model;
  final String lastError;
  final String currentTask;
  final int pending;

  /// 桥当前的序号；派活前记下来，之后只看比它大的事。
  final int cursor;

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
      cursor: (j['cursor'] as num?)?.toInt() ?? 0,
    );
  }
}

/// 一次 DSH 任务的收尾报告。
///
/// 她要的是「干成没有、它做了什么、结果是什么」，所以只留三样：
/// 用时的粗略感受、动过的手、它最后说的话。工具输出的细节不上桌——
/// 那些她在手机上也没法用，塞进上下文只是浪费。
class DshRunReport {
  const DshRunReport({
    required this.ok,
    this.seconds = 0,
    this.tools = const <String>[],
    this.said = '',
    this.problem = '',
    this.pendingApproval = '',
  });

  final bool ok;
  final int seconds;
  final List<String> tools;
  final String said;
  final String problem;
  final String pendingApproval;

  /// 把机器话翻成人话：这台电脑最常见的两种卡点，直接说怎么解。
  static String _explain(String problem) {
    final p = problem.toLowerCase();
    if (p.contains('no api key') || p.contains('api key for provider')) {
      return '电脑上的 DSH 没有模型 key（它默认走 deepseek-official）。'
          '让主人在起 server 之前设一个 DEEPSEEK_API_KEY，'
          '或者用 FEIYU_DSH_PATCH / FEIYU_DSH_API_KEY 指向别的网关。';
    }
    if (p.contains('dsh') &&
        (p.contains('enoent') || p.contains('not found') || p.contains('不是内部或外部命令'))) {
      return '这台电脑上没找到 dsh 命令（PATH 里没有）。';
    }
    if (p.contains('econnrefused') || p.contains('connect')) {
      return '连不上电脑上的工具箱服务，看看 server.mjs 还开着没有。';
    }
    return problem;
  }

  /// 给她看的那一段话。诚实优先：没干成就说没干成，别写「大概完成了」。
  String forModel() {
    if (!ok) {
      final parts = <String>[
        '电脑上没干成：${problem.isEmpty ? '它没给出原因' : _explain(problem)}',
      ];
      if (tools.isNotEmpty) parts.add('它试过：${tools.join('、')}');
      if (pendingApproval.isNotEmpty) parts.add('它想动到目录外面（$pendingApproval），被拦住了');
      parts.add('别编结果；跟主人说清楚卡在哪，需要的话问他一句。');
      return parts.join('\n');
    }
    final buffer = StringBuffer();
    buffer.write('电脑上干完了（约 $seconds 秒）');
    if (tools.isNotEmpty) buffer.write('，动过：${tools.join('、')}');
    buffer.write('。');
    if (said.isNotEmpty) {
      buffer.write('\n它最后说：${said.length > 1600 ? '${said.substring(0, 1600)}…' : said}');
    }
    return buffer.toString();
  }

  static DshRunReport fromEvents(
    List<DshEvent> events, {
    required int seconds,
    String problem = '',
    String pendingApproval = '',
  }) {
    final tools = <String>[];
    final said = StringBuffer();
    var ok = true;
    var stop = '';
    for (final e in events) {
      switch (e.kind) {
        case DshEventKind.tool:
          final name = e.title.isEmpty ? '工具' : e.title;
          if (!tools.contains(name)) tools.add(name);
        case DshEventKind.text:
          said.write(e.text);
        case DshEventKind.error:
          ok = false;
          problem = problem.isEmpty ? e.text : problem;
        case DshEventKind.done:
          stop = e.stopReason;
        case DshEventKind.permission:
          pendingApproval = e.permission?.title ?? e.title;
        default:
          break;
      }
    }
    if (stop == 'cancelled') {
      ok = false;
      problem = problem.isEmpty ? '叫停了' : problem;
    }
    return DshRunReport(
      ok: ok && problem.isEmpty,
      seconds: seconds,
      tools: tools.take(8).toList(),
      said: said.toString().trim(),
      problem: problem,
      pendingApproval: pendingApproval,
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
