import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_match/features/chat/screens/conversations_screen.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets('shows conversations and offers friends when empty', (tester) async {
    var empty = false;
    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(home: ConversationsScreen(onShowFriends: () async {})));
      await tester.pumpAndSettle();
      expect(find.text('Amigo'), findsOneWidget);
      empty = true;
      await tester.drag(find.byType(RefreshIndicator), const Offset(0, 300));
      await tester.pumpAndSettle();
      expect(find.text('Ver amigos'), findsOneWidget);
    }, () => MockClient((_) async {
      final body = empty ? '[]' : jsonEncode([{'friendId': 78, 'friendName': 'Amigo', 'lastMessage': {'id': 4, 'senderId': 12, 'text': 'Mensagem recente', 'sentAt': '2026-12-01T12:00:00Z'}}]);
      return http.Response(body, 200);
    }));
  });
}
