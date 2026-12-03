#!/usr/bin/env bash
set -euo pipefail

# A lancer depuis la racine de cloud-project-infra apres 'terraform apply'
APP_REPO_DIR="${APP_REPO_DIR:-../cloud-project-app}"
IMAGE_TAG="${IMAGE_TAG:-1.0.0}"

if [ ! -d "$APP_REPO_DIR/web" ] || [ ! -d "$APP_REPO_DIR/function" ]; then
  echo "Erreur : dossier applicatif introuvable dans $APP_REPO_DIR"
  echo "Usage : APP_REPO_DIR=/chemin/vers/cloud-project-app bash scripts/deploy-app-to-azure.sh"
  exit 1
fi

echo "=== 1. Lecture des outputs Terraform ==="
ACR_NAME=$(terraform output -raw acr_name)
FUNC_NAME=$(terraform output -raw function_app_name)
RG_NAME=$(terraform output -raw resource_group_name)
VM_NAME=$(terraform output -raw vm_name)
APP_URL=$(terraform output -raw app_public_url)

echo "ACR=$ACR_NAME | FUNC=$FUNC_NAME | VM=$VM_NAME | URL=$APP_URL"

echo "=== 2. Build et push de l'image Docker vers ACR ==="
az acr login --name "$ACR_NAME"
docker build -t "$ACR_NAME.azurecr.io/cleandrop-web:$IMAGE_TAG" "$APP_REPO_DIR/web"
docker push "$ACR_NAME.azurecr.io/cleandrop-web:$IMAGE_TAG"

echo "=== 3. Publication du worker Azure Function ==="
(cd "$APP_REPO_DIR/function" && func azure functionapp publish "$FUNC_NAME")

echo "=== 4. Demarrage du conteneur sur la VM via Azure Run Command (sans SSH) ==="
az vm run-command invoke \
  --resource-group "$RG_NAME" \
  --name "$VM_NAME" \
  --command-id RunShellScript \
  --scripts "/usr/local/bin/deploy-app.sh"

echo "=== 5. Verification de l'endpoint /health ==="
echo "Attente de 20 secondes pour la sonde Load Balancer..."
sleep 20
curl -fsS "$APP_URL/health" && echo ""
echo "Deploiement termine ! Application accessible sur : $APP_URL"
