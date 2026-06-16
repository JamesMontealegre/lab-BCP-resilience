#!/usr/bin/env bash
# Funciones compartidas para pruebas locales con Docker Compose
set -euo pipefail

NETWORK="resilience-lab-net"
RESULTS_DIR="$(dirname "$0")/../test-results/local-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$RESULTS_DIR"

# Colores
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; NC='\033[0m'

log_info()  { echo -e "${GREEN}[INFO]${NC}  $(date +%H:%M:%S) $*"; }
log_warn()  { echo -e "${YELLOW}[WARN]${NC}  $(date +%H:%M:%S) $*"; }
log_error() { echo -e "${RED}[ERROR]${NC} $(date +%H:%M:%S) $*"; }
log_test()  { echo -e "${GREEN}[TEST]${NC}  $(date +%H:%M:%S) $*"; }

# Espera a que un servicio responda en su health endpoint
# Uso: wait_for_health "lab-sync-service" "liveness" "UP" 30
wait_for_health() {
    local container="$1"
    local probe="$2"       # "liveness" | "readiness"
    local expected="$3"    # "UP" | "DOWN"
    local timeout="$4"
    local endpoint port

    if [[ "$probe" == "liveness" ]]; then
        endpoint="/actuator/health/liveness"
    else
        endpoint="/actuator/health/readiness"
    fi

    # Map container names to host ports
    case "$container" in
        lab-sync-service)    port=18080 ;;
        lab-async-consumer)  port=18081 ;;
        lab-async-producer)  port=18082 ;;
        lab-stub-service)    port=18083 ;;
        *) log_error "Unknown container: $container"; return 1 ;;
    esac

    local elapsed=0
    while [[ $elapsed -lt $timeout ]]; do
        local http_code
        http_code=$(curl -s -o /dev/null -w "%{http_code}" \
            "http://localhost:${port}${endpoint}" 2>/dev/null || echo "000")

        if [[ "$expected" == "UP" && "$http_code" == "200" ]]; then
            log_info "$container $probe is UP (HTTP $http_code)"
            return 0
        elif [[ "$expected" == "DOWN" && "$http_code" != "200" ]]; then
            log_info "$container $probe is DOWN (HTTP $http_code)"
            return 0
        fi

        sleep 5
        elapsed=$((elapsed + 5))
    done

    log_error "Timeout: $container $probe did not reach $expected in ${timeout}s"
    return 1
}

# Verifica que un container no se reinicia durante una ventana de tiempo
assert_no_restart() {
    local container="$1"
    local window="$2"

    local restarts_before
    restarts_before=$(docker inspect "$container" --format='{{.RestartCount}}' 2>/dev/null || echo "0")

    sleep "$window"

    local restarts_after
    restarts_after=$(docker inspect "$container" --format='{{.RestartCount}}' 2>/dev/null || echo "0")

    if [[ "$restarts_before" == "$restarts_after" ]]; then
        log_test "PASS: $container no restarts during ${window}s window"
        return 0
    else
        log_error "FAIL: $container restarted ($restarts_before -> $restarts_after)"
        return 1
    fi
}

# ─── Fault injection via Docker network ─────────────────────

# Desconecta un container de la red (simula fallo de red)
disconnect_container() {
    local container="$1"
    log_info "FAULT: Disconnecting $container from $NETWORK"
    docker network disconnect "$NETWORK" "$container"
}

# Reconecta un container a la red (restaura conectividad)
reconnect_container() {
    local container="$1"
    log_info "RECOVERY: Reconnecting $container to $NETWORK"
    docker network connect "$NETWORK" "$container"
}

# Bloquea el acceso de un app container a un infra container
# Esto desconecta el INFRA container, lo cual afecta a TODOS los app containers
# Para una simulación más granular, se desconecta el APP container
block_infra() {
    local infra_container="$1"
    log_info "FAULT: Disconnecting infrastructure $infra_container from $NETWORK"
    docker network disconnect "$NETWORK" "$infra_container"
}

restore_infra() {
    local infra_container="$1"
    log_info "RECOVERY: Reconnecting infrastructure $infra_container to $NETWORK"
    docker network connect "$NETWORK" "$infra_container"
}

# Ejecuta una consulta SQL via docker exec
sql_query() {
    local query="$1"
    docker exec lab-sqlserver /opt/mssql-tools18/bin/sqlcmd \
        -S localhost -U sa -P "${SA_PASSWORD:-Lab@ResilienceTest2024}" \
        -d master -C -Q "$query" -h -1 -W 2>/dev/null | tr -d '[:space:]'
}

sql_file() {
    local file="$1"
    docker exec -i lab-sqlserver /opt/mssql-tools18/bin/sqlcmd \
        -S localhost -U sa -P "${SA_PASSWORD:-Lab@ResilienceTest2024}" \
        -d master -C < "$file" 2>/dev/null
}

# Registrar resultado
record_result() {
    local test_name="$1"
    local scenario="$2"
    local result="$3"
    local details="${4:-}"

    echo "${test_name},${scenario},${result},$(date -Iseconds),${details}" \
        >> "$RESULTS_DIR/results.csv"
}
