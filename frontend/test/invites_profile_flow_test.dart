import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_match/core/session/user_session.dart';
import 'package:game_match/features/navegation/widgets/main_navegation.dart';
import 'package:http/http.dart' as http;

import 'helpers/screen_test_data.dart';

void main() {
  setUp(() {
    UserSession.setUser({
      'id': screenTestUserId,
      'name': 'Jogador',
      'username': 'jogador_27',
      'accessToken': 'flow-test-token',
    });
  });

  tearDown(UserSession.clear);

  testWidgets('convite enviado em Jogos aparece em Convites > Enviados', (
    tester,
  ) async {
    final sentInvites = <Map<String, dynamic>>[];
    final api = ScreenTestApi((request) {
      expect(request.headers['authorization'], 'Bearer flow-test-token');
      switch (request.url.path) {
        case '/matches/users/$screenTestUserId/games':
          return jsonScreenResponse([screenCompatibleGame()]);
        case '/matches/users/$screenTestUserId/games/$screenTestGameId/friends':
          return jsonScreenResponse([screenInterestedFriend()]);
        case '/play-invites':
          expect(request.method, 'POST');
          expect(request.url.queryParameters, {
            'receiverId': '$screenTestFriendId',
            'gameId': '$screenTestGameId',
          });
          final invite = screenInvite(
            senderId: screenTestUserId,
            senderName: 'Jogador',
            receiverId: screenTestFriendId,
            receiverName: 'Bia',
          );
          sentInvites.add(invite);
          return jsonScreenResponse(invite, status: 201);
        case '/play-invites/$screenTestUserId/received':
          return jsonScreenResponse([]);
        case '/play-invites/$screenTestUserId/sent':
          return jsonScreenResponse(sentInvites);
        default:
          return jsonScreenResponse({'message': 'No mock for ${request.url.path}'}, status: 404);
      }
    });

    await api.run(() async {
      await tester.pumpWidget(
        const MaterialApp(
          home: MainNavigation(initialTab: MainTab.sharedGames),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Portal 2'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Convidar para jogar'));
      await tester.pumpAndSettle();

      expect(find.text('Convite para jogar enviado.'), findsOneWidget);

      final navigation = find.byType(NavigationBar);
      await tester.tap(
        find.descendant(of: navigation, matching: find.text('Convites')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enviados'));
      await tester.pumpAndSettle();

      expect(find.text('Portal 2'), findsOneWidget);
      expect(find.text('Para: Bia\nStatus: Pendente'), findsOneWidget);
      expect(sentInvites, hasLength(1));
    });
  });

  testWidgets('Jogos atualiza o convite respondido depois da troca de aba', (
    tester,
  ) async {
    final pendingResponse = Completer<http.Response>();
    var invite = screenInvite();
    final api = ScreenTestApi((request) {
      switch (request.url.path) {
        case '/play-invites/$screenTestUserId/received':
          return jsonScreenResponse([invite]);
        case '/play-invites/$screenTestUserId/sent':
          return jsonScreenResponse([]);
        case '/play-invites/90/accept':
          expect(request.method, 'PUT');
          return pendingResponse.future;
        case '/matches/users/$screenTestUserId/games':
          return jsonScreenResponse([screenCompatibleGame()]);
        case '/matches/users/$screenTestUserId/games/$screenTestGameId/friends':
          return jsonScreenResponse([screenInterestedFriend()]);
        default:
          return jsonScreenResponse({}, status: 404);
      }
    });

    await api.run(() async {
      await tester.pumpWidget(const MaterialApp(
        home: MainNavigation(initialTab: MainTab.invites),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aceitar'));
      await tester.pump();
      await tester.tap(find.text('Em comum'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Portal 2'));
      await tester.pumpAndSettle();
      expect(find.text('Convite aceito'), findsNothing);

      invite = screenInvite(status: 'ACCEPTED');
      pendingResponse.complete(jsonScreenResponse(invite));
      await tester.pumpAndSettle();

      expect(find.text('Convite aceito'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
