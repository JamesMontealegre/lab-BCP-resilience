package com.bcp.lab.sync.controller;

import com.bcp.lab.sync.service.SessionService;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import java.util.Map;

@RestController
@RequestMapping("/api/session")
@RequiredArgsConstructor
@Slf4j
public class SessionController {

    private final SessionService sessionService;

    /**
     * Retrieve a session by its identifier.
     * Returns 200 with the session data or 404 if not found.
     */
    @GetMapping("/{id}")
    public ResponseEntity<Map<String, String>> getSession(@PathVariable String id) {
        log.info("GET /api/session/{}", id);
        return sessionService.getSession(id)
                .map(data -> ResponseEntity.ok(Map.of("id", id, "data", data)))
                .orElseGet(() -> ResponseEntity.status(HttpStatus.NOT_FOUND)
                        .body(Map.of("error", "Session not found", "id", id)));
    }

    /**
     * Create or update a session.
     * Expects a JSON body with "id" and "data" fields.
     * The session is stored in Redis with a TTL of 300 seconds.
     */
    @PostMapping
    public ResponseEntity<Map<String, String>> createSession(@RequestBody Map<String, String> body) {
        String id = body.get("id");
        String data = body.get("data");

        if (id == null || id.isBlank()) {
            return ResponseEntity.badRequest()
                    .body(Map.of("error", "Field 'id' is required"));
        }
        if (data == null) {
            return ResponseEntity.badRequest()
                    .body(Map.of("error", "Field 'data' is required"));
        }

        log.info("POST /api/session  id={}", id);
        sessionService.saveSession(id, data);

        return ResponseEntity.status(HttpStatus.CREATED)
                .body(Map.of("id", id, "status", "created"));
    }

    /**
     * Delete a session by its identifier.
     * Returns 200 if deleted, 404 if the session did not exist.
     */
    @DeleteMapping("/{id}")
    public ResponseEntity<Map<String, String>> deleteSession(@PathVariable String id) {
        log.info("DELETE /api/session/{}", id);
        boolean deleted = sessionService.deleteSession(id);

        if (deleted) {
            return ResponseEntity.ok(Map.of("id", id, "status", "deleted"));
        }
        return ResponseEntity.status(HttpStatus.NOT_FOUND)
                .body(Map.of("error", "Session not found", "id", id));
    }
}
