import 'package:flutter/material.dart';

import '../../../core/session/user_session.dart';
import '../../../data/models/game_model.dart';
import '../../navegation/widgets/main_navegation.dart';
import '../controllers/swipe_controller.dart';
import '../widgets/action_buttons.dart';
import '../widgets/game_card.dart';

enum _SwipeRating {
  like('Gostei', Colors.green),
  dislike('Não gostei', Colors.red),
  favorite('Quero jogar', Colors.amber);

  const _SwipeRating(this.label, this.color);

  final String label;
  final Color color;
}

class SwipeScreen extends StatefulWidget {
  const SwipeScreen({super.key, this.onShowSharedGames, this.onShowFriends});

  final VoidCallback? onShowSharedGames;
  final VoidCallback? onShowFriends;

  @override
  State<SwipeScreen> createState() => _SwipeScreenState();
}

class _SwipeScreenState extends State<SwipeScreen> {
  static const _swipeThreshold = 72.0;
  static const _returnDuration = Duration(milliseconds: 180);

  final controller = SwipeController();
  bool _includeRatedGames = false;
  bool _isDragging = false;
  bool _isSubmitting = false;
  Offset _dragOffset = Offset.zero;

  @override
  void initState() {
    super.initState();
    loadGames();
  }

  Future<void> loadGames({bool includeRatedGames = false}) async {
    final userId = UserSession.userId;

    if (userId == null || controller.isLoading) {
      return;
    }

    _includeRatedGames = includeRatedGames;
    final loading = controller.loadGames(
      userId,
      includeRatedGames: includeRatedGames,
    );
    setState(() {});
    await loading;

    if (mounted) {
      setState(() {});
    }
  }

  void openTab(MainTab tab) {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (context) => MainNavigation(initialTab: tab),
      ),
    );
  }

  Future<void> _registerRating(_SwipeRating rating) async {
    final userId = UserSession.userId;
    if (userId == null || _isSubmitting) return;

    setState(() {
      _isSubmitting = true;
      _isDragging = false;
      _dragOffset = Offset.zero;
    });
    final action = switch (rating) {
      _SwipeRating.like => controller.likeGame,
      _SwipeRating.dislike => controller.dislikeGame,
      _SwipeRating.favorite => controller.favoriteGame,
    };
    try {
      await action(userId);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Não foi possível registrar a avaliação."),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  _SwipeRating? get _dragRating {
    if (_dragOffset == Offset.zero) return null;
    if (_dragOffset.dx.abs() >= _dragOffset.dy.abs()) {
      return _dragOffset.dx > 0 ? _SwipeRating.like : _SwipeRating.dislike;
    }
    return _dragOffset.dy < 0 ? _SwipeRating.favorite : null;
  }

  void _startDrag(DragStartDetails _) {
    if (_isSubmitting) return;
    setState(() {
      _isDragging = true;
      _dragOffset = Offset.zero;
    });
  }

  void _updateDrag(DragUpdateDetails details) {
    if (!_isDragging) return;
    setState(() => _dragOffset += details.delta);
  }

  void _endDrag(DragEndDetails _) {
    if (!_isDragging) return;
    final rating = _dragRating;
    if (rating == null ||
        (_dragOffset.dx.abs() < _swipeThreshold &&
            _dragOffset.dy.abs() < _swipeThreshold)) {
      _cancelDrag();
      return;
    }
    _registerRating(rating);
  }

  void _cancelDrag() {
    if (!_isDragging) return;
    setState(() {
      _isDragging = false;
      _dragOffset = Offset.zero;
    });
  }

  Widget _buildSwipeCard(GameModel game) {
    final rating = _dragRating;
    return GestureDetector(
      onPanStart: _startDrag,
      onPanUpdate: _updateDrag,
      onPanEnd: _endDrag,
      onPanCancel: _cancelDrag,
      child: AnimatedContainer(
        key: ValueKey(game.id),
        duration: _isDragging ? Duration.zero : _returnDuration,
        curve: Curves.easeOut,
        transform: Matrix4.translationValues(_dragOffset.dx, _dragOffset.dy, 0),
        child: Stack(
          alignment: Alignment.center,
          children: [
            GameCard(game: game),
            if (rating != null)
              Align(
                alignment: const Alignment(0, -0.4),
                child: IgnorePointer(
                  child: Chip(
                    label: Text(
                      rating.label,
                      style: TextStyle(color: rating.color),
                    ),
                    backgroundColor: Colors.black87,
                    side: BorderSide(color: rating.color, width: 2),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (controller.isLoading || UserSession.userId == null) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (controller.hasLoadError) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Não foi possível carregar a lista de jogos para avaliação.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white, fontSize: 18),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () =>
                      loadGames(includeRatedGames: _includeRatedGames),
                  child: const Text('Tentar novamente'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (controller.games.isEmpty) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text(
                  'Você já avaliou todos os jogos disponíveis.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Reinicie a avaliação para revisar suas escolhas e atualizar seus interesses.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: widget.onShowSharedGames ?? () => openTab(MainTab.sharedGames),
                    child: const Text('Ver jogos compatíveis'),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: widget.onShowFriends ?? () => openTab(MainTab.friends),
                    child: const Text('Ver amigos'),
                  ),
                ),
                const SizedBox(height: 8),
                ElevatedButton(
                  onPressed: () => loadGames(includeRatedGames: true),
                  child: const Text('Reiniciar avaliação'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (controller.finished) {
      return Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(title: const Text('Game Match')),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text(
                'Você avaliou todos os jogos',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: 220,
                child: ElevatedButton(
                  onPressed: widget.onShowSharedGames ?? () => openTab(MainTab.sharedGames),
                  child: const Text('Ver jogos compatíveis'),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: 220,
                child: ElevatedButton(
                  onPressed: widget.onShowFriends ?? () => openTab(MainTab.friends),
                  child: const Text('Ver amigos'),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: 220,
                child: ElevatedButton(
                  onPressed: () => loadGames(includeRatedGames: true),
                  child: const Text('Reiniciar avaliação'),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final game = controller.currentGame;

    if (game == null) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: Text(
            "Carregando jogos...",
            style: TextStyle(color: Colors.white),
          ),
        ),
      );
    }
    final canRateWithButtons = !_isDragging && !_isSubmitting;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          const Positioned(
            top: 16,
            left: 16,
            right: 16,
            child: Text(
              "Avalie jogos para encontrar compatibilidades com seus amigos.",
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white70, fontSize: 14),
            ),
          ),
          _buildSwipeCard(game),
          if (_isSubmitting)
            const Positioned(
              top: 0,
              left: 16,
              right: 16,
              child: LinearProgressIndicator(
                semanticsLabel: 'Enviando avaliação',
              ),
            ),
          ActionButtons(
            onDislike: canRateWithButtons
                ? () => _registerRating(_SwipeRating.dislike)
                : null,
            onLike: canRateWithButtons
                ? () => _registerRating(_SwipeRating.like)
                : null,
            onFavorite: canRateWithButtons
                ? () => _registerRating(_SwipeRating.favorite)
                : null,
          ),
        ],
      ),
    );
  }
}
