package com.bcp.lab.sync.service;

import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.stereotype.Service;

import java.time.Duration;
import java.util.Optional;

@Service
@RequiredArgsConstructor
@Slf4j
public class SessionService {

    private static final Duration SESSION_TTL = Duration.ofSeconds(300);

    private final StringRedisTemplate redisTemplate;

    /**
     * Retrieve session data from Redis by its identifier.
     *
     * @param id the session identifier
     * @return an Optional containing the session data, or empty if not found
     */
    public Optional<String> getSession(String id) {
        log.debug("Fetching session from Redis: {}", id);
        String data = redisTemplate.opsForValue().get(buildKey(id));
        return Optional.ofNullable(data);
    }

    /**
     * Store session data in Redis with a fixed TTL of 300 seconds.
     *
     * @param id   the session identifier
     * @param data the session payload (JSON string)
     */
    public void saveSession(String id, String data) {
        log.debug("Saving session to Redis: {} (TTL={}s)", id, SESSION_TTL.getSeconds());
        redisTemplate.opsForValue().set(buildKey(id), data, SESSION_TTL);
    }

    /**
     * Delete a session from Redis.
     *
     * @param id the session identifier
     * @return true if the key existed and was removed, false otherwise
     */
    public boolean deleteSession(String id) {
        log.debug("Deleting session from Redis: {}", id);
        Boolean deleted = redisTemplate.delete(buildKey(id));
        return Boolean.TRUE.equals(deleted);
    }

    private String buildKey(String id) {
        return "session:" + id;
    }
}
