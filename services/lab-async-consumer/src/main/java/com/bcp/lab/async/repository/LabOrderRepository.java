package com.bcp.lab.async.repository;

import com.bcp.lab.async.model.LabOrder;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.stereotype.Repository;

import java.util.Optional;

/**
 * Spring Data JPA repository for the lab_order table.
 * Provides lookup by requestId + statusCode and a direct status update query
 * that mirrors the update pattern in app-ntlc-account-order-v1.
 */
@Repository
public interface LabOrderRepository extends JpaRepository<LabOrder, Integer> {

    /**
     * Finds an order by its request ID and current status code.
     * Used to locate orders in "EN_PROCESO" state for processing.
     *
     * @param requestId  the request identifier
     * @param statusCode the current status code to match
     * @return the matching order, if found
     */
    Optional<LabOrder> findByRequestIdAndStatusCode(Integer requestId, String statusCode);

    /**
     * Updates the status code and updated_at timestamp for a given request ID.
     * This is the "doFinally" pattern: regardless of success or failure during
     * processing, the order status is always updated to reflect the outcome.
     *
     * @param requestId  the request identifier
     * @param statusCode the new status code ("PROCESADO" or "ERROR")
     */
    @Modifying
    @Query("UPDATE LabOrder o SET o.statusCode = :statusCode, o.updatedAt = CURRENT_TIMESTAMP WHERE o.requestId = :requestId")
    void updateStatusCode(@Param("requestId") Integer requestId, @Param("statusCode") String statusCode);
}
