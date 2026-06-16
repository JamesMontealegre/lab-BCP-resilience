#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

echo "╔══════════════════════════════════════════╗"
echo "║  NTLC RESILIENCE LAB — SUITE LOCAL      ║"
echo "║  $(date -Iseconds)            ║"
echo "╚══════════════════════════════════════════╝"
echo ""

# Pre-checks
echo "Pre-checks..."
for container in lab-redis lab-sqlserver lab-kafka lab-sync-service lab-async-consumer lab-async-producer lab-stub-service; do
    if ! docker ps --format '{{.Names}}' | grep -q "^${container}$"; then
        echo "ERROR: container '$container' is not running"
        echo "Run 'docker compose up -d' first"
        exit 1
    fi
done
echo "Pre-checks OK"
echo ""

# Ejecutar dimensiones
bash "$SCRIPT_DIR/dim1-health-probes.sh"
echo ""
bash "$SCRIPT_DIR/dim2-async-processing.sh"

echo ""
echo "Suite local completa finalizada."
echo ""
echo "NOTA: La prueba R-09 (socket keep-alive con Chaos Mesh partition)"
echo "NO se puede ejecutar localmente con Docker Compose."
echo "'docker network disconnect' corta la red del container completamente,"
echo "lo cual es diferente a una partition TCP selectiva."
echo "Para R-09, se necesita un cluster Kubernetes con Chaos Mesh."
