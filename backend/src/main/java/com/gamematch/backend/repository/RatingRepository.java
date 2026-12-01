package com.gamematch.backend.repository;

import com.gamematch.backend.dto.RatedGameResponse;
import com.gamematch.backend.model.Rating;
import com.gamematch.backend.model.RatingType;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.util.List;

public interface RatingRepository extends JpaRepository<Rating, Long> {

    List<Rating> findByUserId(Long userId);

    @Query("""
            select new com.gamematch.backend.dto.RatedGameResponse(
                game.id, game.title, game.imageUrl, rating.type
            )
            from Rating rating
            join Game game on game.id = rating.gameId
            where rating.userId = :userId
              and rating.id = (
                  select max(latest.id)
                  from Rating latest
                  where latest.userId = :userId and latest.gameId = rating.gameId
                    and latest.type is not null
              )
            order by rating.id desc
            """)
    List<RatedGameResponse> findRatedGamesByUserId(@Param("userId") Long userId);

    List<Rating> findAllByUserIdAndGameId(Long userId, Long gameId);

    List<Rating> findByUserIdAndTypeIn(
            Long userId,
            List<RatingType> types
    );

    List<Rating> findByUserIdAndGameIdAndTypeIn(
            Long userId,
            Long gameId,
            List<RatingType> types
    );
}
