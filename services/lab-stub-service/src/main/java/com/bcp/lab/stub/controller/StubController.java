package com.bcp.lab.stub.controller;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.time.Instant;
import java.util.LinkedHashMap;
import java.util.Map;

@RestController
@RequestMapping("/api")
public class StubController {

    private static final Logger log = LoggerFactory.getLogger(StubController.class);

    // -------------------------------------------------------------------------
    // GET /api/person/{id}
    // -------------------------------------------------------------------------
    @GetMapping("/person/{id}")
    public ResponseEntity<Map<String, Object>> getPerson(
            @PathVariable String id,
            @RequestParam(required = false) Long delay,
            @RequestParam(required = false) Integer status,
            @RequestParam(required = false) Boolean timeout) {

        log.info("GET /api/person/{} - delay={}, status={}, timeout={}", id, delay, status, timeout);

        ResponseEntity<Map<String, Object>> faultResponse = applyFaultInjection(delay, status, timeout);
        if (faultResponse != null) {
            return faultResponse;
        }

        Map<String, Object> person = new LinkedHashMap<>();
        person.put("personId", id);
        person.put("firstName", "Juan");
        person.put("lastName", "Perez");
        person.put("documentType", "DNI");
        person.put("documentNumber", "12345678");
        person.put("email", "juan.perez@example.com");
        person.put("phone", "+51999888777");
        person.put("status", "ACTIVE");
        person.put("timestamp", Instant.now().toString());

        return ResponseEntity.ok(person);
    }

    // -------------------------------------------------------------------------
    // POST /api/account
    // -------------------------------------------------------------------------
    @PostMapping("/account")
    public ResponseEntity<Map<String, Object>> createAccount(
            @RequestBody(required = false) Map<String, Object> body,
            @RequestParam(required = false) Long delay,
            @RequestParam(required = false) Integer status,
            @RequestParam(required = false) Boolean timeout) {

        log.info("POST /api/account - delay={}, status={}, timeout={}", delay, status, timeout);

        ResponseEntity<Map<String, Object>> faultResponse = applyFaultInjection(delay, status, timeout);
        if (faultResponse != null) {
            return faultResponse;
        }

        Map<String, Object> account = new LinkedHashMap<>();
        account.put("accountId", "ACC-" + System.currentTimeMillis());
        account.put("accountNumber", "191-2345678-0-01");
        account.put("accountType", "SAVINGS");
        account.put("currency", "PEN");
        account.put("balance", 0.00);
        account.put("status", "ACTIVE");
        account.put("createdAt", Instant.now().toString());

        return ResponseEntity.status(HttpStatus.CREATED).body(account);
    }

    // -------------------------------------------------------------------------
    // GET /api/card/{id}
    // -------------------------------------------------------------------------
    @GetMapping("/card/{id}")
    public ResponseEntity<Map<String, Object>> getCard(
            @PathVariable String id,
            @RequestParam(required = false) Long delay,
            @RequestParam(required = false) Integer status,
            @RequestParam(required = false) Boolean timeout) {

        log.info("GET /api/card/{} - delay={}, status={}, timeout={}", id, delay, status, timeout);

        ResponseEntity<Map<String, Object>> faultResponse = applyFaultInjection(delay, status, timeout);
        if (faultResponse != null) {
            return faultResponse;
        }

        Map<String, Object> card = new LinkedHashMap<>();
        card.put("cardId", id);
        card.put("cardNumber", "**** **** **** 4532");
        card.put("cardType", "DEBIT");
        card.put("brand", "VISA");
        card.put("expirationDate", "12/2028");
        card.put("status", "ACTIVE");
        card.put("creditLimit", 15000.00);
        card.put("availableBalance", 12500.00);
        card.put("timestamp", Instant.now().toString());

        return ResponseEntity.ok(card);
    }

    // -------------------------------------------------------------------------
    // POST /api/evaluation
    // -------------------------------------------------------------------------
    @PostMapping("/evaluation")
    public ResponseEntity<Map<String, Object>> evaluate(
            @RequestBody(required = false) Map<String, Object> body,
            @RequestParam(required = false) Long delay,
            @RequestParam(required = false) Integer status,
            @RequestParam(required = false) Boolean timeout) {

        log.info("POST /api/evaluation - delay={}, status={}, timeout={}", delay, status, timeout);

        ResponseEntity<Map<String, Object>> faultResponse = applyFaultInjection(delay, status, timeout);
        if (faultResponse != null) {
            return faultResponse;
        }

        Map<String, Object> evaluation = new LinkedHashMap<>();
        evaluation.put("evaluationId", "EVAL-" + System.currentTimeMillis());
        evaluation.put("result", "APPROVED");
        evaluation.put("score", 850);
        evaluation.put("riskLevel", "LOW");
        evaluation.put("maxAmount", 50000.00);
        evaluation.put("observations", "Customer meets all requirements");
        evaluation.put("evaluatedAt", Instant.now().toString());

        return ResponseEntity.ok(evaluation);
    }

    // -------------------------------------------------------------------------
    // Fault injection logic
    // -------------------------------------------------------------------------
    private ResponseEntity<Map<String, Object>> applyFaultInjection(Long delay, Integer status, Boolean timeout) {

        // Timeout simulation: sleep for 60 seconds
        if (Boolean.TRUE.equals(timeout)) {
            log.warn("Fault injection: simulating timeout (60s sleep)");
            try {
                Thread.sleep(60_000);
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
                log.error("Timeout simulation interrupted");
            }
            // After sleeping, still return a normal-ish response (caller likely already timed out)
            Map<String, Object> body = new LinkedHashMap<>();
            body.put("error", "Simulated timeout completed");
            body.put("timestamp", Instant.now().toString());
            return ResponseEntity.status(HttpStatus.GATEWAY_TIMEOUT).body(body);
        }

        // Delay simulation
        if (delay != null && delay > 0) {
            log.warn("Fault injection: delaying response by {}ms", delay);
            try {
                Thread.sleep(delay);
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
                log.error("Delay simulation interrupted");
            }
        }

        // Custom HTTP status code
        if (status != null) {
            log.warn("Fault injection: returning HTTP status {}", status);
            Map<String, Object> errorBody = new LinkedHashMap<>();
            errorBody.put("error", "Simulated error");
            errorBody.put("statusCode", status);
            errorBody.put("message", "Fault injection: forced HTTP " + status + " response");
            errorBody.put("timestamp", Instant.now().toString());
            return ResponseEntity.status(HttpStatus.valueOf(status)).body(errorBody);
        }

        return null;
    }
}
