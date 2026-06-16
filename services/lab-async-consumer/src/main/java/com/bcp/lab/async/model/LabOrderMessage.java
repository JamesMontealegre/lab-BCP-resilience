package com.bcp.lab.async.model;

/**
 * Kafka message consumed from the lab-account-order-approval topic.
 * Replicates the pattern of EventAccountOpeningMessage used by
 * app-ntlc-account-order-v1.
 *
 * @param action    the action to perform: "SEND" or "CANCEL"
 * @param requestId the primary key referencing a lab_order row in SQL Server
 */
public record LabOrderMessage(
        String action,
        Integer requestId
) {
}
