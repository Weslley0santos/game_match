import 'package:flutter/material.dart';

import '../../../core/session/user_session.dart';
import '../../../data/models/rated_game.dart';
import '../../../data/services/rating_service.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, required this.onLogout});

  final VoidCallback onLogout;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _service = RatingService();
  List<RatedGame> _games = [];
  GameRating? _filter;
  bool _loading = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final games = await _service.getMyRatedGames();
      if (mounted) setState(() => _games = games);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final username = UserSession.username;
    final visibleGames = _filter == null
        ? _games
        : _games.where((game) => game.rating == _filter).toList();
    final hasResults = !_loading && !_failed && visibleGames.isNotEmpty;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: 1 + (hasResults ? visibleGames.length : 0),
        itemBuilder: (context, index) {
          if (index > 0) return _ratedGameTile(visibleGames[index - 1]);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.account_circle_outlined, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      username == null
                          ? (UserSession.name ?? 'Usuário')
                          : '@$username',
                      style: theme.textTheme.titleLarge,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: widget.onLogout,
                    icon: const Icon(Icons.logout),
                    label: const Text('Sair'),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Text('Meus jogos', style: theme.textTheme.titleLarge),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final rating in <GameRating?>[
                    null,
                    GameRating.favorite,
                    GameRating.like,
                    GameRating.dislike,
                  ])
                    ChoiceChip(
                      label: Text(rating?.filterLabel ?? 'Todos'),
                      selected: rating == _filter,
                      onSelected: (_) => setState(() => _filter = rating),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (_loading)
                const Center(child: CircularProgressIndicator())
              else if (_failed) ...[
                const Text('Não foi possível carregar seus jogos.'),
                TextButton(
                  onPressed: _load,
                  child: const Text('Tentar novamente'),
                ),
              ] else if (_games.isEmpty) ...[
                const Text('Você ainda não avaliou nenhum jogo.'),
                const Text(
                  'Na aba Avaliar, curta, favorite ou descarte um jogo para vê-lo aqui.',
                ),
              ] else if (visibleGames.isEmpty)
                const Text('Nenhum jogo neste filtro.'),
            ],
          );
        },
      ),
    );
  }

  Widget _ratedGameTile(RatedGame game) {
    final icon = switch (game.rating) {
      GameRating.favorite => Icons.star_outline,
      GameRating.like => Icons.favorite_border,
      GameRating.dislike => Icons.close,
    };
    final imageUrl = game.imageUrl;
    const fallback = Center(child: Icon(Icons.games));
    return Card(
      key: ValueKey(game.id),
      child: ListTile(
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            width: 44,
            height: 44,
            child: imageUrl == null || imageUrl.isEmpty
                ? fallback
                : Image.network(
                    imageUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => fallback,
                  ),
          ),
        ),
        title: Text(game.title),
        subtitle: Text(game.rating.label),
        trailing: Icon(icon),
      ),
    );
  }
}
