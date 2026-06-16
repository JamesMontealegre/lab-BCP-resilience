package com.bcp.lab.producer.model;

public record LabOrderMessage(
        String action,
        Integer requestId
) {
}
