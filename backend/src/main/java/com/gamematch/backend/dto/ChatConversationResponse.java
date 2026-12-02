package com.gamematch.backend.dto;

public record ChatConversationResponse(Long friendId, String friendName, ChatMessageResponse lastMessage) {
    @Override
    public String toString() { return "ChatConversationResponse[friendId=" + friendId + ", friendName=redacted, lastMessage=" + lastMessage + "]"; }
}
