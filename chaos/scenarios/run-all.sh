#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

echo "╔══════════════════════════════════════════╗"
echo "║  NTLC RESILIENCE LAB — SUITE COMPLETA   ║"
echo "║  $(date -Iseconds)            ║"
echo "╚══════════════════════════════════════════╝"
echo ""

# Pre-checks
echo "Pre-checks..."
kubectl get namespace resilience-lab > /dev/null 2>&1 || {
    echo "ERROR: namespace 'resilience-lab' no existe"; exit 1
}

for app in lab-sync-service lab-async-consumer lab-async-producer lab-stub-service; do
    kubectl get deploy "$app" -n resilience-lab > /dev/null 2>&1 || {
        echo "ERROR: deployment '$app' no existe"; exit 1
    }
done
echo "Pre-checks OK"
echo ""

# Ejecutar dimensiones
bash "$SCRIPT_DIR/dim1-health-probes.sh"
echo ""
bash "$SCRIPT_DIR/dim1-scenario-keepalive.sh"
echo ""
bash "$SCRIPT_DIR/dim2-async-processing.sh"

echo ""
echo "Suite completa finalizada."
