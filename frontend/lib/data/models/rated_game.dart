enum GameRating {
  like('LIKE', 'Curtidos', 'Curtido'),
  favorite('FAVORITE', 'Favoritos', 'Favorito'),
  dislike('DISLIKE', 'Descartados', 'Descartado');

  const GameRating(this.apiValue, this.filterLabel, this.label);

  final String apiValue;
  final String filterLabel;
  final String label;
}

class RatedGame {
  const RatedGame({
    required this.id,
    required this.title,
    required this.imageUrl,
    required this.rating,
  });

  factory RatedGame.fromJson(Map<String, dynamic> json) => RatedGame(
    id: json['gameId'] as int,
    title: json['gameTitle'] as String? ?? 'Jogo desconhecido',
    imageUrl: json['gameImageUrl'] as String?,
    rating: GameRating.values.firstWhere(
      (rating) => rating.apiValue == json['type'],
    ),
  );

  final int id;
  final String title;
  final String? imageUrl;
  final GameRating rating;
}
