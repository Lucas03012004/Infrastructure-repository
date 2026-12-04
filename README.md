# CleanDrop — Infrastructure as Code (Terraform / Azure)

Ce dépôt contient toute l'infrastructure Microsoft Azure de **CleanDrop**, une application web qui supprime les métadonnées cachées (EXIF/GPS) des images uploadées. L'infrastructure est décrite en **Terraform** (état distant verrouillé) et vérifiée par une CI **GitHub Actions**. Le rapport de rendu se trouve dans le dossier `docs/`.


## Architecture en bref

| Domaine | Ressources |
|---|---|
| Réseau | VNet `10.0.0.0/16`, sous-réseaux `snet-app` et `snet-data`, 2 NSG (moindre privilège), IP publique et Load Balancer Standard, Private Endpoint Blob + Private DNS Zone |
| Calcul | **Compute 1** : VM Linux `Standard_B2als_v2` avec Docker (API web FastAPI, image tirée d'ACR). **Compute 2** : conteneur worker sur Azure Container Instances (traitement asynchrone de la file) |
| Stockage | Blob Storage (conteneurs privés, règle de cycle de vie, LRS), Table Storage (métadonnées), Queue Storage (file de traitement) |
| Sécurité | User-Assigned Managed Identity, Key Vault (mode RBAC), rôles RBAC au moindre privilège, Azure Policy (tags `owner`, `project`, `environment` obligatoires) |
| Supervision | Log Analytics, Application Insights, tableau de bord Azure Monitor, 3 alertes de métrique et un budget mensuel |

## Contraintes de l'abonnement Azure for Students

* **Région** : seules 5 régions sont autorisées sur l'abonnement. Le projet utilise `polandcentral`.
* **VM** : la taille `Standard_B1ms` n'est pas disponible dans cette région, le projet utilise `Standard_B2als_v2`.
* **Quota App Service nul** : les plans `Y1` (Azure Functions Consumption) et `B1` sont refusés (limite de quota à 0). Le traitement asynchrone tourne donc dans un conteneur **Azure Container Instances**, qui lit la file Queue Storage.

## Prérequis

* [Azure CLI](https://learn.microsoft.com/fr-fr/cli/azure/install-azure-cli) (`az`)
* [Terraform >= 1.6](https://developer.hashicorp.com/terraform/install)
* [Docker Desktop](https://www.docker.com/products/docker-desktop/) (lancé pendant le déploiement)
* Un abonnement **Azure for Students** actif
* Sous Windows : **Git Bash** (les commandes ci-dessous y sont écrites)

## Structure du dépôt

* `backend.tf`, `providers.tf`, `variables.tf`, `main.tf`, `outputs.tf` : configuration racine qui assemble les modules.
* `modules/network` : VNet, sous-réseaux, NSG, IP publique, Load Balancer.
* `modules/security` : Managed Identity, Key Vault, secrets générés, assignations Azure Policy.
* `modules/storage` : compte de stockage (Blob, Table, Queue), cycle de vie, RBAC, Private Endpoint.
* `modules/compute` : Azure Container Registry, VM Linux (`cloud-init`), conteneur worker ACI, alerte CPU.
* `modules/monitoring` : Log Analytics, Application Insights, Action Group, alertes, budget, tableau de bord.
* `environments/prod/prod.tfvars` : paramètres non sensibles de l'environnement `prod`.
* `scripts/bootstrap-tfstate.sh` : création du stockage du Remote State (**seule opération manuelle**, hors Terraform).
* `scripts/deploy-app-to-azure.sh` : déploiement complet (registre, images, infrastructure, démarrage de l'application).
* `.github/workflows/terraform-ci.yml` : CI (`terraform fmt -check`, `init -backend=false`, `validate`) sur chaque Pull Request.
* `docs/` : rapport, schémas draw.io et captures d'écran.

Aucun secret n'est versionné : l'application s'authentifie par Managed Identity et les secrets générés sont stockés dans Key Vault.

## Déploiement depuis zéro

### 0. Récupérer les deux dépôts, côte à côte

```bash
git clone https://github.com/Lucas03012004/Infrastructure-repository cloud-project-infra
git clone https://github.com/Lucas03012004/Application-repository cloud-project-app
cd cloud-project-infra
```

Si le dossier de l'application porte un autre nom, indiquez-le au déploiement avec `APP_REPO_DIR` (étape 4).

### 1. Personnaliser (une seule fois)

* `backend.tf` et `scripts/bootstrap-tfstate.sh` : choisissez un nom de Storage Account **unique au monde** (3 à 24 caractères, minuscules et chiffres) et mettez le **même nom** aux deux endroits.
* `environments/prod/prod.tfvars` : `owner`, `alert_email`, `location` (une région autorisée sur votre abonnement) et `budget_start_date` (1er jour du mois en cours). Utilisez la même région dans `LOCATION` du script de bootstrap.

### 2. Connexion Azure et bootstrap du Remote State

```bash
az login
export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)
export MSYS_NO_PATHCONV=1
bash scripts/bootstrap-tfstate.sh
```

Le script crée le Resource Group `rg-tfstate-cleandrop`, le compte de stockage (accès public aux blobs désactivé, versioning activé), le conteneur `tfstate` et le rôle `Storage Blob Data Contributor` pour votre compte. Le verrouillage de l'état repose sur les baux (leases) des blobs Azure.

### 3. Initialiser Terraform

```bash
terraform init
terraform validate
terraform plan -var-file="environments/prod/prod.tfvars"
```

### 4. Déployer l'infrastructure et l'application

```bash
bash scripts/deploy-app-to-azure.sh
```

Le script demande de confirmer deux fois (`yes`) et suit cet ordre, imposé parce que le conteneur worker a besoin de son image dans le registre avant d'être créé :

1. création de l'ACR et du droit de push (`terraform apply -target`) ;
2. build et push des images `cleandrop-web` et `cleandrop-worker` ;
3. `terraform apply` du reste de l'infrastructure ;
4. lecture des outputs Terraform ;
5. démarrage du conteneur web sur la VM (`az vm run-command`, sans SSH) ;
6. test de `/health`.

### 5. Vérifier

```bash
terraform output app_public_url
```

Ouvrez l'URL (en HTTP), uploadez une photo prise au téléphone : son statut passe de `PENDING` à `CLEANED` en quelques secondes, puis téléchargez la version nettoyée. Les journaux du worker se lisent avec :

```bash
az container logs --resource-group rg-cleandrop-prod --name aci-worker-cleandrop-prod
```

## Destruction complète

```bash
terraform destroy -var-file="environments/prod/prod.tfvars"

# Optionnel : supprimer également le stockage du Remote State
az group delete --name rg-tfstate-cleandrop --yes --no-wait
```

Après une destruction suivie d'un nouveau déploiement, l'adresse IP publique change.