package com.gamematch.backend.dto;

import java.util.List;

public record ChatMessagePageResponse(List<ChatMessageResponse> messages, Long nextBeforeId) {
    @Override
    public String toString() { return "ChatMessagePageResponse[count=" + messages.size() + ", nextBeforeId=" + nextBeforeId + "]"; }
}
