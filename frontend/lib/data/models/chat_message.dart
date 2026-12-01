class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.senderId,
    required this.text,
    required this.sentAt,
  });

  final int id;
  final int senderId;
  final String text;
  final DateTime sentAt;

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
        id: (json['id'] as num).toInt(),
        senderId: (json['senderId'] as num).toInt(),
        text: json['text'] as String,
        sentAt: DateTime.parse(json['sentAt'] as String),
      );
}

class ChatPage {
  const ChatPage({required this.messages, this.nextBeforeId});

  final List<ChatMessage> messages;
  final int? nextBeforeId;

  factory ChatPage.fromJson(Map<String, dynamic> json) => ChatPage(
        messages: (json['messages'] as List)
            .map((item) => ChatMessage.fromJson(
                  Map<String, dynamic>.from(item),
                ))
            .toList(),
        nextBeforeId: (json['nextBeforeId'] as num?)?.toInt(),
      );
}

class ChatConversation {
  const ChatConversation({
    required this.friendId,
    required this.friendName,
    required this.lastMessage,
  });

  final int friendId;
  final String friendName;
  final ChatMessage lastMessage;

  factory ChatConversation.fromJson(Map<String, dynamic> json) =>
      ChatConversation(
        friendId: (json['friendId'] as num).toInt(),
        friendName: json['friendName'] as String,
        lastMessage: ChatMessage.fromJson(
          Map<String, dynamic>.from(json['lastMessage'] as Map),
        ),
      );
}
