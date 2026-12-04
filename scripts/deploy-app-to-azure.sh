#!/usr/bin/env bash
set -euo pipefail

export MSYS_NO_PATHCONV=1

APP_REPO_DIR="${APP_REPO_DIR:-../cloud-project-app}"
IMAGE_TAG="${IMAGE_TAG:-1.0.0}"
TFVARS="${TFVARS:-environments/prod/prod.tfvars}"
RG_NAME="${RG_NAME:-rg-cleandrop-prod}"

if [ ! -d "$APP_REPO_DIR/web" ] || [ ! -d "$APP_REPO_DIR/worker" ]; then
  echo "Erreur : dossiers web/ et worker/ introuvables dans $APP_REPO_DIR"
  echo "Usage : APP_REPO_DIR=/chemin/vers/cloud-project-app bash scripts/deploy-app-to-azure.sh"
  exit 1
fi

echo "=== 1. Creation prealable du registre ACR et du droit de push (terraform -target) ==="
terraform apply -var-file="$TFVARS" \
  -target=module.compute.azurerm_container_registry.main \
  -target=module.compute.azurerm_role_assignment.deployer_acr_push
echo "Attente de 30 secondes (propagation du role AcrPush)..."
sleep 30

echo "=== 2. Build et push des images web et worker vers ACR ==="
ACR_NAME=$(az acr list --resource-group "$RG_NAME" --query "[0].name" -o tsv)
az acr login --name "$ACR_NAME"
docker build -t "$ACR_NAME.azurecr.io/cleandrop-web:$IMAGE_TAG" "$APP_REPO_DIR/web"
docker push "$ACR_NAME.azurecr.io/cleandrop-web:$IMAGE_TAG"
docker build -t "$ACR_NAME.azurecr.io/cleandrop-worker:$IMAGE_TAG" "$APP_REPO_DIR/worker"
docker push "$ACR_NAME.azurecr.io/cleandrop-worker:$IMAGE_TAG"

echo "=== 3. Deploiement du reste de l'infrastructure (VM, conteneur worker ACI, ...) ==="
terraform apply -var-file="$TFVARS"

echo "=== 4. Lecture des outputs Terraform ==="
RG_NAME=$(terraform output -raw resource_group_name)
VM_NAME=$(terraform output -raw vm_name)
WORKER_NAME=$(terraform output -raw worker_name)
APP_URL=$(terraform output -raw app_public_url)
echo "ACR=$ACR_NAME | WORKER=$WORKER_NAME | VM=$VM_NAME | URL=$APP_URL"

echo "=== 5. Demarrage du conteneur web sur la VM via Azure Run Command (sans SSH) ==="
az vm run-command invoke \
  --resource-group "$RG_NAME" \
  --name "$VM_NAME" \
  --command-id RunShellScript \
  --scripts "/usr/local/bin/deploy-app.sh"

echo "=== 6. Verification de l'endpoint /health ==="
echo "Attente de 20 secondes pour la sonde Load Balancer..."
sleep 20
curl -fsS "$APP_URL/health" && echo ""
echo "Deploiement termine ! Application accessible sur : $APP_URL"
