package com.gamematch.backend.dto;

import java.time.Instant;

public record ChatMessageResponse(Long id, Long senderId, String text, Instant sentAt) {
    @Override
    public String toString() { return "ChatMessageResponse[id=" + id + ", senderId=" + senderId + ", text=redacted]"; }
}
