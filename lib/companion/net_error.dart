import 'dart:async';

/// 网络错误翻成人话。
///
/// 之前是把 `$e` 直接甩进红色提示条，主人看到的是
/// `Failed host lookup: 'agent.oasis…' (OS Error: No address associated with
/// hostname, errno = 7)` —— 英文、没有下一步。
///
/// 这里只认最常见的几种，认不出就返回 null，让调用方退回原文
/// （宁可露出原文，也不要把别的错误硬解释成网络问题）。
String? friendlyNetError(Object error, {String baseUrl = ''}) {
  final String text = error.toString();
  bool has(List<String> keys) {
    final String t = text.toLowerCase();
    return keys.any((k) => t.contains(k));
  }

  final String host = Uri.tryParse(baseUrl.trim())?.host ?? '';
  final String where = host.isEmpty ? '这个地址' : host;

  // 手机上是 errno 7 / 11001；真机上就是"域名根本没解析出来"。
  if (has(<String>[
    'failed host lookup',
    'no address associated with hostname',
    'errno = 7',
    'errno = 11001',
    'nodename nor servname',
  ])) {
    return '连不上 $where：域名解析失败。\n\n'
        '要么地址拼错了，要么这个域名只在内网 / VPN 下能用。'
        '用手机浏览器打开 $where 试一下——浏览器也打不开，就不是 App 的问题。';
  }

  if (has(<String>['connection refused', 'errno = 111'])) {
    return '连不上 $where：对方没开这个端口。\n\n'
        '检查 Base URL 的端口号，或确认那个服务正在跑。';
  }

  if (has(<String>[
    'connection reset',
    'connection closed',
    'broken pipe',
    'errno = 104',
  ])) {
    return '$where 把连接掐断了。\n\n'
        '常见原因是地址指向了网页而不是接口，或缺 /v1 这类路径。';
  }

  if (has(<String>['timed out', 'timeout', 'deadline exceeded'])) {
    return '$where 没响应（超时）。\n\n'
        '先看网络，再看这个接口是不是要挂代理。';
  }

  if (has(<String>['handshake', 'certificate', 'tls', 'ssl'])) {
    return '$where 的 HTTPS 握手没通过。\n\n'
        '证书有问题，或者这个地址压根不是 https。';
  }

  if (error is TimeoutException) {
    return '$where 没响应（超时）。先看网络，再看要不要挂代理。';
  }

  return null;
}
