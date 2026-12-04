/// 她写的小游戏：列表 + 点开玩。
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../companion/game.dart';
import '../companion/game_store.dart';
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
    final List<Game> games = await _store.list();
    if (!mounted) return;
    setState(() {
      _games = games;
      _loading = false;
    });
  }

  Future<void> _play(Game game) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => _GamePage(game: game)),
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
      appBar: AppBar(title: const Text('她的作品')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _games.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Text(
                      '还没有。跟她说「做个游戏，比如接东西那种」，她会先想玩法再写，写好出现在这儿。',
                      textAlign: TextAlign.center,
                      style: AppType.body.copyWith(color: AppPalette.text3),
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: _games.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, i) {
                    final Game game = _games[i];
                    return ListTile(
                      key: ValueKey<String>('game-${game.id}'),
                      tileColor: AppPalette.surfaceAlt,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      leading: const Icon(Icons.sports_esports_outlined),
                      title: Text(game.title),
                      subtitle: Text(
                        game.note.isEmpty
                            ? '${game.createdAt.month} 月 ${game.createdAt.day} 日'
                            : game.note,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: IconButton(
                        tooltip: '删掉',
                        icon: const Icon(Icons.delete_outline, size: 20),
                        onPressed: () => _delete(game),
                      ),
                      onTap: () => _play(game),
                    );
                  },
                ),
    );
  }
}

class _GamePage extends StatelessWidget {
  const _GamePage({required this.game});

  final Game game;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B1114),
      appBar: AppBar(title: Text(game.title)),
      body: SafeArea(child: GameFrame(html: game.html)),
    );
  }
}
