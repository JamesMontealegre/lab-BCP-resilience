#!/usr/bin/env bash
# Ejecutar schema y seed data en SQL Server via lab-sql-runner pod.
# Prerequisito: lab-sql-runner debe estar desplegado y sql-credentials secret creado.
set -euo pipefail

NAMESPACE="resilience-lab"

echo "Ejecutando schema SQL..."
kubectl exec -n "$NAMESPACE" deploy/lab-sql-runner -- \
    /opt/mssql-tools18/bin/sqlcmd \
    -S "$SQL_HOST" -U "$SQL_USER" -P "$SQL_PASSWORD" \
    -d "$SQL_DB" -C -i /scripts/01-schema.sql

echo "Insertando datos semilla..."
kubectl exec -n "$NAMESPACE" deploy/lab-sql-runner -- \
    /opt/mssql-tools18/bin/sqlcmd \
    -S "$SQL_HOST" -U "$SQL_USER" -P "$SQL_PASSWORD" \
    -d "$SQL_DB" -C -i /scripts/02-seed-data.sql

echo "SQL inicializado."
