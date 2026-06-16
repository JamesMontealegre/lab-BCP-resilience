package com.bcp.lab.async.service;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.core.ParameterizedTypeReference;
import org.springframework.http.MediaType;
import org.springframework.stereotype.Service;
import org.springframework.web.client.RestClient;

import java.util.Map;

/**
 * HTTP client for calling the lab-stub-service.
 * Replicates the pattern of external service calls made by
 * app-ntlc-account-order-v1 (e.g., calls to business-person-command,
 * business-saving-account, etc.).
 * <p>
 * Uses Spring 6 RestClient (introduced in Spring Boot 3.2) for synchronous
 * HTTP calls with a fluent API.
 */
@Service
public class StubClient {

    private static final Logger log = LoggerFactory.getLogger(StubClient.class);

    private final RestClient restClient;

    public StubClient(@Value("${app.stub-service.url}") String stubServiceUrl) {
        this.restClient = RestClient.builder()
                .baseUrl(stubServiceUrl)
                .build();
    }

    /**
     * Validates a person by calling GET /api/person/{id} on the stub service.
     * Simulates the call to business-person-command for person validation.
     *
     * @param personId the person identifier to validate
     * @return the response body as a map of key-value pairs
     */
    public Map<String, Object> validatePerson(String personId) {
        log.info("Calling stub service to validate person: {}", personId);

        return restClient.get()
                .uri("/api/person/{id}", personId)
                .accept(MediaType.APPLICATION_JSON)
                .retrieve()
                .body(new ParameterizedTypeReference<>() {});
    }

    /**
     * Creates an account by calling POST /api/account on the stub service.
     * Simulates the call to business-saving-account for account creation.
     *
     * @param request the account creation request payload
     * @return the response body as a map of key-value pairs
     */
    public Map<String, Object> createAccount(Map<String, Object> request) {
        log.info("Calling stub service to create account for requestId: {}", request.get("requestId"));

        return restClient.post()
                .uri("/api/account")
                .contentType(MediaType.APPLICATION_JSON)
                .body(request)
                .retrieve()
                .body(new ParameterizedTypeReference<>() {});
    }
}
