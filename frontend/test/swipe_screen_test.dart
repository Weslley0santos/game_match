import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_match/core/session/user_session.dart';
import 'package:game_match/features/navegation/widgets/main_navegation.dart';
import 'package:game_match/features/swipe/screens/swipe_screen.dart';
import 'package:game_match/features/swipe/widgets/game_card.dart';
import 'package:http/http.dart' as http;

import 'helpers/screen_test_data.dart';

void main() {
  const completedMessage = 'Você já avaliou todos os jogos disponíveis.';
  const loadError =
      'Não foi possível carregar a lista de jogos para avaliação.';
  final game = {
    'id': screenTestGameId,
    'title': 'Portal 2',
    'imageUrl': '',
  };
  final nextGame = {
    'id': screenTestGameId + 1,
    'title': 'Hades',
    'imageUrl': '',
  };

  ScreenTestApi withRatings(FutureOr<http.Response> Function(http.Request) rate) {
    return ScreenTestApi((request) {
      if (request.url.path == '/games') return jsonScreenResponse([game, nextGame]);
      if (request.url.path == '/ratings/user/$screenTestUserId') {
        return jsonScreenResponse([]);
      }
      expect(request.method, 'POST');
      expect(request.url.path, '/ratings');
      return rate(request);
    });
  }

  setUp(() {
    UserSession.setUser({'id': screenTestUserId});
  });

  tearDown(UserSession.clear);

  for (final (distance, type) in [
    (const Offset(180, 0), 'LIKE'),
    (const Offset(-180, 0), 'DISLIKE'),
    (const Offset(0, -180), 'FAVORITE'),
    (const Offset(90, -180), 'FAVORITE'),
  ]) {
    testWidgets('arrasto $distance envia $type e mostra o próximo jogo', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 740);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = withRatings((_) => http.Response('', 204));

      await api.run(() async {
        await tester.pumpWidget(const MaterialApp(home: MainNavigation()));
        await tester.pumpAndSettle();
        await tester.drag(find.byType(GameCard), distance);
        await tester.pumpAndSettle();

        final sent = api.requests.where((request) => request.method == 'POST').single;
        expect(jsonDecode(sent.body), {'gameId': screenTestGameId, 'type': type});
        expect(find.text('Hades'), findsOneWidget);
        expect(find.text('Portal 2'), findsNothing);
      });
    });
  }

  testWidgets('mostra a ação durante o arrasto e cancela ao soltar cedo', (tester) async {
    final api = withRatings((_) => fail('Arrasto curto não deve avaliar.'));

    await api.run(() async {
      await tester.pumpWidget(const MaterialApp(home: SwipeScreen()));
      await tester.pumpAndSettle();
      final card = find.byType(GameCard);
      final origin = tester.getCenter(card);
      final gesture = await tester.startGesture(origin);
      await gesture.moveBy(const Offset(24, 0));
      await gesture.moveBy(const Offset(30, 0));
      await tester.pump();

      expect(tester.getCenter(card).dx, greaterThan(origin.dx));
      expect(find.text('Gostei'), findsNWidgets(2));
      await gesture.up();
      await tester.pumpAndSettle();

      expect(tester.getCenter(card), origin);
      expect(find.text('Gostei'), findsOneWidget);
      expect(api.requests.where((request) => request.method == 'POST'), isEmpty);
    });
  });

  testWidgets('arrasto predominante para baixo não avalia', (tester) async {
    final api = withRatings((_) => fail('Arrasto para baixo não deve avaliar.'));

    await api.run(() async {
      await tester.pumpWidget(const MaterialApp(home: SwipeScreen()));
      await tester.pumpAndSettle();
      final card = find.byType(GameCard);
      final origin = tester.getCenter(card);
      await tester.drag(card, const Offset(100, 180));
      await tester.pumpAndSettle();

      expect(tester.getCenter(card), origin);
      expect(find.text('Portal 2'), findsOneWidget);
      expect(api.requests.where((request) => request.method == 'POST'), isEmpty);
    });
  });

  testWidgets('aguarda a API e bloqueia botão e gesto durante o envio', (tester) async {
    final pendingRating = Completer<http.Response>();
    final api = withRatings((_) => pendingRating.future);

    await api.run(() async {
      await tester.pumpWidget(const MaterialApp(home: SwipeScreen()));
      await tester.pumpAndSettle();
      final card = find.byType(GameCard);
      final origin = tester.getCenter(card);
      await tester.drag(card, const Offset(180, 0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.getCenter(card), origin);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      await tester.tap(find.byTooltip('Quero jogar'));
      await tester.drag(find.byType(GameCard), const Offset(-180, 0));
      await tester.pump();

      expect(find.text('Portal 2'), findsOneWidget);
      expect(find.text('Hades'), findsNothing);
      final sent = api.requests.where((request) => request.method == 'POST').single;
      expect(jsonDecode(sent.body), {'gameId': screenTestGameId, 'type': 'LIKE'});
      pendingRating.complete(http.Response('', 204));
      await tester.pumpAndSettle();

      expect(find.text('Hades'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(api.requests.where((request) => request.method == 'POST'), hasLength(1));
    });
  });

  for (final (button, type) in [
    ('Gostei', 'LIKE'),
    ('Não gostei', 'DISLIKE'),
    ('Quero jogar', 'FAVORITE'),
  ]) {
    testWidgets('botão $button continua enviando $type', (tester) async {
      final api = withRatings((_) => http.Response('', 204));
      await api.run(() async {
        await tester.pumpWidget(const MaterialApp(home: SwipeScreen()));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip(button));
        await tester.pumpAndSettle();

        final sent = api.requests.where((request) => request.method == 'POST').single;
        expect(jsonDecode(sent.body), {'gameId': screenTestGameId, 'type': type});
        expect(find.text('Hades'), findsOneWidget);
      });
    });
  }

  testWidgets('detalhes continuam acessíveis sem avaliar o jogo', (tester) async {
    final api = withRatings((_) => fail('Detalhes não devem avaliar.'));
    await api.run(() async {
      await tester.pumpWidget(const MaterialApp(home: SwipeScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Abrir detalhes do jogo'));
      await tester.pumpAndSettle();

      expect(find.byType(BottomSheet), findsOneWidget);
      await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -150));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Fechar detalhes'));
      await tester.pumpAndSettle();

      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('Portal 2'), findsOneWidget);
      expect(api.requests.where((request) => request.method == 'POST'), isEmpty);
    });
  });

  testWidgets('falha mantém o mesmo card e permite tentar de novo pelo botão', (tester) async {
    var attempts = 0;
    final api = withRatings((_) {
      return ++attempts == 1 ? jsonScreenResponse({}, status: 503) : http.Response('', 204);
    });

    await api.run(() async {
      await tester.pumpWidget(const MaterialApp(home: SwipeScreen()));
      await tester.pumpAndSettle();
      final card = find.byType(GameCard);
      final origin = tester.getCenter(card);
      await tester.drag(card, const Offset(-180, 0));
      await tester.pumpAndSettle();

      expect(find.text('Não foi possível registrar a avaliação.'), findsOneWidget);
      expect(find.text('Portal 2'), findsOneWidget);
      expect(tester.getCenter(card), origin);
      await tester.tap(find.byTooltip('Não gostei'));
      await tester.pumpAndSettle();

      expect(find.text('Hades'), findsOneWidget);
      final ratingRequests = api.requests.where((request) => request.method == 'POST');
      expect(
        ratingRequests.map((request) => jsonDecode(request.body)),
        List.filled(2, {'gameId': screenTestGameId, 'type': 'DISLIKE'}),
      );
    });
  });

  testWidgets('mostra erro de catálogo e recupera após tentar novamente', (
    tester,
  ) async {
    final retryResponse = Completer<http.Response>();
    var catalogRequests = 0;
    final api = ScreenTestApi((request) async {
      if (request.url.path == '/games') {
        if (++catalogRequests == 1) throw http.ClientException('Offline');
        return retryResponse.future;
      }
      expect(request.url.path, '/ratings/user/$screenTestUserId');
      return jsonScreenResponse([]);
    });

    await api.run(() async {
      await tester.pumpWidget(const MaterialApp(home: SwipeScreen()));
      await tester.pumpAndSettle();

      expect(find.text(loadError), findsOneWidget);
      expect(find.text(completedMessage), findsNothing);

      await tester.tap(find.text('Tentar novamente'));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text(loadError), findsNothing);

      retryResponse.complete(jsonScreenResponse([game]));
      await tester.pumpAndSettle();

      expect(find.text('Portal 2'), findsOneWidget);
      expect(find.text('Tentar novamente'), findsNothing);
      expect(catalogRequests, 2);
    });
  });

  testWidgets('preserva conclusão e modo de reinício ao repetir após erro', (
    tester,
  ) async {
    var catalogRequests = 0;
    var ratingsRequests = 0;
    final api = ScreenTestApi((request) {
      if (request.url.path == '/games') {
        if (++catalogRequests == 2) return jsonScreenResponse({}, status: 503);
        return jsonScreenResponse([game]);
      }
      expect(request.url.path, '/ratings/user/$screenTestUserId');
      ratingsRequests++;
      return jsonScreenResponse([
        {'gameId': screenTestGameId, 'type': 'LIKE'},
      ]);
    });

    await api.run(() async {
      await tester.pumpWidget(const MaterialApp(home: SwipeScreen()));
      await tester.pumpAndSettle();

      expect(find.text(completedMessage), findsOneWidget);
      expect(find.text(loadError), findsNothing);

      await tester.tap(find.text('Reiniciar avaliação'));
      await tester.pumpAndSettle();
      expect(find.text(loadError), findsOneWidget);
      expect(find.text(completedMessage), findsNothing);

      await tester.tap(find.text('Tentar novamente'));
      await tester.pumpAndSettle();
      expect(find.text('Portal 2'), findsOneWidget);
      expect(ratingsRequests, 1);
    });
  });
}
