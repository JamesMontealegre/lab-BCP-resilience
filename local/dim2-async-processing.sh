#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/common.sh"

cleanup() {
    log_info "Cleanup: reconnecting all infra and resetting data"
    restore_infra "lab-redis" 2>/dev/null || true
    restore_infra "lab-sqlserver" 2>/dev/null || true
    sql_file "$SCRIPT_DIR/../sql/03-reset-data.sql" || true
}
trap cleanup EXIT

PRODUCER_PORT=18082

echo "============================================"
echo " DIMENSION 2 — PROCESAMIENTO ASINCRONO (LOCAL)"
echo " Fecha: $(date -Iseconds)"
echo "============================================"

# --- Escenario D: Procesamiento normal ---
log_test "Escenario D: Procesamiento normal sin fallos"

curl -s -X POST "http://localhost:${PRODUCER_PORT}/api/produce" \
    -H "Content-Type: application/json" \
    -d '{"action":"SEND","requestId":1001}'

log_info "Mensaje enviado. Esperando procesamiento..."
sleep 30

STATUS=$(sql_query "SELECT status_code FROM lab_order WHERE request_id=1001")

if [[ "$STATUS" == "PROCESADO" ]]; then
    record_result "dim2" "D-normal-processing" "PASS" "status=$STATUS"
    log_test "PASS: requestId=1001 procesado correctamente"
else
    record_result "dim2" "D-normal-processing" "FAIL" "status=$STATUS"
    log_error "FAIL: requestId=1001 status=$STATUS (esperado: PROCESADO)"
fi

# --- Escenario E: Mensaje durante bloqueo Redis ---
log_test "Escenario E: Mensaje durante bloqueo Redis"

block_infra "lab-redis"
sleep 50

curl -s -X POST "http://localhost:${PRODUCER_PORT}/api/produce" \
    -H "Content-Type: application/json" \
    -d '{"action":"SEND","requestId":1002}'

log_info "Mensaje enviado durante bloqueo Redis. Esperando 30s..."
sleep 30

STATUS=$(sql_query "SELECT status_code FROM lab_order WHERE request_id=1002")
log_info "Status durante fallo: $STATUS"
record_result "dim2" "E-redis-block-status" "INFO" "status_during_fault=$STATUS"

restore_infra "lab-redis"
log_info "Redis restaurado. Esperando recuperación..."
sleep 60

STATUS=$(sql_query "SELECT status_code FROM lab_order WHERE request_id=1002")

if [[ "$STATUS" == "PROCESADO" || "$STATUS" == "ERROR" ]]; then
    record_result "dim2" "E-redis-recovery-consistent" "PASS" "final_status=$STATUS"
    log_test "PASS: Estado final consistente ($STATUS)"
else
    record_result "dim2" "E-redis-recovery-consistent" "FAIL" "final_status=$STATUS"
    log_error "FAIL: Estado inconsistente ($STATUS)"
fi

# --- Escenario F: Mensaje durante bloqueo SQL ---
log_test "Escenario F: Mensaje durante bloqueo SQL Server"

block_infra "lab-sqlserver"
sleep 80

curl -s -X POST "http://localhost:${PRODUCER_PORT}/api/produce" \
    -H "Content-Type: application/json" \
    -d '{"action":"SEND","requestId":1003}'

log_info "Mensaje enviado durante bloqueo SQL. Esperando 30s..."
sleep 30

restore_infra "lab-sqlserver"
log_info "SQL Server restaurado. Esperando procesamiento..."
sleep 90

STATUS=$(sql_query "SELECT status_code FROM lab_order WHERE request_id=1003")

if [[ "$STATUS" == "PROCESADO" || "$STATUS" == "ERROR" ]]; then
    record_result "dim2" "F-sql-recovery-consistent" "PASS" "final_status=$STATUS"
    log_test "PASS: Estado final consistente ($STATUS)"
elif [[ "$STATUS" == "EN_PROCESO" ]]; then
    record_result "dim2" "F-sql-recovery-consistent" "INFO" "final_status=$STATUS"
    log_warn "INFO: Status sigue EN_PROCESO — verificar retry de Kafka"
else
    record_result "dim2" "F-sql-recovery-consistent" "FAIL" "final_status=$STATUS"
    log_error "FAIL: Estado inesperado ($STATUS)"
fi

# --- Resumen ---
echo ""
echo "============================================"
echo " RESULTADOS DIMENSION 2 (LOCAL)"
echo "============================================"
column -t -s',' "$RESULTS_DIR/results.csv"
echo ""
echo "Resultados guardados en: $RESULTS_DIR/results.csv"
