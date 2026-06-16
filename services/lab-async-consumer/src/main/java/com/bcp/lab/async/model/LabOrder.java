package com.bcp.lab.async.model;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import lombok.AllArgsConstructor;
import lombok.Builder;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

import java.time.LocalDateTime;

/**
 * JPA entity mapped to the lab_order table in SQL Server.
 * Replicates the structure of the detail_template table used by
 * app-ntlc-account-order-v1 in the BCP production environment.
 */
@Entity
@Table(name = "lab_order")
@Getter
@Setter
@NoArgsConstructor
@AllArgsConstructor
@Builder
public class LabOrder {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    @Column(name = "id")
    private Integer id;

    @Column(name = "request_id", nullable = false)
    private Integer requestId;

    @Column(name = "person_id", nullable = false, length = 20)
    private String personId;

    @Column(name = "person_type", nullable = false, length = 10)
    private String personType;

    @Column(name = "status_code", nullable = false, length = 20)
    private String statusCode;

    @Column(name = "created_at")
    private LocalDateTime createdAt;

    @Column(name = "updated_at")
    private LocalDateTime updatedAt;
}
