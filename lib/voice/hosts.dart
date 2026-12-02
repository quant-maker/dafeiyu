/// 模型下载：别把命押在一个域名上。
///
/// 2026-12 实测：`hf-mirror.com` 整站 308 跳到 `huggingface.co`（国内打不开），
/// 也就是说「镜像优先」这条老路在手机上多半是死的。GitHub Releases 更别提。
/// 所以这里改成一份主机清单，谁通用谁，并且记住上一次成功的那台。
library;

/// 按优先级排的模型文件主机（都拼成 `/<repo>/resolve/main/<file>`）。
const List<String> kModelHosts = <String>[
  'https://hf-mirror.com',
  'https://huggingface.co',
  'https://hf-mirror.com', // 老用户可能命中的旧线路，留着不吃亏
];

/// 拼一个文件地址。
String modelFileUrl(String host, String repo, String name) {
  final String base = host.endsWith('/') ? host.substring(0, host.length - 1) : host;
  return '$base/$repo/resolve/main/$name';
}

/// 记着哪台主机上一次成功，下次先试它——省掉一轮超时。
class HostPool {
  HostPool(this.repo, {List<String>? hosts}) : hosts = hosts ?? kModelHosts;

  final String repo;
  final List<String> hosts;
  int _preferred = 0;

  /// 上一次成功的主机（没成功过就是清单里第一台）。
  String get preferred => hosts[_preferred % hosts.length];

  /// 依次试每台主机，第一个不抛异常的结果胜出。
  ///
  /// 全部失败时抛 [ModelDownloadException]，里面带着每台主机的错因，
  /// 界面才能说清「是网络不通」还是「文件不对」，而不是干瞪眼。
  Future<T> run<T>(Future<T> Function(String url) attempt) async {
    final List<String> errors = <String>[];
    for (var i = 0; i < hosts.length; i++) {
      final int index = (_preferred + i) % hosts.length;
      final String host = hosts[index];
      try {
        final T value = await attempt(host);
        _preferred = index;
        return value;
      } catch (e) {
        errors.add('${_hostLabel(host)}：${_brief(e)}');
      }
    }
    throw ModelDownloadException(errors);
  }

  String _hostLabel(String host) =>
      host.replaceFirst('https://', '').replaceFirst('http://', '');

  String _brief(Object e) {
    final String s = e.toString().replaceFirst('Exception: ', '');
    return s.length > 60 ? '${s.substring(0, 60)}…' : s;
  }
}

/// 所有主机都失败了——把每台的原因摊开给用户看。
class ModelDownloadException implements Exception {
  ModelDownloadException(this.attempts);

  final List<String> attempts;

  @override
  String toString() => '模型下载失败（${attempts.length} 条线路都试过了）：${attempts.join('；')}';
}
