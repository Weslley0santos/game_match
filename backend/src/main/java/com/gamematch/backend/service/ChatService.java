package com.gamematch.backend.service;

import com.gamematch.backend.dto.ChatConversationResponse;
import com.gamematch.backend.dto.ChatMessagePageResponse;
import com.gamematch.backend.dto.ChatMessageRequest;
import com.gamematch.backend.dto.ChatMessageResponse;
import com.gamematch.backend.model.ChatMessage;
import com.gamematch.backend.model.FriendshipStatus;
import com.gamematch.backend.model.User;
import com.gamematch.backend.repository.ChatMessageRepository;
import com.gamematch.backend.repository.FriendshipRepository;
import com.gamematch.backend.repository.UserRepository;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.web.server.ResponseStatusException;

import java.util.List;
import java.util.UUID;

@Service
public class ChatService {
    private static final int PAGE_SIZE = 50;
    private final ChatMessageRepository messages;
    private final FriendshipRepository friendships;
    private final UserRepository users;

    public ChatService(ChatMessageRepository messages, FriendshipRepository friendships, UserRepository users) {
        this.messages = messages;
        this.friendships = friendships;
        this.users = users;
    }

    public ChatSendResult send(Long senderId, Long friendId, ChatMessageRequest request) {
        User sender = authenticatedUser(senderId);
        User friend = friend(friendId);
        requireAcceptedFriend(sender, friend);
        if (request == null || request.clientMessageId() == null || request.text() == null) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Invalid message");
        }
        UUID key;
        try {
            key = UUID.fromString(request.clientMessageId());
            if (!key.toString().equals(request.clientMessageId())) {
                throw new IllegalArgumentException();
            }
        } catch (IllegalArgumentException exception) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Invalid client message id");
        }
        String text = request.text().strip();
        int length = text.codePointCount(0, text.length());
        if (length < 1 || length > 2000 || text.indexOf('\0') >= 0) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Invalid message text");
        }

        var inserted = messages.insertIfAbsent(senderId, friendId, key, text);
        ChatMessage stored = inserted.orElseGet(() -> messages.findBySenderAndClientId(senderId, key)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.CONFLICT, "Idempotency conflict")));
        if (!stored.recipientId().equals(friendId) || !stored.text().equals(text)) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, "Idempotency conflict");
        }
        return new ChatSendResult(response(stored), inserted.isPresent());
    }

    public ChatMessagePageResponse history(Long userId, Long friendId, Long beforeId) {
        requireAcceptedFriend(authenticatedUser(userId), friend(friendId));
        if (beforeId != null && beforeId <= 0) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Invalid cursor");
        }
        List<ChatMessage> rows = messages.page(userId, friendId, beforeId, PAGE_SIZE + 1);
        boolean hasMore = rows.size() > PAGE_SIZE;
        List<ChatMessage> page = hasMore ? rows.subList(0, PAGE_SIZE) : rows;
        Long next = hasMore ? page.getLast().id() : null;
        return new ChatMessagePageResponse(page.stream().map(ChatService::response).toList(), next);
    }

    public List<ChatConversationResponse> conversations(Long userId) {
        authenticatedUser(userId);
        return messages.conversations(userId).stream().map(row -> new ChatConversationResponse(
                row.friendId(), row.friendName(), response(row.lastMessage()))).toList();
    }

    private User authenticatedUser(Long id) {
        return users.findById(id).orElseThrow(() ->
                new ResponseStatusException(HttpStatus.UNAUTHORIZED, "User not found"));
    }

    private User friend(Long id) {
        return users.findById(id).orElseThrow(() ->
                new ResponseStatusException(HttpStatus.FORBIDDEN, "Accepted friendship required"));
    }

    private void requireAcceptedFriend(User user, User friend) {
        if (user.getId().equals(friend.getId())
                || friendships.countBetweenUsersAndStatus(user, friend, FriendshipStatus.ACCEPTED) == 0) {
            throw new ResponseStatusException(HttpStatus.FORBIDDEN, "Accepted friendship required");
        }
    }
    private static ChatMessageResponse response(ChatMessage message) {
        return new ChatMessageResponse(message.id(), message.senderId(), message.text(), message.sentAt());
    }

    public record ChatSendResult(ChatMessageResponse message, boolean created) {
        @Override
        public String toString() {
            return "ChatSendResult[created=" + created + ", message=" + message + "]";
        }
    }
}
