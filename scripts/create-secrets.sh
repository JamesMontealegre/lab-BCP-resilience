#!/usr/bin/env bash
# Crear secretos de Kubernetes para el laboratorio.
# Ejecutar una vez despues de terraform apply y antes de deploy.
#
# Requiere: kubectl configurado con el cluster del lab,
#           outputs de Terraform o valores del portal.
set -euo pipefail

NAMESPACE="resilience-lab"

# Crear namespace si no existe
kubectl create namespace "$NAMESPACE" --dry-run=client -o yaml | kubectl apply -f -

echo "Ingrese las credenciales (obtenidas de terraform output o Azure Portal):"
read -rp "Redis host (e.g., redis-ntlc-resilience-lab.redis.cache.windows.net): " REDIS_HOST
read -rsp "Redis password (primary key): " REDIS_PASSWORD; echo
read -rp "SQL Server host (e.g., sql-ntlc-resilience-lab.database.windows.net): " SQL_HOST
read -rp "SQL database name [ntlc-resilience-lab-db]: " SQL_DB
SQL_DB="${SQL_DB:-ntlc-resilience-lab-db}"
read -rp "SQL admin user: " SQL_USER
read -rsp "SQL admin password: " SQL_PASSWORD; echo
read -rsp "Event Hub connection string: " KAFKA_CONNECTION_STRING; echo

# Redis
kubectl create secret generic redis-credentials \
    --namespace "$NAMESPACE" \
    --from-literal=host="$REDIS_HOST" \
    --from-literal=password="$REDIS_PASSWORD" \
    --dry-run=client -o yaml | kubectl apply -f -

# SQL Server
kubectl create secret generic sql-credentials \
    --namespace "$NAMESPACE" \
    --from-literal=host="$SQL_HOST" \
    --from-literal=database="$SQL_DB" \
    --from-literal=username="$SQL_USER" \
    --from-literal=password="$SQL_PASSWORD" \
    --dry-run=client -o yaml | kubectl apply -f -

# Kafka (Event Hub)
kubectl create secret generic kafka-credentials \
    --namespace "$NAMESPACE" \
    --from-literal=connection-string="$KAFKA_CONNECTION_STRING" \
    --dry-run=client -o yaml | kubectl apply -f -

echo ""
echo "Secretos creados en namespace $NAMESPACE:"
kubectl get secrets -n "$NAMESPACE"
