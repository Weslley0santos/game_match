import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_match/core/session/user_session.dart';
import 'package:game_match/features/games/screens/games_screen.dart';
import 'package:http/http.dart' as http;

import 'helpers/screen_test_data.dart';

void main() {
  setUp(() {
    UserSession.setUser({
      'id': screenTestUserId,
      'name': 'Jogador',
      'username': 'jogador_27',
      'accessToken': 'games-widget-test-token',
    });
  });

  tearDown(UserSession.clear);

  testWidgets('cabecalho identifica o jogo selecionado alem do nome', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: GameDetailHeader(
            title: 'Hogwarts Legacy',
            imageUrl: 'https://example.com/hogwarts.jpg',
            compatibleFriends: 3,
            favoriteFriends: 1,
          ),
        ),
      ),
    );

    expect(find.text('Hogwarts Legacy'), findsOneWidget);
    expect(find.text('3 amigos interessados · 1 quer jogar'), findsOneWidget);

    final image = tester.widget<Image>(find.byType(Image));
    final provider = image.image as NetworkImage;
    expect(provider.url, 'https://example.com/hogwarts.jpg');
  });
  testWidgets('exibe carregamento enquanto busca jogos compatíveis', (
    tester,
  ) async {
    final gamesResponse = Completer<http.Response>();
    final api = gamesScreenApi(
      override: (request) =>
          request.url.path == '/matches/users/$screenTestUserId/games'
              ? gamesResponse.future
              : null,
    );

    await api.run(() async {
      await tester.pumpWidget(const MaterialApp(home: GamesScreen()));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      gamesResponse.complete(jsonScreenResponse([screenCompatibleGame()]));
      await tester.pumpAndSettle();

      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('Portal 2'), findsOneWidget);
    });
  });

  testWidgets('mostra erro se falhar ao carregar compatibilidade', (
    tester,
  ) async {
    final api = gamesScreenApi(
      override: (request) =>
          request.url.path == '/matches/users/$screenTestUserId/games'
              ? jsonScreenResponse({'message': 'offline'}, status: 500)
              : null,
    );

    await api.run(() async {
      await tester.pumpWidget(const MaterialApp(home: GamesScreen()));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Não foi possível carregar jogos compatíveis'),
        findsOneWidget,
      );
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });
  });

  testWidgets('mostra jogos compatíveis vazios', (tester) async {
    final api = gamesScreenApi();
    await api.run(() async {
      await tester.pumpWidget(const MaterialApp(home: GamesScreen()));
      await tester.pumpAndSettle();
      expect(find.textContaining('Nenhum jogo compatível encontrado ainda'), findsOneWidget);
      expect(find.text('Convites'), findsNothing);
    });
  });

  testWidgets('separa amigos que gostaram dos que querem jogar', (
    tester,
  ) async {
    final api = gamesScreenApi(
      games: [screenCompatibleGame()],
      interestedFriendsByGame: {
        screenTestGameId: [
          screenInterestedFriend(interestType: 'LIKE'),
          screenInterestedFriend(friendId: 79, friendName: 'Caio'),
        ],
      },
    );

    await api.run(() async {
      await tester.pumpWidget(const MaterialApp(home: GamesScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Portal 2'));
      await tester.pumpAndSettle();

      expect(find.text('Gostaram'), findsOneWidget);
      expect(find.text('Querem jogar'), findsOneWidget);
      expect(find.text('Bia'), findsOneWidget);
      expect(find.text('Caio'), findsOneWidget);
      expect(find.text('Gostou'), findsOneWidget);
      expect(find.text('Quer jogar'), findsOneWidget);
    });
  });

  testWidgets('mostra estado vazio para jogo sem amigos interessados', (
    tester,
  ) async {
    final api = gamesScreenApi(games: [screenCompatibleGame()]);

    await api.run(() async {
      await tester.pumpWidget(const MaterialApp(home: GamesScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Portal 2'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Nenhum amigo interessado encontrado'),
        findsOneWidget,
      );
    });
  });


  testWidgets('envia convite a amigo interessado e mostra status', (
    tester,
  ) async {
    final sentInvites = <Map<String, dynamic>>[];
    final api = gamesScreenApi(
      games: [screenCompatibleGame()],
      interestedFriendsByGame: {
        screenTestGameId: [screenInterestedFriend()],
      },
      sentInvites: sentInvites,
      override: (request) {
        if (request.method == 'POST' && request.url.path == '/play-invites') {
          final invite = screenInvite(
            senderId: screenTestUserId,
            senderName: 'Jogador',
            receiverId: screenTestFriendId,
            receiverName: 'Bia',
          );
          sentInvites.add(invite);
          return jsonScreenResponse(invite, status: 201);
        }
        return null;
      },
    );

    await api.run(() async {
      await tester.pumpWidget(const MaterialApp(home: GamesScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Portal 2'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Convidar para jogar'));
      await tester.pumpAndSettle();

      expect(find.text('Convite para jogar enviado.'), findsOneWidget);
      expect(find.text('Convite enviado'), findsOneWidget);
      expect(
        api.requests.any(
          (request) =>
              request.method == 'POST' &&
              request.url.path == '/play-invites' &&
              request.url.queryParameters['receiverId'] ==
                  '$screenTestFriendId' &&
              request.url.queryParameters['gameId'] == '$screenTestGameId',
        ),
        isTrue,
      );

    });
  });

  testWidgets('usa ícone de fallback se a capa do jogo falhar', (
    tester,
  ) async {
    final api = gamesScreenApi(
      games: [screenCompatibleGame(imageUrl: 'https://invalid.example/game.jpg')],
    );

    await api.run(() async {
      await tester.pumpWidget(const MaterialApp(home: GamesScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Portal 2'), findsOneWidget);
      expect(find.byIcon(Icons.games), findsOneWidget);
    });
  });

  testWidgets('mostra o aceito antes de um convite recusado do mesmo jogo', (tester) async {
    final api = gamesScreenApi(
      games: [screenCompatibleGame()],
      interestedFriendsByGame: {
        screenTestGameId: [screenInterestedFriend()],
      },
      sentInvites: [
        for (final (id, status) in [(90, 'REJECTED'), (91, 'ACCEPTED')])
          screenInvite(
            id: id,
            senderId: screenTestUserId,
            receiverId: screenTestFriendId,
            status: status,
          ),
      ],
    );
    await api.run(() async {
      await tester.pumpWidget(const MaterialApp(home: GamesScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Portal 2'));
      await tester.pumpAndSettle();
      expect(find.text('Convite aceito'), findsOneWidget);
      expect(find.text('Convite recusado'), findsNothing);
    });
  });

  testWidgets('mantém ação disponível e mostra erro se envio de convite falha', (
    tester,
  ) async {
    final api = gamesScreenApi(
      games: [screenCompatibleGame()],
      interestedFriendsByGame: {
        screenTestGameId: [screenInterestedFriend()],
      },
      override: (request) =>
          request.method == 'POST' && request.url.path == '/play-invites'
              ? jsonScreenResponse({'message': 'conflict'}, status: 500)
              : null,
    );

    await api.run(() async {
      await tester.pumpWidget(const MaterialApp(home: GamesScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Portal 2'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Convidar para jogar'));
      await tester.pumpAndSettle();

      expect(find.text('Não foi possível enviar o convite.'), findsOneWidget);
      expect(find.text('Convite para jogar enviado.'), findsNothing);
      expect(find.text('Convidar para jogar'), findsOneWidget);
    });
  });
}
