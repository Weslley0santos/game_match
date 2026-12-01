import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/config/api_config.dart';
import '../models/chat_message.dart';
import 'api_service_helper.dart';

class ChatService {
  final String baseUrl = '${ApiConfig.baseUrl}/chat';

  Future<ChatPage> getMessages(int friendId, {int? beforeId}) async {
    final uri = Uri.parse('$baseUrl/with/$friendId/messages').replace(
      queryParameters:
          beforeId == null ? null : {'beforeId': beforeId.toString()},
    );
    final response = await ApiServiceHelper.request(
      () => http.get(uri, headers: ApiServiceHelper.authHeaders),
    );
    return ChatPage.fromJson(ApiServiceHelper.decodeMap(response));
  }

  Future<ChatMessage> sendMessage(
    int friendId, {
    required String clientMessageId,
    required String text,
  }) async {
    final response = await ApiServiceHelper.request(
      () => http.post(
        Uri.parse('$baseUrl/with/$friendId/messages'),
        headers: {
          ...ApiServiceHelper.authHeaders,
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'clientMessageId': clientMessageId,
          'text': text,
        }),
      ),
    );
    return ChatMessage.fromJson(ApiServiceHelper.decodeMap(response));
  }

  Future<List<ChatConversation>> getConversations() async {
    final response = await ApiServiceHelper.request(
      () => http.get(
        Uri.parse('$baseUrl/conversations'),
        headers: ApiServiceHelper.authHeaders,
      ),
    );
    return ApiServiceHelper.decodeList(response)
        .map((item) => ChatConversation.fromJson(
              Map<String, dynamic>.from(item),
            ))
        .toList();
  }
}
