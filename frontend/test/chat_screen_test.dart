import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_match/features/chat/screens/chat_screen.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets('shows incoming messages and sends plain text', (tester) async {
    final requests = <http.Request>[];
    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: ChatScreen(friendId: 78, friendName: 'Amigo')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Olá'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Tudo bem?');
      await tester.tap(find.text('Enviar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Tudo bem?'), findsOneWidget);
    }, () => MockClient((request) async {
      requests.add(request);
      if (request.method == 'POST') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(jsonEncode({'id': 2, 'senderId': 12, 'text': body['text'], 'sentAt': '2026-12-01T12:01:00Z'}), 201);
      }
      return http.Response(jsonEncode({'messages': [{'id': 1, 'senderId': 78, 'text': 'Olá', 'sentAt': '2026-12-01T12:00:00Z'}], 'nextBeforeId': null}), 200);
    }));
    expect(requests.any((r) => r.method == 'POST'), isTrue);
  });

  testWidgets('retry after a transient send failure reuses its client id', (tester) async {
    final ids = <String>[];
    var posts = 0;
    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: ChatScreen(friendId: 78, friendName: 'Amigo')));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.enterText(find.byType(TextField), 'Repetir');
      await tester.tap(find.text('Enviar'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.text('Enviar'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(ids, hasLength(2));
      expect(ids[0], ids[1]);
      expect(find.text('Repetir'), findsOneWidget);
    }, () => MockClient((request) async {
      if (request.method == 'POST') {
        ids.add((jsonDecode(request.body) as Map<String, dynamic>)['clientMessageId'] as String);
        posts++;
        if (posts == 1) return http.Response('{}', 500);
        return http.Response('{"id":3,"senderId":12,"text":"Repetir","sentAt":"2026-12-01T12:00:00Z"}', 201);
      }
      return http.Response('{"messages":[],"nextBeforeId":null}', 200);
    }));
  });
}
