package com.gamematch.backend.controller;

import com.gamematch.backend.dto.ChatConversationResponse;
import com.gamematch.backend.dto.ChatMessagePageResponse;
import com.gamematch.backend.dto.ChatMessageRequest;
import com.gamematch.backend.dto.ChatMessageResponse;
import com.gamematch.backend.service.ChatService;
import com.gamematch.backend.service.CurrentUserService;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

import java.util.List;

@RestController
@RequestMapping("/chat")
public class ChatController {
    private final ChatService chat;
    private final CurrentUserService currentUser;

    public ChatController(ChatService chat, CurrentUserService currentUser) {
        this.chat = chat;
        this.currentUser = currentUser;
    }

    @PostMapping("/with/{friendId}/messages")
    public ResponseEntity<ChatMessageResponse> send(@PathVariable Long friendId, @RequestBody ChatMessageRequest request) {
        ChatService.ChatSendResult result = chat.send(currentUser.requireUserId(), friendId, request);
        return ResponseEntity.status(result.created() ? HttpStatus.CREATED : HttpStatus.OK).body(result.message());
    }

    @GetMapping("/with/{friendId}/messages")
    public ChatMessagePageResponse history(@PathVariable Long friendId, @RequestParam(required = false) Long beforeId) {
        return chat.history(currentUser.requireUserId(), friendId, beforeId);
    }

    @GetMapping("/conversations")
    public List<ChatConversationResponse> conversations() { return chat.conversations(currentUser.requireUserId()); }
}
