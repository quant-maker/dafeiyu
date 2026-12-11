/// 他写的作品 + 内置作品：列表 + 点开玩。
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../companion/builtin_games.dart';
import '../companion/game.dart';
import '../companion/game_store.dart';
import '../companion/three_toy.dart';
import 'game_frame.dart';
import 'tokens.dart';

class GamesPage extends StatefulWidget {
  const GamesPage({super.key, this.store, this.initial});

  final GameStore? store;

  /// 从聊天卡片点进来时要直接打开的那一个。
  final Game? initial;

  @override
  State<GamesPage> createState() => _GamesPageState();
}

class _GamesPageState extends State<GamesPage> {
  late final GameStore _store = widget.store ?? GameStore();
  List<Game> _games = const <Game>[];
  bool _loading = true;

  /// 列表读不出来时把原因摆在页面上——以前 `_load()` 一抛就永远转圈，
  /// 内置作品也跟着看不见，主人只能说「一个都打不开」。
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    final Game? first = widget.initial;
    if (first != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_play(first));
      });
    }
  }

  Future<void> _load() async {
    String? error;
    List<Game> games = const <Game>[];
    try {
      // 以前「改一版多一件」堆下来的同名作品，打开时收拾掉。
      await _store.mergeSameTitle();
      games = await _store.list();
    } catch (e) {
      error = '$e';
      debugPrint('[moss] games load failed: $e');
    }
    if (!mounted) return;
    setState(() {
      _games = games;
      _error = error;
      _loading = false;
    });
  }

  Future<void> _play(Game game) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => _GamePage(title: game.title, html: game.html),
      ),
    );
  }

  Future<void> _playBuiltin(BuiltinGame game) async {
    // 整目录游戏：直接把入口交给 iframe/WebView，相对路径才找得到它自己的资源。
    final String? url = loadBuiltinEntry(game.id);
    if (url != null) {
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => _GamePage(
            title: game.title,
            url: url,
            landscapeHint: game.landscapeHint,
          ),
        ),
      );
      return;
    }
    final String html = await loadBuiltinHtml(game.id);
    if (!mounted) return;
    if (html.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('这件作品没打进包里，打不开。')),
      );
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => _GamePage(
          title: game.title,
          html: html,
          landscapeHint: game.landscapeHint,
        ),
      ),
    );
  }

  Future<void> _delete(Game game) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('删掉「${game.title}」？'),
        content: const Text('删了就没了。'),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('留着')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('删掉')),
        ],
      ),
    );
    if (ok != true) return;
    await _store.remove(game.id);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('他的作品'),
        actions: <Widget>[
          // 他那边刚说完做好、这边没刷出来时，最省事的一步就是按一下。
          IconButton(
            key: const ValueKey<String>('games-refresh'),
            tooltip: '刷新',
            icon: const Icon(Icons.refresh),
            onPressed: () => unawaited(_load()),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: <Widget>[
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppPalette.surfaceAlt,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '作品列表读不出来（$_error）。内置的这些照样能点开；'
                        '自己做过的那几件还在存储里，点右上角刷新再试。',
                        style: AppType.caption.copyWith(color: AppPalette.text2),
                      ),
                    ),
                  ),
                const _SectionLabel('内置'),
                for (final BuiltinGame game in kBuiltinGames)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: ListTile(
                      key: ValueKey<String>('builtin-${game.id}'),
                      tileColor: AppPalette.surfaceAlt,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      leading: const Icon(Icons.videogame_asset_outlined),
                      title: Row(
                        children: <Widget>[
                          Flexible(child: Text(game.title)),
                          const SizedBox(width: 8),
                          _Badge('自带'),
                        ],
                      ),
                      subtitle: Text(
                        game.note,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: const Icon(Icons.play_arrow_rounded),
                      onTap: () => _playBuiltin(game),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 14, top: 2),
                  child: Text(
                    '内置作品来自 cc-ai.cn 的公开归档，版权归各自作者，只作个人体验；'
                    '名字后面带作者的，可以去站上找原帖。',
                    style: AppType.caption.copyWith(color: AppPalette.text3),
                  ),
                ),
                const SizedBox(height: 6),
                const _SectionLabel('他做的'),
                if (_games.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    child: Text(
                      '还没有。跟他说「做个游戏，比如接东西那种」，他会先想玩法再写，'
                      '写好出现在这儿。他要说已经做好了、这儿却空着，点右上角刷新；'
                      '还是没有，就是没真存进去。',
                      textAlign: TextAlign.center,
                      style: AppType.body.copyWith(color: AppPalette.text3),
                    ),
                  ),
                for (final Game game in _games)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: ListTile(
                      key: ValueKey<String>('game-${game.id}'),
                      tileColor: AppPalette.surfaceAlt,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      leading: const Icon(Icons.sports_esports_outlined),
                      title: Text(game.title),
                      subtitle: Text(
                        <String>[
                          if (game.revision > 1) '第 ${game.revision} 版',
                          if (game.note.isEmpty)
                            '${game.createdAt.month} 月 ${game.createdAt.day} 日'
                          else
                            game.note,
                        ].join(' · '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: IconButton(
                        tooltip: '删掉',
                        icon: const Icon(Icons.delete_outline, size: 20),
                        onPressed: () => _delete(game),
                      ),
                      onTap: () => _play(game),
                    ),
                  ),
              ],
            ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 4, 2, 8),
      child: Text(
        text,
        style: AppType.caption.copyWith(
          color: AppPalette.text3,
          letterSpacing: 1.2,
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: AppPalette.surface,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: AppType.caption.copyWith(color: AppPalette.text3, fontSize: 10),
      ),
    );
  }
}

class _GamePage extends StatefulWidget {
  const _GamePage({
    required this.title,
    this.html = '',
    this.url,
    this.landscapeHint = false,
  });

  final String title;
  final String html;

  /// 整目录内置游戏的入口 asset；给了就不看 [html]。
  final String? url;
  final bool landscapeHint;

  @override
  State<_GamePage> createState() => _GamePageState();
}

class _GamePageState extends State<_GamePage> {
  /// 手机上竖屏时候给一句提示，别让人对着竖着的射击画面发愣。
  bool _landscapeTipShown = false;

  /// 真正丢给渲染器的 HTML：用了 three.js 的，先把 600KB 脚本内联进来。
  String? _html;

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  Future<void> _prepare() async {
    if (widget.url != null) {
      setState(() => _html = '');
      return;
    }
    String html = widget.html;
    if (html.contains(kThreeMarker)) {
      final String source = await loadThreeSource();
      html = inlineThree(html, source);
    }
    if (!mounted) return;
    setState(() => _html = html);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!widget.landscapeHint || _landscapeTipShown) return;
    final MediaQueryData mq = MediaQuery.of(context);
    if (mq.size.height <= mq.size.width) return;
    _landscapeTipShown = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('横过来玩视野更宽。'),
          duration: Duration(seconds: 3),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B1114),
      appBar: AppBar(title: Text(widget.title)),
      body: SafeArea(
        child: _html == null
            ? const Center(child: CircularProgressIndicator())
            : widget.url != null
                ? GameFrame(url: widget.url)
                : GameFrame(html: _html!),
      ),
    );
  }
}
