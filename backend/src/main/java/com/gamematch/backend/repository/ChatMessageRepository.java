package com.gamematch.backend.repository;

import com.gamematch.backend.model.ChatMessage;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

import java.time.Instant;
import java.util.List;
import java.util.Optional;
import java.util.UUID;

@Repository
public class ChatMessageRepository {
    private final JdbcTemplate jdbc;

    public ChatMessageRepository(JdbcTemplate jdbc) { this.jdbc = jdbc; }

    public Optional<ChatMessage> insertIfAbsent(Long senderId, Long recipientId, UUID clientMessageId, String text) {
        int inserted = jdbc.update("""
                INSERT INTO chat_messages(sender_id, recipient_id, client_message_id, text)
                VALUES (?, ?, ?, ?) ON CONFLICT (sender_id, client_message_id) DO NOTHING
                """, senderId, recipientId, clientMessageId, text);
        return inserted == 1 ? findBySenderAndClientId(senderId, clientMessageId) : Optional.empty();
    }

    public Optional<ChatMessage> findBySenderAndClientId(Long senderId, UUID clientMessageId) {
        return jdbc.query("SELECT * FROM chat_messages WHERE sender_id = ? AND client_message_id = ?",
                (rs, row) -> map(rs.getLong("id"), rs.getLong("sender_id"), rs.getLong("recipient_id"),
                        rs.getObject("client_message_id", UUID.class), rs.getString("text"), rs.getTimestamp("sent_at").toInstant()),
                senderId, clientMessageId).stream().findFirst();
    }

    public List<ChatMessage> page(Long a, Long b, Long beforeId, int limit) {
        String cursor = beforeId == null ? "" : " AND id < ?";
        String sql = "SELECT * FROM chat_messages WHERE ((sender_id = ? AND recipient_id = ?) OR (sender_id = ? AND recipient_id = ?))" + cursor + " ORDER BY id DESC LIMIT ?";
        if (beforeId == null) return jdbc.query(sql, this::mapRow, a, b, b, a, limit);
        return jdbc.query(sql, this::mapRow, a, b, b, a, beforeId, limit);
    }

    public List<ConversationRow> conversations(Long userId) {
        return jdbc.query("""
                SELECT friend_id, friend_name, id, sender_id, text, sent_at FROM (
                  SELECT CASE WHEN m.sender_id = ? THEN m.recipient_id ELSE m.sender_id END AS friend_id,
                         COALESCE(NULLIF(btrim(u.name), ''), u.username) AS friend_name,
                         m.id, m.sender_id, m.text, m.sent_at,
                         ROW_NUMBER() OVER (PARTITION BY CASE WHEN m.sender_id = ? THEN m.recipient_id ELSE m.sender_id END ORDER BY m.sent_at DESC, m.id DESC) AS rn
                  FROM chat_messages m
                  JOIN users u ON u.id = CASE WHEN m.sender_id = ? THEN m.recipient_id ELSE m.sender_id END
                  WHERE (m.sender_id = ? OR m.recipient_id = ?)
                    AND EXISTS (SELECT 1 FROM friendship f WHERE f.status = 'ACCEPTED' AND
                      ((f.user_id = ? AND f.friend_id = u.id) OR (f.friend_id = ? AND f.user_id = u.id)))
                ) latest WHERE rn = 1 ORDER BY sent_at DESC, id DESC
                """, (rs, row) -> new ConversationRow(rs.getLong("friend_id"), rs.getString("friend_name"),
                map(rs.getLong("id"), rs.getLong("sender_id"),
                        rs.getLong("sender_id") == userId ? rs.getLong("friend_id") : userId,
                        null, rs.getString("text"), rs.getTimestamp("sent_at").toInstant())),
                userId, userId, userId, userId, userId, userId, userId);
    }

    private ChatMessage mapRow(java.sql.ResultSet rs, int row) throws java.sql.SQLException {
        return map(rs.getLong("id"), rs.getLong("sender_id"), rs.getLong("recipient_id"),
                rs.getObject("client_message_id", UUID.class), rs.getString("text"), rs.getTimestamp("sent_at").toInstant());
    }

    private ChatMessage map(Long id, Long senderId, Long recipientId, UUID key, String text, Instant sentAt) {
        return new ChatMessage(id, senderId, recipientId, key, text, sentAt);
    }

    public record ConversationRow(Long friendId, String friendName, ChatMessage lastMessage) {
        @Override public String toString() { return "ConversationRow[friendId=" + friendId + ", data=redacted]"; }
    }
}
