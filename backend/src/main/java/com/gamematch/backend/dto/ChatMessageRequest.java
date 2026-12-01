package com.gamematch.backend.dto;

public record ChatMessageRequest(String clientMessageId, String text) {
    @Override
    public String toString() { return "ChatMessageRequest[redacted]"; }
}
