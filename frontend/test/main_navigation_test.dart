import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_match/core/session/user_session.dart';
import 'package:game_match/features/auth/screens/login_screen.dart';
import 'package:game_match/features/navegation/widgets/main_navegation.dart';
import 'package:http/http.dart' as http;

import 'helpers/screen_test_data.dart';

void main() {
  setUp(() {
    UserSession.setUser({
      'id': screenTestUserId,
      'username': 'jogador_a',
      'accessToken': 'navigation-test-token',
    });
  });

  tearDown(UserSession.clear);

  testWidgets('cinco destinos conectam Avaliar, Jogos, Chat, Convites e Perfil', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 740);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var ratingsReads = 0;
    final api = ScreenTestApi((request) {
      if (request.url.path == '/matches/users/$screenTestUserId/games') {
        return jsonScreenResponse({'message': 'offline'}, status: 500);
      }
      if (request.url.path == '/ratings/me/games') {
        expect(request.headers['authorization'], 'Bearer navigation-test-token');
        ratingsReads++;
        return jsonScreenResponse([
          {'gameId': 34, 'gameTitle': 'Portal 2', 'type': ratingsReads == 1 ? 'LIKE' : 'FAVORITE'},
        ]);
      }
      return jsonScreenResponse([]);
    });

    await api.run(() async {
      await tester.pumpWidget(const MaterialApp(home: MainNavigation()));
      await tester.pumpAndSettle();
      final navigation = find.byType(NavigationBar);
      Finder destination(String name) => find.descendant(
        of: navigation,
        matching: find.text(name),
      );

      expect(find.byType(NavigationDestination), findsNWidgets(5));
      await tester.tap(find.text('Ver jogos compatíveis'));
      await tester.pumpAndSettle();
      expect(find.text('Jogos em comum'), findsOneWidget);
      expect(find.textContaining('Não foi possível carregar jogos compatíveis'), findsOneWidget);
      expect(tester.state<NavigatorState>(find.byType(Navigator)).canPop(), isFalse);

      await tester.tap(destination('Convites'));
      await tester.pumpAndSettle();
      expect(find.text('Nenhum convite recebido no momento.'), findsOneWidget);

      await tester.tap(destination('Perfil'));
      await tester.pumpAndSettle();
      expect(find.text('Portal 2'), findsOneWidget);
      expect(find.text('Curtido'), findsOneWidget);
      await tester.tap(destination('Chat'));
      await tester.pumpAndSettle();
      expect(destination('Amigos'), findsNothing);
      await tester.tap(find.byTooltip('Amigos'));
      await tester.pumpAndSettle();
      expect(find.text('Solicitações'), findsOneWidget);
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
      expect(tester.widget<NavigationBar>(navigation).selectedIndex, 2);
      await tester.tap(destination('Perfil'));
      await tester.pumpAndSettle();
      expect(find.text('Favorito'), findsOneWidget);
      expect(ratingsReads, 2);

      await tester.tap(find.text('Sair'));
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(UserSession.isLogged, isFalse);
      expect(UserSession.accessToken, isNull);
      expect(tester.state<NavigatorState>(find.byType(Navigator)).canPop(), isFalse);
    });
  });

  testWidgets('fecha Amigos pelo atalho de Avaliar durante o carregamento', (tester) async {
    final pendingUsers = Completer<http.Response>();
    final api = ScreenTestApi((request) {
      if (request.url.path == '/users') return pendingUsers.future;
      return jsonScreenResponse([]);
    });

    await api.run(() async {
      await tester.pumpWidget(const MaterialApp(home: MainNavigation()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ver amigos'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      expect(navigator.canPop(), isTrue);
      navigator.pop();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Convites'));
      await tester.pumpAndSettle();
      pendingUsers.complete(jsonScreenResponse([]));
      await tester.pumpAndSettle();
      expect(find.text('Nenhum convite recebido no momento.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('Chat vazio abre Amigos e Conversar abre uma conversa nova', (
    tester,
  ) async {
    final api = friendsScreenApi(
      acceptedFriends: [screenFriendship()],
      override: (request) => switch (request.url.path) {
        '/games' || '/ratings/user/$screenTestUserId' || '/chat/conversations' =>
          jsonScreenResponse([]),
        '/chat/with/$screenTestFriendId/messages' =>
          jsonScreenResponse({'messages': [], 'nextBeforeId': null}),
        _ => null,
      },
    );

    await api.run(() async {
      await tester.pumpWidget(const MaterialApp(home: MainNavigation()));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Chat'),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ver amigos'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bia'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Conversar'));
      await tester.pumpAndSettle();

      expect(find.text('Bia'), findsOneWidget);
      expect(
        api.requests.any((request) =>
            request.url.path == '/chat/with/$screenTestFriendId/messages'),
        isTrue,
      );
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator.pop();
      await tester.pumpAndSettle();
      expect(find.text('Conversar'), findsOneWidget);
      navigator.pop();
      await tester.pumpAndSettle();
      expect(find.text('Ver amigos'), findsOneWidget);
    });
  });

  testWidgets('trocar de conta recarrega Perfil e Convites com a nova sessão', (tester) async {
    const nextUserId = 29;
    final api = ScreenTestApi((request) {
      final currentIsA = request.headers['authorization'] == 'Bearer navigation-test-token';
      final userId = currentIsA ? screenTestUserId : nextUserId;
      switch (request.url.path) {
        case '/users/login':
          expect(request.method, 'POST');
          return jsonScreenResponse({
            'id': nextUserId,
            'name': 'Jogador B',
            'username': 'jogador_b',
            'accessToken': 'second-navigation-test-token',
          });
        case '/ratings/me/games':
          if (!currentIsA) {
            expect(request.headers['authorization'], 'Bearer second-navigation-test-token');
          }
          return jsonScreenResponse([
            {'gameId': userId, 'gameTitle': currentIsA ? 'Jogo de A' : 'Jogo de B', 'type': 'LIKE'},
          ]);
        case '/play-invites/$screenTestUserId/received':
        case '/play-invites/$nextUserId/received':
          expect(request.url.path, '/play-invites/$userId/received');
          return jsonScreenResponse([
            screenInvite(gameTitle: currentIsA ? 'Convite de A' : 'Convite de B'),
          ]);
        default:
          return jsonScreenResponse([]);
      }
    });

    await api.run(() async {
      await tester.pumpWidget(const MaterialApp(home: MainNavigation(initialTab: MainTab.profile)));
      await tester.pumpAndSettle();

      Future<void> openTab(String name) async {
        await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(name)));
        await tester.pumpAndSettle();
      }

      expect(find.text('@jogador_a'), findsOneWidget);
      expect(find.text('Jogo de A'), findsOneWidget);
      await openTab('Convites');
      expect(find.text('Convite de A'), findsOneWidget);
      await openTab('Perfil');
      await tester.tap(find.text('Sair'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).at(0), 'jogador_b');
      await tester.enterText(find.byType(TextFormField).at(1), 'senha123');
      await tester.tap(find.text('Entrar'));
      await tester.pumpAndSettle();

      await openTab('Perfil');
      expect(find.text('@jogador_b'), findsOneWidget);
      expect(find.text('Jogo de B'), findsOneWidget);
      expect(find.text('Jogo de A'), findsNothing);
      await openTab('Convites');
      expect(find.text('Convite de B'), findsOneWidget);
      expect(find.text('Convite de A'), findsNothing);
    });
  });
}
