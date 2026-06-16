#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/common.sh"

APP_SYNC="lab-sync-service"
APP_ASYNC="lab-async-consumer"
NP_DIR="$SCRIPT_DIR/../network-policies"

# Cleanup automático al salir
cleanup() {
    log_info "Cleanup: removing all test NetworkPolicies"
    remove_network_policy "block-redis"
    remove_network_policy "block-sqlserver"
    remove_network_policy "block-kafka"
}
trap cleanup EXIT

echo "============================================"
echo " DIMENSION 1 — HEALTH PROBES"
echo " Fecha: $(date -Iseconds)"
echo "============================================"

# --- Escenario A: Estado base ---
log_test "Escenario A: Estado base — todos los probes UP"

wait_for_health "$APP_SYNC"  "liveness"  "UP" 30
wait_for_health "$APP_SYNC"  "readiness" "UP" 30
wait_for_health "$APP_ASYNC" "liveness"  "UP" 30
wait_for_health "$APP_ASYNC" "readiness" "UP" 30

record_result "dim1" "A-sync-liveness"  "PASS"
record_result "dim1" "A-sync-readiness" "PASS"
record_result "dim1" "A-async-liveness"  "PASS"
record_result "dim1" "A-async-readiness" "PASS"
log_test "Escenario A: COMPLETADO"

# --- Escenario B: Bloqueo Redis ---
log_test "Escenario B: Bloqueo Redis — readiness DOWN, liveness UP, sin restart"

apply_network_policy "$NP_DIR/block-redis.yaml"

# lab-sync-service
log_info "Esperando 50s para que readiness detecte fallo Redis..."
sleep 50

wait_for_health "$APP_SYNC" "readiness" "DOWN" 30 && \
    record_result "dim1" "B-sync-readiness-down" "PASS" || \
    record_result "dim1" "B-sync-readiness-down" "FAIL"

wait_for_health "$APP_SYNC" "liveness" "UP" 10 && \
    record_result "dim1" "B-sync-liveness-up" "PASS" || \
    record_result "dim1" "B-sync-liveness-up" "FAIL"

assert_no_restart "$APP_SYNC" 30 && \
    record_result "dim1" "B-sync-no-restart" "PASS" || \
    record_result "dim1" "B-sync-no-restart" "FAIL"

# lab-async-consumer (también tiene Redis en readiness)
wait_for_health "$APP_ASYNC" "readiness" "DOWN" 30 && \
    record_result "dim1" "B-async-readiness-down" "PASS" || \
    record_result "dim1" "B-async-readiness-down" "FAIL"

wait_for_health "$APP_ASYNC" "liveness" "UP" 10 && \
    record_result "dim1" "B-async-liveness-up" "PASS" || \
    record_result "dim1" "B-async-liveness-up" "FAIL"

# Recuperación: remover NetworkPolicy → readiness debe volver a UP
remove_network_policy "block-redis"
log_info "NetworkPolicy removida. Esperando recuperación automática..."

wait_for_health "$APP_SYNC"  "readiness" "UP" 60 && \
    record_result "dim1" "B-sync-recovery" "PASS" || \
    record_result "dim1" "B-sync-recovery" "FAIL"

wait_for_health "$APP_ASYNC" "readiness" "UP" 60 && \
    record_result "dim1" "B-async-recovery" "PASS" || \
    record_result "dim1" "B-async-recovery" "FAIL"

log_test "Escenario B: COMPLETADO"

# --- Escenario C: Bloqueo SQL Server (solo async-consumer) ---
log_test "Escenario C: Bloqueo SQL Server — readiness DOWN, liveness UP"

apply_network_policy "$NP_DIR/block-sqlserver.yaml"

log_info "Esperando 80s para que readiness detecte fallo SQL Server..."
sleep 80

wait_for_health "$APP_ASYNC" "readiness" "DOWN" 30 && \
    record_result "dim1" "C-async-readiness-down" "PASS" || \
    record_result "dim1" "C-async-readiness-down" "FAIL"

wait_for_health "$APP_ASYNC" "liveness" "UP" 10 && \
    record_result "dim1" "C-async-liveness-up" "PASS" || \
    record_result "dim1" "C-async-liveness-up" "FAIL"

assert_no_restart "$APP_ASYNC" 30 && \
    record_result "dim1" "C-async-no-restart" "PASS" || \
    record_result "dim1" "C-async-no-restart" "FAIL"

# Recuperación
remove_network_policy "block-sqlserver"
log_info "NetworkPolicy removida. Esperando recuperación automática..."

wait_for_health "$APP_ASYNC" "readiness" "UP" 90 && \
    record_result "dim1" "C-async-recovery" "PASS" || \
    record_result "dim1" "C-async-recovery" "FAIL"

log_test "Escenario C: COMPLETADO"

# --- Resumen ---
echo ""
echo "============================================"
echo " RESULTADOS DIMENSION 1"
echo "============================================"
column -t -s',' "$RESULTS_DIR/results.csv"
echo ""
echo "Resultados guardados en: $RESULTS_DIR/results.csv"
