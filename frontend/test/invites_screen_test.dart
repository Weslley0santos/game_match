import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_match/core/session/user_session.dart';
import 'package:game_match/features/invites/screens/invites_screen.dart';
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

  for (final action in ['Aceitar', 'Recusar']) {
    testWidgets('atualiza o convite recebido após $action', (tester) async {
      final receivedInvite = screenInvite();
      final endpoint = action == 'Aceitar' ? 'accept' : 'reject';
      final api = gamesScreenApi(
        receivedInvites: [receivedInvite],
        override: (request) {
          if (request.method == 'PUT' &&
              request.url.path == '/play-invites/90/$endpoint') {
            receivedInvite['status'] =
                action == 'Aceitar' ? 'ACCEPTED' : 'REJECTED';
            return jsonScreenResponse(receivedInvite);
          }
          return null;
        },
      );

      await api.run(() async {
        await tester.pumpWidget(const MaterialApp(home: Scaffold(body: InvitesScreen())));
        await tester.pumpAndSettle();
        expect(find.text('Portal 2'), findsOneWidget);

        await tester.tap(find.text(action));
        await tester.pumpAndSettle();

        expect(
          find.textContaining(
            action == 'Aceitar' ? 'Status: Aceito' : 'Status: Recusado',
          ),
          findsOneWidget,
        );
        expect(
          api.requests.any((request) => request.url.path == '/play-invites/90/$endpoint'),
          isTrue,
        );
      });
    });
  }

  for (final action in ['Aceitar', 'Recusar']) {
    testWidgets('mantém convite pendente e mostra erro ao $action falhar', (
      tester,
    ) async {
      final endpoint = action == 'Aceitar' ? 'accept' : 'reject';
      final errorText = action == 'Aceitar'
          ? 'Não foi possível aceitar o convite.'
          : 'Não foi possível recusar o convite.';
      final api = gamesScreenApi(
        receivedInvites: [screenInvite()],
        override: (request) =>
            request.method == 'PUT' &&
                    request.url.path == '/play-invites/90/$endpoint'
                ? jsonScreenResponse({'message': 'offline'}, status: 500)
                : null,
      );

      await api.run(() async {
        await tester.pumpWidget(const MaterialApp(home: Scaffold(body: InvitesScreen())));
        await tester.pumpAndSettle();

        await tester.tap(find.text(action));
        await tester.pumpAndSettle();

        expect(find.text(errorText), findsOneWidget);
        expect(find.textContaining('Status: Pendente'), findsOneWidget);
        expect(find.text(action), findsOneWidget);
        expect(find.text('Convite para jogar aceito.'), findsNothing);
        expect(find.text('Convite para jogar recusado.'), findsNothing);
      });
    });
  }

  testWidgets('mantém Enviados acessível quando Recebidos falha e permite tentar de novo', (tester) async {
    var attempts = 0;
    final api = gamesScreenApi(
      sentInvites: [screenInvite(gameTitle: 'Hades', receiverName: 'Caio')],
      override: (request) {
        if (!request.url.path.endsWith('/received')) return null;
        if (++attempts == 1) return jsonScreenResponse({}, status: 500);
        return jsonScreenResponse([screenInvite()]);
      },
    );
    await api.run(() async {
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: InvitesScreen())));
      await tester.pumpAndSettle();
      expect(find.textContaining('Não foi possível carregar'), findsOneWidget);
      expect(find.text('Nenhum convite recebido no momento.'), findsNothing);
      await tester.tap(find.text('Enviados'));
      await tester.pumpAndSettle();
      expect(find.text('Hades'), findsOneWidget);
      expect(find.text('Aceitar'), findsNothing);
      await tester.tap(find.text('Recebidos'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tentar novamente'));
      await tester.pumpAndSettle();
      expect(find.text('Portal 2'), findsOneWidget);
      expect(find.text('Aceitar'), findsOneWidget);
    });
  });

  testWidgets('bloqueia uma segunda ação enquanto responde e atualiza após conflito', (tester) async {
    final completion = Completer<http.Response>();
    final invite = screenInvite();
    final api = gamesScreenApi(
      receivedInvites: [invite],
      override: (request) => request.method == 'PUT' ? completion.future : null,
    );
    await api.run(() async {
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: InvitesScreen())));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aceitar'));
      await tester.pump();
      expect(tester.widget<TextButton>(find.widgetWithText(TextButton, 'Recusar')).onPressed, isNull);
      expect(tester.widget<TextButton>(find.widgetWithText(TextButton, 'Aceitar')).onPressed, isNull);
      invite['status'] = 'ACCEPTED';
      completion.complete(jsonScreenResponse({}, status: 409));
      await tester.pumpAndSettle();
      expect(api.requests.where((request) => request.method == 'PUT'), hasLength(1));
      expect(find.textContaining('Status: Aceito'), findsOneWidget);
      expect(find.text('Recusar'), findsNothing);
    });
  });
}
