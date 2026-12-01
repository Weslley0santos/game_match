import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_match/core/session/user_session.dart';
import 'package:game_match/features/profile/screens/profile_screen.dart';

import 'helpers/screen_test_data.dart';

void main() {
  setUp(() {
    UserSession.setUser({
      'id': screenTestUserId,
      'username': 'jogador_a',
      'accessToken': 'profile-test-token',
    });
  });
  tearDown(UserSession.clear);

  testWidgets('filtra avaliações sem refazer a consulta e mostra capa ausente', (tester) async {
    var loggedOut = false;
    final api = ScreenTestApi((_) => jsonScreenResponse([
      {'gameId': 1, 'gameTitle': 'Hades', 'gameImageUrl': null, 'type': 'FAVORITE'},
      {'gameId': 2, 'gameTitle': 'Portal 2', 'gameImageUrl': null, 'type': 'LIKE'},
      {'gameId': 3, 'gameTitle': 'Dead Cells', 'gameImageUrl': null, 'type': 'DISLIKE'},
    ]));
    await api.run(() async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: ProfileScreen(onLogout: () => loggedOut = true))));
      await tester.pumpAndSettle();
      expect(find.text('@jogador_a'), findsOneWidget);
      expect(find.text('Hades'), findsOneWidget);
      expect(find.text('Portal 2'), findsOneWidget);
      expect(find.text('Dead Cells'), findsOneWidget);
      expect(find.byIcon(Icons.games), findsNWidgets(3));
      for (final (filter, visible) in [('Favoritos', 'Hades'), ('Curtidos', 'Portal 2'), ('Descartados', 'Dead Cells')]) {
        await tester.tap(find.text(filter));
        await tester.pumpAndSettle();
        for (final game in ['Hades', 'Portal 2', 'Dead Cells']) {
          expect(find.text(game), game == visible ? findsOneWidget : findsNothing);
        }
      }
      expect(api.requests.single.url.path, '/ratings/me/games');
      expect(api.requests.single.headers['authorization'], 'Bearer profile-test-token');
      await tester.tap(find.text('Sair'));
      expect(loggedOut, isTrue);
    });
  });

  testWidgets('distingue falha de lista vazia e permite tentar de novo', (tester) async {
    var calls = 0;
    final api = ScreenTestApi((_) => ++calls == 1
        ? jsonScreenResponse({}, status: 500)
        : jsonScreenResponse([]));
    await api.run(() async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: ProfileScreen(onLogout: () {}))));
      await tester.pumpAndSettle();
      expect(find.text('Não foi possível carregar seus jogos.'), findsOneWidget);
      expect(find.text('Você ainda não avaliou nenhum jogo.'), findsNothing);
      await tester.tap(find.text('Tentar novamente'));
      await tester.pumpAndSettle();
      expect(find.text('Você ainda não avaliou nenhum jogo.'), findsOneWidget);
      expect(calls, 2);
    });
  });

  testWidgets('informa quando só o filtro atual está vazio', (tester) async {
    final api = ScreenTestApi((_) => jsonScreenResponse([
      {'gameId': 1, 'gameTitle': 'Hades', 'type': 'FAVORITE'},
    ]));
    await api.run(() async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: ProfileScreen(onLogout: () {}))));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Curtidos'));
      await tester.pumpAndSettle();
      expect(find.text('Nenhum jogo neste filtro.'), findsOneWidget);
      expect(find.text('Você ainda não avaliou nenhum jogo.'), findsNothing);
    });
  });
}
