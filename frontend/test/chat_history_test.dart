import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_match/core/session/user_session.dart';
import 'package:game_match/features/chat/screens/chat_screen.dart';

import 'helpers/screen_test_data.dart';

void main() {
  const app = MaterialApp(
    home: ChatScreen(friendId: screenTestFriendId, friendName: 'Bia'),
  );
  final endpoint = '/chat/with/$screenTestFriendId/messages';

  Map<String, Object?> page(List<int> ids, {int? next}) => {
    'messages': [
      for (final id in ids)
        {
          'id': id,
          'senderId': screenTestFriendId,
          'text': 'Mensagem $id',
          'sentAt': '2026-12-01T22:00:00Z',
        },
    ],
    'nextBeforeId': next,
  };

  setUp(() {
    UserSession.setUser({'id': screenTestUserId, 'accessToken': 'history-test'});
  });
  tearDown(UserSession.clear);

  testWidgets('poll mantém a próxima página antiga e deduplica a nova', (
    tester,
  ) async {
    var latestReads = 0;
    final api = ScreenTestApi((request) {
      expect(request.url.path, endpoint);
      return switch (request.url.queryParameters['beforeId']) {
        '104' => jsonScreenResponse(page([103, 102], next: 102)),
        '102' => jsonScreenResponse(page([101])),
        null => jsonScreenResponse(++latestReads == 1
            ? page([105, 104], next: 104)
            : page([106, 105], next: 105)),
        final cursor => throw StateError('Cursor inesperado $cursor'),
      };
    });

    await api.run(() async {
      await tester.pumpWidget(app);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mensagens anteriores'));
      await tester.pumpAndSettle();
      expect(find.text('Mensagem 102'), findsOneWidget);

      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('Mensagem 106'), findsOneWidget);
      expect(find.text('Mensagem 105'), findsOneWidget);
      await tester.tap(find.text('Mensagens anteriores'));
      await tester.pumpAndSettle();
      expect(find.text('Mensagem 101'), findsOneWidget);
      expect(find.text('Mensagens anteriores'), findsNothing);
      expect(
        api.requests.map((request) => request.url.queryParameters['beforeId']),
        [null, '104', null, '102'],
      );
    });
  });

  testWidgets('pausa enquanto coberto e apaga mensagens quando perde acesso', (
    tester,
  ) async {
    var denied = false;
    final api = ScreenTestApi((request) {
      expect(request.url.path, endpoint);
      return denied
          ? jsonScreenResponse({}, status: 403)
          : jsonScreenResponse(page([105]));
    });

    await api.run(() async {
      await tester.pumpWidget(app);
      await tester.pumpAndSettle();
      expect(find.text('Mensagem 105'), findsOneWidget);

      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator.push<void>(MaterialPageRoute(
        builder: (context) => const Scaffold(body: Text('Outra rota')),
      ));
      await tester.pumpAndSettle();
      final readsBeforeWaiting = api.requests.length;
      await tester.pump(const Duration(seconds: 12));
      expect(api.requests.length, readsBeforeWaiting);

      denied = true;
      navigator.pop();
      await tester.pumpAndSettle();
      expect(find.textContaining('acesso a esta conversa'), findsOneWidget);
      expect(find.text('Mensagem 105'), findsNothing);
      expect(find.byType(TextField), findsNothing);
      final readsAfterDenial = api.requests.length;
      await tester.pump(const Duration(seconds: 12));
      expect(api.requests.length, readsAfterDenial);
    });
  });

  testWidgets('atualiza no retorno do app e pausa em segundo plano', (tester) async {
    var lastId = 105;
    final api = ScreenTestApi((_) => jsonScreenResponse(page([lastId])));

    await api.run(() async {
      await tester.pumpWidget(app);
      await tester.pumpAndSettle();
      expect(find.text('Mensagem 105'), findsOneWidget);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      final readsBeforePause = api.requests.length;
      lastId = 106;
      await tester.pump(const Duration(seconds: 12));
      expect(api.requests.length, readsBeforePause);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(api.requests.length, readsBeforePause + 1);
      expect(api.requests.last.url.path, endpoint);
      expect(find.text('Mensagem 106'), findsOneWidget);
    });
  });
}
