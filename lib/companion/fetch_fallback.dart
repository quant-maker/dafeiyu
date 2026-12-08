/// 取网页时「一条路走不通就换一条」。
///
/// 主人报的现象：他说「GitHub 我试了，代理回 502，打不开」，然后问要不要换镜像。
/// GitHub 在这边确实直连不通（实测：github.com / api.github.com 直连失败），
/// 但**别的路是通的**：raw.githubusercontent.com、cdn.jsdelivr.net、
/// api.allorigins.win 三个都 200。他不该只试一条路就放弃，更不该问主人要不要试。
///
/// 这里把「同一个页面还有哪些取法」算出来，按顺序试。
library;

/// 一次取网页要依次尝试的地址。
List<String> fetchAttempts(String url) {
  final List<String> out = <String>[url];
  final String trimmed = url.trim();
  if (!trimmed.startsWith('http')) return out;

  // GitHub 的文件页面 → 原文地址（两类镜像都通）。
  final RegExp blob = RegExp(r'^https?://github\.com/([^/]+)/([^/]+)/blob/([^/]+)/(.+)$');
  final RegExpMatch? m = blob.firstMatch(trimmed);
  if (m != null) {
    final String user = m.group(1)!;
    final String repo = m.group(2)!;
    final String ref = m.group(3)!;
    final String path = m.group(4)!;
    out.add('https://raw.githubusercontent.com/$user/$repo/$ref/$path');
    out.add('https://cdn.jsdelivr.net/gh/$user/$repo@$ref/$path');
  }

  // 已经就是 raw 的，补一个 jsdelivr。
  final RegExp raw = RegExp(r'^https?://raw\.githubusercontent\.com/([^/]+)/([^/]+)/([^/]+)/(.+)$');
  final RegExpMatch? r = raw.firstMatch(trimmed);
  if (r != null) {
    out.add('https://cdn.jsdelivr.net/gh/${r.group(1)}/${r.group(2)}@${r.group(3)}/${r.group(4)}');
  }

  // 通用兜底：让第三方把页面抓下来再转给我们（能过墙，慢一些）。
  if (!out.contains('https://api.allorigins.win/raw?url=${Uri.encodeComponent(trimmed)}')) {
    out.add('https://api.allorigins.win/raw?url=${Uri.encodeComponent(trimmed)}');
  }
  return out;
}

/// 这次是不是换过路（用来告诉他「换了条路取的」，别装作一次就成功）。
bool usedFallback(String url, String attempted) => attempted != url.trim();

/// 全都不通时，报错要具体到每一条。
String fetchFailure(List<String> attempted) {
  final List<String> hosts = <String>[];
  for (final String u in attempted) {
    final String host = Uri.tryParse(u)?.host ?? u;
    if (!hosts.contains(host)) hosts.add(host);
  }
  return '这几个地址都没取到：${hosts.join('、')}';
}
