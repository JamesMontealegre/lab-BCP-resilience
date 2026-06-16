#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/common.sh"

APP_ASYNC="lab-async-consumer"
APP_PRODUCER="lab-async-producer"
NP_DIR="$SCRIPT_DIR/../network-policies"
SQL_DIR="$SCRIPT_DIR/../../sql"

cleanup() {
    log_info "Cleanup: removing NetworkPolicies and resetting data"
    remove_network_policy "block-redis"
    remove_network_policy "block-sqlserver"
    # Reset SQL data al estado inicial via pod utilitario
    sql_file "/scripts/03-reset-data.sql" || true
}
trap cleanup EXIT

PRODUCER_URL="http://lab-async-producer.${NAMESPACE}.svc.cluster.local:18080"

echo "============================================"
echo " DIMENSION 2 — PROCESAMIENTO ASINCRONO"
echo " Fecha: $(date -Iseconds)"
echo "============================================"

# --- Escenario D: Procesamiento normal (baseline) ---
log_test "Escenario D: Procesamiento normal sin fallos"

# Enviar mensaje con requestId=1001 (status EN_PROCESO en SQL)
kubectl exec -n "$NAMESPACE" deploy/"$APP_PRODUCER" -- \
    curl -s -X POST "$PRODUCER_URL/api/produce" \
    -H "Content-Type: application/json" \
    -d '{"action":"SEND","requestId":1001}'

log_info "Mensaje enviado. Esperando procesamiento..."
sleep 30

# Verificar que el statusCode cambió a PROCESADO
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

apply_network_policy "$NP_DIR/block-redis.yaml"
sleep 50  # Esperar a que readiness detecte el fallo

# Enviar mensaje con requestId=1002
kubectl exec -n "$NAMESPACE" deploy/"$APP_PRODUCER" -- \
    curl -s -X POST "$PRODUCER_URL/api/produce" \
    -H "Content-Type: application/json" \
    -d '{"action":"SEND","requestId":1002}'

log_info "Mensaje enviado durante bloqueo Redis. Esperando 30s..."
sleep 30

# Verificar que el statusCode NO cambió (el mensaje queda pendiente o en error)
STATUS=$(sql_query "SELECT status_code FROM lab_order WHERE request_id=1002")

log_info "Status durante fallo: $STATUS"
record_result "dim2" "E-redis-block-status" "INFO" "status_during_fault=$STATUS"

# Restaurar Redis
remove_network_policy "block-redis"
log_info "Redis restaurado. Esperando recuperación y procesamiento..."
sleep 60

# Verificar consistencia final
STATUS=$(sql_query "SELECT status_code FROM lab_order WHERE request_id=1002")

if [[ "$STATUS" == "PROCESADO" || "$STATUS" == "ERROR" ]]; then
    record_result "dim2" "E-redis-recovery-consistent" "PASS" "final_status=$STATUS"
    log_test "PASS: Estado final consistente ($STATUS)"
else
    record_result "dim2" "E-redis-recovery-consistent" "FAIL" "final_status=$STATUS"
    log_error "FAIL: Estado inconsistente ($STATUS)"
fi

# --- Escenario F: Mensaje durante bloqueo SQL Server ---
log_test "Escenario F: Mensaje durante bloqueo SQL Server"

# Comportamiento esperado:
# Cuando SQL Server está bloqueado, el consumer NO puede ejecutar el paso 1
# (findUsersByIdSendTray) porque Hikari agota el connection-timeout (5000ms).
# Kafka reintentará según la configuración de retry.
#
# Criterio de éxito:
#   - status in {PROCESADO, ERROR} -> flujo completado (pass)
#   - status == EN_PROCESO -> verificar si quedó en DLT o si se perdió

apply_network_policy "$NP_DIR/block-sqlserver.yaml"
sleep 80

kubectl exec -n "$NAMESPACE" deploy/"$APP_PRODUCER" -- \
    curl -s -X POST "$PRODUCER_URL/api/produce" \
    -H "Content-Type: application/json" \
    -d '{"action":"SEND","requestId":1003}'

log_info "Mensaje enviado durante bloqueo SQL. Esperando 30s..."
sleep 30

# Restaurar SQL Server
remove_network_policy "block-sqlserver"
log_info "SQL Server restaurado. Esperando procesamiento (retry de Kafka)..."
sleep 90

STATUS=$(sql_query "SELECT status_code FROM lab_order WHERE request_id=1003")

if [[ "$STATUS" == "PROCESADO" || "$STATUS" == "ERROR" ]]; then
    record_result "dim2" "F-sql-recovery-consistent" "PASS" "final_status=$STATUS"
    log_test "PASS: Estado final consistente ($STATUS)"
elif [[ "$STATUS" == "EN_PROCESO" ]]; then
    record_result "dim2" "F-sql-recovery-consistent" "INFO" "final_status=$STATUS"
    log_warn "INFO: Status sigue EN_PROCESO — verificar si Kafka reintentó o mensaje fue a DLT"
else
    record_result "dim2" "F-sql-recovery-consistent" "FAIL" "final_status=$STATUS"
    log_error "FAIL: Estado inesperado ($STATUS)"
fi

# --- Resumen ---
echo ""
echo "============================================"
echo " RESULTADOS DIMENSION 2"
echo "============================================"
column -t -s',' "$RESULTS_DIR/results.csv"
echo ""
echo "Resultados guardados en: $RESULTS_DIR/results.csv"
