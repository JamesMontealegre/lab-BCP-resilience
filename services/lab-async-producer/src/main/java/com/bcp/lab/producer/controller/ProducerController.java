package com.bcp.lab.producer.controller;

import com.bcp.lab.producer.model.LabOrderMessage;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.apache.kafka.common.Metric;
import org.apache.kafka.common.MetricName;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.ResponseEntity;
import org.springframework.kafka.core.KafkaTemplate;
import org.springframework.kafka.support.SendResult;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import java.time.Instant;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.concurrent.CompletableFuture;

@Slf4j
@RestController
@RequestMapping("/api/produce")
@RequiredArgsConstructor
public class ProducerController {

    private final KafkaTemplate<String, LabOrderMessage> kafkaTemplate;

    @Value("${app.kafka.topic}")
    private String topic;

    @PostMapping
    public ResponseEntity<Map<String, Object>> sendMessage(@RequestBody LabOrderMessage message) {
        log.info("Sending message to topic [{}]: action={}, requestId={}", topic, message.action(), message.requestId());

        Map<String, Object> response = new LinkedHashMap<>();
        try {
            CompletableFuture<SendResult<String, LabOrderMessage>> future =
                    kafkaTemplate.send(topic, String.valueOf(message.requestId()), message);

            SendResult<String, LabOrderMessage> result = future.join();

            response.put("status", "sent");
            response.put("topic", result.getRecordMetadata().topic());
            response.put("partition", result.getRecordMetadata().partition());
            response.put("offset", result.getRecordMetadata().offset());
            response.put("timestamp", Instant.now().toString());
            response.put("message", message);

            log.info("Message sent successfully: topic={}, partition={}, offset={}",
                    result.getRecordMetadata().topic(),
                    result.getRecordMetadata().partition(),
                    result.getRecordMetadata().offset());

            return ResponseEntity.ok(response);
        } catch (Exception e) {
            log.error("Failed to send message: {}", e.getMessage(), e);
            response.put("status", "error");
            response.put("error", e.getMessage());
            response.put("timestamp", Instant.now().toString());
            return ResponseEntity.internalServerError().body(response);
        }
    }

    @PostMapping("/batch")
    public ResponseEntity<Map<String, Object>> sendBatch(@RequestBody List<LabOrderMessage> messages) {
        log.info("Sending batch of {} messages to topic [{}]", messages.size(), topic);

        List<Map<String, Object>> results = new ArrayList<>();
        int successCount = 0;
        int errorCount = 0;

        for (LabOrderMessage message : messages) {
            Map<String, Object> result = new LinkedHashMap<>();
            try {
                CompletableFuture<SendResult<String, LabOrderMessage>> future =
                        kafkaTemplate.send(topic, String.valueOf(message.requestId()), message);

                SendResult<String, LabOrderMessage> sendResult = future.join();

                result.put("status", "sent");
                result.put("partition", sendResult.getRecordMetadata().partition());
                result.put("offset", sendResult.getRecordMetadata().offset());
                result.put("message", message);
                successCount++;
            } catch (Exception e) {
                log.error("Failed to send message with requestId={}: {}", message.requestId(), e.getMessage());
                result.put("status", "error");
                result.put("error", e.getMessage());
                result.put("message", message);
                errorCount++;
            }
            results.add(result);
        }

        Map<String, Object> response = new LinkedHashMap<>();
        response.put("topic", topic);
        response.put("totalMessages", messages.size());
        response.put("successCount", successCount);
        response.put("errorCount", errorCount);
        response.put("timestamp", Instant.now().toString());
        response.put("results", results);

        log.info("Batch send complete: total={}, success={}, errors={}", messages.size(), successCount, errorCount);

        return ResponseEntity.ok(response);
    }

    @GetMapping("/status")
    public ResponseEntity<Map<String, Object>> getStatus() {
        Map<String, Object> response = new LinkedHashMap<>();
        try {
            Map<MetricName, ? extends Metric> metrics = kafkaTemplate.metrics();
            boolean connected = metrics != null && !metrics.isEmpty();

            response.put("status", connected ? "connected" : "disconnected");
            response.put("topic", topic);
            response.put("metricsAvailable", metrics != null ? metrics.size() : 0);
            response.put("timestamp", Instant.now().toString());

            return ResponseEntity.ok(response);
        } catch (Exception e) {
            log.error("Failed to retrieve producer status: {}", e.getMessage());
            response.put("status", "disconnected");
            response.put("topic", topic);
            response.put("error", e.getMessage());
            response.put("timestamp", Instant.now().toString());
            return ResponseEntity.ok(response);
        }
    }
}
