#!/usr/bin/env bash
set -euo pipefail

export MSYS_NO_PATHCONV=1

# Variables
LOCATION="${LOCATION:-polandcentral}"
RG_TFSTATE="${RG_TFSTATE:-rg-tfstate-cleandrop}"
STORAGE_TFSTATE="${STORAGE_TFSTATE:-sttfstatecleandropgrp13}"
CONTAINER_TFSTATE="${CONTAINER_TFSTATE:-tfstate}"
OWNER="${OWNER:-equipe-13}"

echo "=== 1. Verification de la connexion Azure ==="
SUBSCRIPTION_ID=$(az account show --query id -o tsv)
echo "Souscription active : $SUBSCRIPTION_ID"

echo "=== 2. Creation du Resource Group pour le Remote State ==="
az group create \
  --name "$RG_TFSTATE" \
  --location "$LOCATION" \
  --tags owner="$OWNER" project="cleandrop" environment="shared"

echo "=== 3. Creation du Storage Account (TLS 1.2, acces public bloque) ==="
az storage account create \
  --resource-group "$RG_TFSTATE" \
  --name "$STORAGE_TFSTATE" \
  --location "$LOCATION" \
  --sku Standard_LRS \
  --encryption-services blob \
  --min-tls-version TLS1_2 \
  --allow-blob-public-access false \
  --tags owner="$OWNER" project="cleandrop" environment="shared"

echo "=== 4. Activation du versioning Blob ==="
az storage account blob-service-properties update \
  --account-name "$STORAGE_TFSTATE" \
  --resource-group "$RG_TFSTATE" \
  --enable-versioning true

echo "=== 5. Attribution du role RBAC Storage Blob Data Contributor ==="
USER_OBJECT_ID=$(az ad signed-in-user show --query id -o tsv)
STORAGE_ID=$(az storage account show --name "$STORAGE_TFSTATE" --resource-group "$RG_TFSTATE" --query id -o tsv)

az role assignment create \
  --role "Storage Blob Data Contributor" \
  --assignee "$USER_OBJECT_ID" \
  --scope "$STORAGE_ID"

echo "Attente de 20 secondes pour la propagation RBAC..."
sleep 20

echo "=== 6. Creation du conteneur Blob tfstate ==="
az storage container create \
  --name "$CONTAINER_TFSTATE" \
  --account-name "$STORAGE_TFSTATE" \
  --auth-mode login

echo "=== Bootstrap termine avec succes ! ==="
echo "Verifiez que backend.tf utilise bien storage_account_name = \"$STORAGE_TFSTATE\""
