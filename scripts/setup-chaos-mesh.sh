#!/usr/bin/env bash
# Instalar Chaos Mesh en el cluster AKS.
# Requerido para validar R-09 (socket keep-alive con partition).
set -euo pipefail

echo "Instalando Chaos Mesh..."

helm repo add chaos-mesh https://charts.chaos-mesh.org
helm repo update

helm install chaos-mesh chaos-mesh/chaos-mesh \
  --namespace chaos-testing \
  --create-namespace \
  --set chaosDaemon.runtime=containerd \
  --set chaosDaemon.socketPath=/run/containerd/containerd.sock \
  --wait

echo "Chaos Mesh instalado. Verificando pods..."
kubectl get pods -n chaos-testing
