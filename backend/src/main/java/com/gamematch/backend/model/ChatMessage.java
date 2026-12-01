package com.gamematch.backend.model;

import java.time.Instant;
import java.util.UUID;

public record ChatMessage(Long id, Long senderId, Long recipientId, UUID clientMessageId, String text, Instant sentAt) {
    @Override
    public String toString() { return "ChatMessage[id=" + id + ", senderId=" + senderId + ", recipientId=" + recipientId + ", text=redacted]"; }
}
