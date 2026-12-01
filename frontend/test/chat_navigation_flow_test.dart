import 'dart:convert';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_match/core/session/user_session.dart';
import 'package:game_match/features/navegation/widgets/main_navegation.dart';

import 'helpers/screen_test_data.dart';

void main() {
  setUp(() {
    UserSession.setUser({
      'id': screenTestUserId,
      'username': 'jogador_a',
      'accessToken': 'chat-flow-token',
    });
  });

  tearDown(UserSession.clear);

  testWidgets(
    'A envia mensagem pelo atalho Amigos e a lista atualiza ao retornar',
    (tester) async {
      var conversationsReads = 0;
      var hasConversation = false;
      final sentMessage = Completer<void>();
      final api = friendsScreenApi(
        acceptedFriends: [screenFriendship()],
        override: (request) {
          if (request.url.path == '/chat/conversations') {
            expect(request.headers['authorization'], 'Bearer chat-flow-token');
            conversationsReads++;
            return jsonScreenResponse(
              hasConversation
                  ? [
                      {
                        'friendId': screenTestFriendId,
                        'friendName': 'Bia',
                        'lastMessage': {
                          'id': 1,
                          'senderId': screenTestUserId,
                          'text': 'Oi, Bia!',
                          'sentAt': '2026-12-01T12:01:00Z',
                        },
                      },
                    ]
                  : [],
            );
          }
          if (request.url.path ==
              '/chat/with/$screenTestFriendId/messages') {
            expect(request.headers['authorization'], 'Bearer chat-flow-token');
            if (request.method == 'POST') {
              final body = jsonDecode(request.body) as Map<String, dynamic>;
              expect(body['text'], 'Oi, Bia!');
              hasConversation = true;
              sentMessage.complete();
              return jsonScreenResponse(
                {
                  'id': 1,
                  'senderId': screenTestUserId,
                  'text': body['text'],
                  'sentAt': '2026-12-01T12:01:00Z',
                },
                status: 201,
              );
            }
            return jsonScreenResponse({'messages': [], 'nextBeforeId': null});
          }
          return null;
        },
      );

      await api.run(() async {
        await tester.pumpWidget(
          const MaterialApp(home: MainNavigation(initialTab: MainTab.chat)),
        );
        await tester.pumpAndSettle();
        expect(find.text('Ver amigos'), findsOneWidget);
        expect(conversationsReads, 1);

        await tester.tap(find.byTooltip('Amigos'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Bia'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Conversar'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        await tester.enterText(find.byType(TextField), 'Oi, Bia!');
        await tester.tap(find.text('Enviar'));
        await sentMessage.future;
        await tester.pump();
        expect(find.text('Oi, Bia!'), findsOneWidget);

        final navigator = tester.state<NavigatorState>(find.byType(Navigator));
        navigator.pop();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        navigator.pop();
        await tester.pumpAndSettle();

        expect(find.text('Oi, Bia!'), findsOneWidget);
        expect(conversationsReads, greaterThan(1));
        expect(
          api.requests.where(
            (request) =>
                request.method == 'POST' &&
                request.url.path ==
                    '/chat/with/$screenTestFriendId/messages',
          ),
          hasLength(1),
        );
      });
    },
  );
}
