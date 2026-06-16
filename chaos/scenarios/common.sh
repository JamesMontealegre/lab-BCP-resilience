#!/usr/bin/env bash
# Funciones compartidas por todos los scripts de prueba
set -euo pipefail

NAMESPACE="resilience-lab"
RESULTS_DIR="$(dirname "$0")/../../test-results/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$RESULTS_DIR"

# Colores para output
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; NC='\033[0m'

log_info()  { echo -e "${GREEN}[INFO]${NC}  $(date +%H:%M:%S) $*"; }
log_warn()  { echo -e "${YELLOW}[WARN]${NC}  $(date +%H:%M:%S) $*"; }
log_error() { echo -e "${RED}[ERROR]${NC} $(date +%H:%M:%S) $*"; }
log_test()  { echo -e "${GREEN}[TEST]${NC}  $(date +%H:%M:%S) $*"; }

# Espera a que un pod alcance un estado de health probe específico
wait_for_health() {
    local app_label="$1"   # e.g. "lab-sync-service"
    local probe="$2"       # "liveness" | "readiness"
    local expected="$3"    # "UP" | "DOWN"
    local timeout="$4"     # segundos
    local endpoint

    if [[ "$probe" == "liveness" ]]; then
        endpoint="/api/health/liveness"
    else
        endpoint="/api/health/readiness"
    fi

    local pod_name
    pod_name=$(kubectl get pods -n "$NAMESPACE" -l "app=${app_label}" \
        -o jsonpath='{.items[0].metadata.name}')

    local elapsed=0
    while [[ $elapsed -lt $timeout ]]; do
        local status
        status=$(kubectl exec -n "$NAMESPACE" "$pod_name" -- \
            curl -s -o /dev/null -w "%{http_code}" \
            "http://localhost:18080${endpoint}" 2>/dev/null || echo "000")

        if [[ "$expected" == "UP" && "$status" == "200" ]]; then
            log_info "$app_label $probe is UP (HTTP $status)"
            return 0
        elif [[ "$expected" == "DOWN" && "$status" != "200" ]]; then
            log_info "$app_label $probe is DOWN (HTTP $status)"
            return 0
        fi

        sleep 5
        elapsed=$((elapsed + 5))
    done

    log_error "Timeout: $app_label $probe did not reach $expected in ${timeout}s"
    return 1
}

# Verifica que un pod NO se reinicia durante una ventana de tiempo
assert_no_restart() {
    local app_label="$1"
    local window="$2"  # segundos

    local restarts_before
    restarts_before=$(kubectl get pods -n "$NAMESPACE" -l "app=${app_label}" \
        -o jsonpath='{.items[0].status.containerStatuses[0].restartCount}')

    sleep "$window"

    local restarts_after
    restarts_after=$(kubectl get pods -n "$NAMESPACE" -l "app=${app_label}" \
        -o jsonpath='{.items[0].status.containerStatuses[0].restartCount}')

    if [[ "$restarts_before" == "$restarts_after" ]]; then
        log_test "PASS: $app_label no restarts during ${window}s window"
        return 0
    else
        log_error "FAIL: $app_label restarted ($restarts_before -> $restarts_after)"
        return 1
    fi
}

# Aplica una Calico NetworkPolicy y registra cleanup automático
apply_network_policy() {
    local policy_file="$1"
    log_info "Applying Calico NetworkPolicy: $policy_file"
    kubectl apply -f "$policy_file"
}

remove_network_policy() {
    local policy_name="$1"
    log_info "Removing Calico NetworkPolicy: $policy_name"
    kubectl delete networkpolicy.crd.projectcalico.org "$policy_name" \
        -n "$NAMESPACE" --ignore-not-found
}

# Ejecuta una consulta SQL usando el pod utilitario lab-sql-runner
# Uso: sql_query "SELECT status_code FROM lab_order WHERE request_id=1001"
sql_query() {
    local query="$1"
    kubectl exec -n "$NAMESPACE" deploy/lab-sql-runner -- \
        /opt/mssql-tools18/bin/sqlcmd \
        -S "$SQL_HOST" -U "$SQL_USER" -P "$SQL_PASSWORD" \
        -d "$SQL_DB" -C -Q "$query" -h -1 -W 2>/dev/null | tr -d '[:space:]'
}

# Ejecuta un script SQL desde un archivo montado en el pod
# Uso: sql_file "/scripts/03-reset-data.sql"
sql_file() {
    local file="$1"
    kubectl exec -n "$NAMESPACE" deploy/lab-sql-runner -- \
        /opt/mssql-tools18/bin/sqlcmd \
        -S "$SQL_HOST" -U "$SQL_USER" -P "$SQL_PASSWORD" \
        -d "$SQL_DB" -C -i "$file" 2>/dev/null
}

# Registrar resultado de test
record_result() {
    local test_name="$1"
    local scenario="$2"
    local result="$3"  # PASS | FAIL
    local details="${4:-}"

    echo "${test_name},${scenario},${result},$(date -Iseconds),${details}" \
        >> "$RESULTS_DIR/results.csv"
}
