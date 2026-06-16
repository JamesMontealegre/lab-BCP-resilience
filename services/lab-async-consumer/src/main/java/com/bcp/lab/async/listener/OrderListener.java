package com.bcp.lab.async.listener;

import com.bcp.lab.async.model.LabOrder;
import com.bcp.lab.async.model.LabOrderMessage;
import com.bcp.lab.async.repository.LabOrderRepository;
import com.bcp.lab.async.service.StubClient;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.kafka.annotation.KafkaListener;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

import java.util.HashMap;
import java.util.Map;
import java.util.Optional;

/**
 * Kafka consumer that listens on the "lab-account-order-approval" topic.
 * <p>
 * Replicates the processing pattern of app-ntlc-account-order-v1:
 * <ol>
 *   <li>Find the order in SQL Server by requestId + "EN_PROCESO"</li>
 *   <li>Read the JWT token from Redis</li>
 *   <li>Call stub service to validate person</li>
 *   <li>Call stub service to create account</li>
 *   <li>In a finally block, update the status to "PROCESADO" or "ERROR"</li>
 * </ol>
 * <p>
 * The finally block guarantees that the order status is always updated,
 * mirroring the doFinally pattern in the original reactive implementation.
 */
@Component
public class OrderListener {

    private static final Logger log = LoggerFactory.getLogger(OrderListener.class);

    private static final String STATUS_EN_PROCESO = "EN_PROCESO";
    private static final String STATUS_PROCESADO = "PROCESADO";
    private static final String STATUS_ERROR = "ERROR";

    private final LabOrderRepository orderRepository;
    private final StringRedisTemplate redisTemplate;
    private final StubClient stubClient;

    public OrderListener(LabOrderRepository orderRepository,
                         StringRedisTemplate redisTemplate,
                         StubClient stubClient) {
        this.orderRepository = orderRepository;
        this.redisTemplate = redisTemplate;
        this.stubClient = stubClient;
    }

    @KafkaListener(
            topics = "lab-account-order-approval",
            groupId = "lab-account-order-group",
            containerFactory = "kafkaListenerContainerFactory"
    )
    @Transactional
    public void onMessage(LabOrderMessage message) {
        log.info("Received message: action={}, requestId={}", message.action(), message.requestId());

        if (!"SEND".equals(message.action())) {
            log.info("Ignoring message with action={} for requestId={}", message.action(), message.requestId());
            return;
        }

        String finalStatus = STATUS_ERROR;

        try {
            // Step 1: Find the order in SQL Server with status EN_PROCESO
            Optional<LabOrder> orderOpt = orderRepository.findByRequestIdAndStatusCode(
                    message.requestId(), STATUS_EN_PROCESO);

            if (orderOpt.isEmpty()) {
                log.warn("No order found with requestId={} and status={}",
                        message.requestId(), STATUS_EN_PROCESO);
                return;
            }

            LabOrder order = orderOpt.get();
            log.info("Found order: id={}, personId={}, personType={}",
                    order.getId(), order.getPersonId(), order.getPersonType());

            // Step 2: Read JWT token from Redis (simulates JWT cache lookup)
            String jwtKey = "jwt:" + order.getPersonId();
            String jwtToken = redisTemplate.opsForValue().get(jwtKey);
            log.info("Redis lookup for key={}: {}", jwtKey,
                    jwtToken != null ? "token found" : "token not found (proceeding anyway)");

            // Step 3: Validate person via stub service
            Map<String, Object> personResponse = stubClient.validatePerson(order.getPersonId());
            log.info("Person validation response: {}", personResponse);

            // Step 4: Create account via stub service
            Map<String, Object> accountRequest = new HashMap<>();
            accountRequest.put("requestId", message.requestId());
            accountRequest.put("personId", order.getPersonId());
            accountRequest.put("personType", order.getPersonType());
            if (jwtToken != null) {
                accountRequest.put("token", jwtToken);
            }

            Map<String, Object> accountResponse = stubClient.createAccount(accountRequest);
            log.info("Account creation response: {}", accountResponse);

            // If we reach here, processing was successful
            finalStatus = STATUS_PROCESADO;
            log.info("Successfully processed requestId={}", message.requestId());

        } catch (Exception ex) {
            finalStatus = STATUS_ERROR;
            log.error("Error processing requestId={}: {}", message.requestId(), ex.getMessage(), ex);
        } finally {
            // doFinally: always update the order status regardless of outcome
            try {
                orderRepository.updateStatusCode(message.requestId(), finalStatus);
                log.info("Updated requestId={} to status={}", message.requestId(), finalStatus);
            } catch (Exception updateEx) {
                log.error("Failed to update status for requestId={} to {}: {}",
                        message.requestId(), finalStatus, updateEx.getMessage(), updateEx);
            }
        }
    }
}
