#!/usr/bin/env bash
set -euo pipefail

RESOURCE_GROUP="rg-ntlc-resilience-lab-tfstate"
STORAGE_ACCOUNT="stntlclabtfstate"
CONTAINER="tfstate"
LOCATION="eastus2"

echo "Creando Storage Account para Terraform state..."

az group create --name "$RESOURCE_GROUP" --location "$LOCATION"
az storage account create \
  --name "$STORAGE_ACCOUNT" \
  --resource-group "$RESOURCE_GROUP" \
  --location "$LOCATION" \
  --sku Standard_LRS \
  --encryption-services blob
az storage container create \
  --name "$CONTAINER" \
  --account-name "$STORAGE_ACCOUNT"

echo "Backend configurado: $STORAGE_ACCOUNT/$CONTAINER"
