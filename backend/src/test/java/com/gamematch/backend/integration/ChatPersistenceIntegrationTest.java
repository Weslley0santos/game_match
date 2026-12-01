package com.gamematch.backend.integration;

import com.gamematch.backend.model.Friendship;
import com.gamematch.backend.model.FriendshipStatus;
import com.gamematch.backend.model.User;
import com.gamematch.backend.model.UserRole;
import com.gamematch.backend.repository.FriendshipRepository;
import com.gamematch.backend.repository.UserRepository;
import com.gamematch.backend.service.TokenService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ContextConfiguration;
import org.springframework.test.web.servlet.MockMvc;
import org.junit.jupiter.api.AfterEach;

import java.util.UUID;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.Executors;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest
@AutoConfigureMockMvc
@ContextConfiguration(initializers = PostgresTestDatabaseGuard.class)
class ChatPersistenceIntegrationTest {
    @Autowired MockMvc mvc;
    @Autowired UserRepository users;
    @Autowired FriendshipRepository friendships;
    @Autowired JdbcTemplate jdbc;
    @Autowired TokenService tokens;

    private User a;
    private User b;
    private User c;
    private String tokenA;
    private String tokenB;
    private String tokenC;

    @BeforeEach
    void setup() {
        String suffix = UUID.randomUUID().toString().replace("-", "").substring(0, 16);
        a = users.saveAndFlush(user("Alice", "alice_" + suffix));
        b = users.saveAndFlush(user("Bob", "bob_" + suffix));
        c = users.saveAndFlush(user("Carol", "carol_" + suffix));
        friendships.saveAndFlush(new Friendship(a, b, FriendshipStatus.ACCEPTED));
        friendships.saveAndFlush(new Friendship(a, c, FriendshipStatus.ACCEPTED));
        tokenA = tokens.createToken(a);
        tokenB = tokens.createToken(b);
        tokenC = tokens.createToken(c);
    }

    @AfterEach
    void cleanup() {
        jdbc.update("DELETE FROM chat_messages WHERE sender_id IN (?, ?, ?) OR recipient_id IN (?, ?, ?)",
                a.getId(), b.getId(), c.getId(), a.getId(), b.getId(), c.getId());
        jdbc.update("DELETE FROM friendship WHERE user_id IN (?, ?, ?) OR friend_id IN (?, ?, ?)",
                a.getId(), b.getId(), c.getId(), a.getId(), b.getId(), c.getId());
        jdbc.update("DELETE FROM users WHERE id IN (?, ?, ?)", a.getId(), b.getId(), c.getId());
    }

