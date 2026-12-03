# Infrastructure-repository

Ce dépôt contient l'ensemble de l'infrastructure Microsoft Azure de la plateforme **CleanDrop**, provisionnée avec **Terraform**, ainsi que le rapport d'architecture.

## Prérequis

* [Azure CLI](https://learn.microsoft.com/fr-fr/cli/azure/install-azure-cli) (`az`)
* [Terraform >= 1.6](https://developer.hashicorp.com/terraform/install)
* [Docker Desktop](https://www.docker.com/products/docker-desktop/) et [Azure Functions Core Tools v4](https://learn.microsoft.com/fr-fr/azure/azure-functions/functions-run-local) (`func`)
* Un abonnement **Azure for Students** actif

## Structure du dépôt

* `scripts/bootstrap-tfstate.sh` : initialisation unique du stockage distant Terraform (seule opération hors Terraform).
* `scripts/deploy-app-to-azure.sh` : déploiement complet de l'image Docker (ACR), de l'Azure Function et du conteneur sur la VM.
* `modules/network` : VNet (`10.0.0.0/16`), `snet-app`, `snet-data`, NSG moindre privilège, IP publique et Standard Load Balancer.
* `modules/security` : User-Assigned Managed Identity, Azure Key Vault (RBAC + temporisation `time_sleep`), secrets générés dynamiquement et Azure Policy Assignment.
* `modules/storage` : Storage Account LRS (Blob + Lifecycle Policy, Table, Queue), RBAC et Private Endpoint dans `snet-data`.
* `modules/monitoring` : Log Analytics, Application Insights, Action Group, 3 alertes (disponibilité, erreurs HTTP, budget) et Dashboard Azure Monitor.
* `modules/compute` : Azure Container Registry (Basic), VM Linux (`Standard_B1ms`) avec Docker (`cloud-init`), alerte CPU et Azure Function App (`Y1`).
* `environments/prod/prod.tfvars` : paramètres non sensibles de l'environnement `prod`.

## Déploiement depuis zéro

### 1. Connexion Azure et Bootstrap du Remote State
```bash
az login
export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)

bash scripts/bootstrap-tfstate.sh
```

### 2. Personnaliser `environments/prod/prod.tfvars`
Modifiez `alert_email`, `owner` et, si nécessaire, `location` ainsi que `budget_start_date` (1er jour du mois en cours).

### 3. Provisionner l'infrastructure Azure
```bash
terraform init
terraform fmt -check -recursive
terraform validate
terraform plan -var-file="environments/prod/prod.tfvars"
terraform apply -var-file="environments/prod/prod.tfvars"
```

### 4. Déployer l'application et vérifier `/health`
En supposant que le dépôt `cloud-project-app` se trouve à côté de `cloud-project-infra` (`../cloud-project-app`) :
```bash
bash scripts/deploy-app-to-azure.sh
```

## Destruction complète

```bash
terraform destroy -var-file="environments/prod/prod.tfvars"

az group delete --name rg-tfstate-cleandrop --yes --no-wait
```