package com.gamematch.backend.dto;

import com.gamematch.backend.model.RatingType;

public record RatedGameResponse(Long gameId, String gameTitle, String gameImageUrl, RatingType type) {
}