    @Test
    void persistsIdempotentMessagesAndReadsOnlyTheAuthorizedPair() throws Exception {
        String key = UUID.randomUUID().toString();
        String body = "{\"clientMessageId\":\"" + key + "\",\"text\":\"  hello Bob  \"}";
        String first = mvc.perform(post("/chat/with/{friendId}/messages", b.getId())
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + tokenA)
                        .contentType(MediaType.APPLICATION_JSON).content(body))
                .andExpect(status().isCreated()).andExpect(jsonPath("$.text").value("hello Bob"))
                .andReturn().getResponse().getContentAsString();
        long firstId = ((Number) com.jayway.jsonpath.JsonPath.read(first, "$.id")).longValue();
        mvc.perform(post("/chat/with/{friendId}/messages", b.getId())
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + tokenA)
                        .contentType(MediaType.APPLICATION_JSON).content(body))
                .andExpect(status().isOk()).andExpect(jsonPath("$.id").value(firstId));
        org.assertj.core.api.Assertions.assertThat(jdbc.queryForObject(
                "SELECT count(*) FROM chat_messages WHERE sender_id = ? AND client_message_id = ?",
                Integer.class, a.getId(), UUID.fromString(key))).isEqualTo(1);

        mvc.perform(get("/chat/with/{friendId}/messages", c.getId())
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + tokenA))
                .andExpect(status().isOk()).andExpect(jsonPath("$.messages.length()").value(0));
        mvc.perform(get("/chat/conversations").header(HttpHeaders.AUTHORIZATION, "Bearer " + tokenA))
                .andExpect(status().isOk()).andExpect(jsonPath("$[0].friendId").value(b.getId()))
                .andExpect(jsonPath("$[0].lastMessage.text").value("hello Bob"));
        mvc.perform(get("/chat/conversations").header(HttpHeaders.AUTHORIZATION, "Bearer " + tokenC))
                .andExpect(status().isOk()).andExpect(content().json("[]"));
    }

    @Test
    void conversationPreviewUsesLatestMessageInEitherDirection() throws Exception {
        String body = "{\"clientMessageId\":\"" + UUID.randomUUID() + "\",\"text\":\"incoming synthetic\"}";
        mvc.perform(post("/chat/with/{friendId}/messages", a.getId())
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + tokenB)
                        .contentType(MediaType.APPLICATION_JSON).content(body))
                .andExpect(status().isCreated());
        mvc.perform(get("/chat/with/{friendId}/messages", a.getId())
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + tokenB))
                .andExpect(status().isOk()).andExpect(jsonPath("$.messages[0].senderId").value(b.getId()));
        mvc.perform(get("/chat/conversations").header(HttpHeaders.AUTHORIZATION, "Bearer " + tokenA))
                .andExpect(status().isOk()).andExpect(jsonPath("$[0].lastMessage.senderId").value(b.getId()))
                .andExpect(jsonPath("$[0].lastMessage.text").value("incoming synthetic"));
    }

    @Test
    void rejectsAnonymousNonFriendsInvalidTextAndConflictingIdempotencyKeyWithoutWrites() throws Exception {
        String key = UUID.randomUUID().toString();
        mvc.perform(post("/chat/with/{friendId}/messages", b.getId()).contentType(MediaType.APPLICATION_JSON)
                        .content("{\"clientMessageId\":\"" + key + "\",\"text\":\"valid\"}"))
                .andExpect(status().isUnauthorized());
        jdbc.update("UPDATE friendship SET status = 'PENDING' WHERE user_id = ? AND friend_id = ?", a.getId(), b.getId());
        mvc.perform(post("/chat/with/{friendId}/messages", b.getId())
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + tokenA)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"clientMessageId\":\"" + key + "\",\"text\":\"valid\"}"))
                .andExpect(status().isForbidden());
        jdbc.update("UPDATE friendship SET status = 'ACCEPTED' WHERE user_id = ? AND friend_id = ?", a.getId(), b.getId());
        mvc.perform(post("/chat/with/{friendId}/messages", b.getId())
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + tokenA)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"clientMessageId\":\"" + key + "\",\"text\":\" \"}"))
                .andExpect(status().isBadRequest());
        mvc.perform(post("/chat/with/{friendId}/messages", b.getId())
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + tokenA)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"clientMessageId\":\"" + key + "\",\"text\":\"valid\"}"))
                .andExpect(status().isCreated());
        mvc.perform(post("/chat/with/{friendId}/messages", b.getId())
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + tokenA)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"clientMessageId\":\"" + key + "\",\"text\":\"different\"}"))
                .andExpect(status().isConflict());
        mvc.perform(post("/chat/with/{friendId}/messages", c.getId())
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + tokenA)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"clientMessageId\":\"" + key + "\",\"text\":\"valid\"}"))
                .andExpect(status().isConflict());
        mvc.perform(post("/chat/with/{friendId}/messages", Long.MAX_VALUE)
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + tokenA)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"clientMessageId\":\"" + UUID.randomUUID() + "\",\"text\":\"valid\"}"))
                .andExpect(status().isForbidden());
        mvc.perform(post("/chat/with/{friendId}/messages", b.getId())
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + tokenA)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"clientMessageId\":\"not-a-canonical-uuid\",\"text\":\"valid\"}"))
                .andExpect(status().isBadRequest());
        mvc.perform(post("/chat/with/{friendId}/messages", b.getId())
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + tokenA)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"clientMessageId\":\"" + UUID.randomUUID() + "\",\"text\":\"" + "x".repeat(2001) + "\"}"))
                .andExpect(status().isBadRequest());
        mvc.perform(post("/chat/with/{friendId}/messages", b.getId())
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + tokenA)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"clientMessageId\":\"" + UUID.randomUUID() + "\",\"text\":\"\\u0000\"}"))
                .andExpect(status().isBadRequest());
        mvc.perform(post("/chat/with/{friendId}/messages", b.getId())
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + tokenA)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"clientMessageId\":\"" + UUID.randomUUID() + "\",\"text\":\"" + "x".repeat(2000) + "\"}"))
                .andExpect(status().isCreated());
        org.assertj.core.api.Assertions.assertThat(jdbc.queryForObject(
                "SELECT count(*) FROM chat_messages WHERE sender_id = ?", Integer.class, a.getId())).isEqualTo(2);
    }

    @Test
    void pagesFiftyNewestMessagesAndNeverLeaksAnotherPairsRows() throws Exception {
        jdbc.update("INSERT INTO chat_messages(sender_id, recipient_id, client_message_id, text) VALUES (?, ?, ?, ?)",
                a.getId(), c.getId(), UUID.randomUUID(), "other-pair-only");
        for (int i = 0; i < 51; i++) {
            jdbc.update("INSERT INTO chat_messages(sender_id, recipient_id, client_message_id, text) VALUES (?, ?, ?, ?)",
                    a.getId(), b.getId(), UUID.randomUUID(), "synthetic-" + i);
        }
        // Same sender and third friend proves pair filtering even when the caller has multiple accepted friends.
        jdbc.update("UPDATE users SET name = NULL WHERE id = ?", c.getId());
        String first = mvc.perform(get("/chat/with/{friendId}/messages", b.getId())
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + tokenA))
                .andExpect(status().isOk()).andExpect(jsonPath("$.messages.length()").value(50))
                .andExpect(jsonPath("$.nextBeforeId").isNumber())
                .andExpect(content().string(org.hamcrest.Matchers.not(org.hamcrest.Matchers.containsString("other-pair-only"))))
                .andReturn().getResponse().getContentAsString();
        long cursor = ((Number) com.jayway.jsonpath.JsonPath.read(first, "$.nextBeforeId")).longValue();
        mvc.perform(get("/chat/with/{friendId}/messages", b.getId()).param("beforeId", Long.toString(cursor))
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + tokenA))
                .andExpect(status().isOk()).andExpect(jsonPath("$.messages.length()").value(1))
                .andExpect(jsonPath("$.nextBeforeId").value(org.hamcrest.Matchers.nullValue()));
        mvc.perform(get("/chat/with/{friendId}/messages", a.getId()).param("beforeId", Long.toString(cursor))
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + tokenC))
                .andExpect(status().isOk()).andExpect(jsonPath("$.messages.length()").value(1))
                .andExpect(jsonPath("$.messages[0].text").value("other-pair-only"));
        jdbc.update("UPDATE friendship SET status = 'PENDING' WHERE user_id = ? AND friend_id = ?", a.getId(), b.getId());
        mvc.perform(get("/chat/with/{friendId}/messages", b.getId())
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + tokenA))
                .andExpect(status().isForbidden());
        mvc.perform(get("/chat/conversations").header(HttpHeaders.AUTHORIZATION, "Bearer " + tokenA))
                .andExpect(status().isOk()).andExpect(content().string(org.hamcrest.Matchers.not(org.hamcrest.Matchers.containsString("Bob"))))
                .andExpect(jsonPath("$[0].friendName").value(c.getUsername()));
    }

    @Test
    void simultaneousRetriesCreateOneMessageAndReturnSameId() throws Exception {
        String key = UUID.randomUUID().toString();
        String body = "{\"clientMessageId\":\"" + key + "\",\"text\":\"simultaneous synthetic\"}";
        var gate = new CountDownLatch(1);
        try (var pool = Executors.newFixedThreadPool(2)) {
            var first = pool.submit(() -> {
                gate.await();
                return mvc.perform(post("/chat/with/{friendId}/messages", b.getId())
                                .header(HttpHeaders.AUTHORIZATION, "Bearer " + tokenA)
                                .contentType(MediaType.APPLICATION_JSON).content(body))
                        .andReturn();
            });
            var second = pool.submit(() -> {
                gate.await();
                return mvc.perform(post("/chat/with/{friendId}/messages", b.getId())
                                .header(HttpHeaders.AUTHORIZATION, "Bearer " + tokenA)
                                .contentType(MediaType.APPLICATION_JSON).content(body))
                        .andReturn();
            });
            gate.countDown();
            var r1 = first.get(); var r2 = second.get();
            org.assertj.core.api.Assertions.assertThat(java.util.List.of(r1.getResponse().getStatus(), r2.getResponse().getStatus()))
                    .containsExactlyInAnyOrder(200, 201);
            long id1 = ((Number) com.jayway.jsonpath.JsonPath.read(r1.getResponse().getContentAsString(), "$.id")).longValue();
            long id2 = ((Number) com.jayway.jsonpath.JsonPath.read(r2.getResponse().getContentAsString(), "$.id")).longValue();
            org.assertj.core.api.Assertions.assertThat(id1).isEqualTo(id2);
        }
        org.assertj.core.api.Assertions.assertThat(jdbc.queryForObject(
                "SELECT count(*) FROM chat_messages WHERE sender_id = ? AND client_message_id = ?", Long.class,
                a.getId(), UUID.fromString(key))).isEqualTo(1L);
    }

    private User user(String name, String username) {
        User user = new User(); user.setName(name); user.setUsername(username); user.setPassword("test-only");
        user.setRole(UserRole.USER); return user;
    }
}
