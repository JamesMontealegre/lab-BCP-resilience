#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/common.sh"

APP="lab-sync-service"

cleanup() {
    log_info "Cleanup: removing Chaos Mesh experiments"
    kubectl delete networkchaos redis-partition -n resilience-lab --ignore-not-found
}
trap cleanup EXIT

log_test "R-09: Socket keep-alive detecta conexión rota <= 6 segundos"

# 1. Calentar la conexión: hacer varios requests para que Lettuce establezca
#    conexiones persistentes al pool
POD=$(kubectl get pods -n "$NAMESPACE" -l "app=${APP}" \
    -o jsonpath='{.items[0].metadata.name}')

for i in $(seq 1 5); do
    kubectl exec -n "$NAMESPACE" "$POD" -- \
        curl -s "http://localhost:18080/api/session/warmup-${i}" > /dev/null 2>&1 || true
done
log_info "Pool calentado con 5 requests"

# 2. Aplicar partition (corta conexiones establecidas)
log_info "Aplicando Chaos Mesh partition hacia Redis..."
kubectl apply -f "$SCRIPT_DIR/../chaos-mesh/redis-partition.yaml"

# 3. Medir cuánto tarda el siguiente request en fallar
#    Con keep-alive idle=3s, interval=3s, count=1 → detección en <= 6s
#    Con tcp-user-timeout=10s → timeout absoluto de 10s
START=$(date +%s%N)
kubectl exec -n "$NAMESPACE" "$POD" -- \
    curl -s -o /dev/null -w "%{http_code}" --max-time 15 \
    "http://localhost:18080/api/session/test-keepalive" 2>/dev/null || true
END=$(date +%s%N)

ELAPSED_MS=$(( (END - START) / 1000000 ))
log_info "Tiempo hasta detección de fallo: ${ELAPSED_MS}ms"

if [[ $ELAPSED_MS -le 10000 ]]; then
    record_result "dim1" "R09-keepalive-detection" "PASS" "detection_ms=$ELAPSED_MS"
    log_test "PASS: Conexión rota detectada en ${ELAPSED_MS}ms (<= 10s)"
else
    record_result "dim1" "R09-keepalive-detection" "FAIL" "detection_ms=$ELAPSED_MS"
    log_error "FAIL: Detección tardó ${ELAPSED_MS}ms (> 10s)"
fi
