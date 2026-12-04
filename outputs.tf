output "resource_group_name" {
  description = "Nom du Resource Group principal"
  value       = azurerm_resource_group.main.name
}

output "app_public_url" {
  description = "URL publique de l'application (Load Balancer)"
  value       = "http://${module.network.lb_public_ip}"
}

output "acr_name" {
  description = "Nom du registre Azure Container Registry"
  value       = module.compute.acr_name
}

output "acr_login_server" {
  description = "Serveur de connexion ACR"
  value       = module.compute.acr_login_server
}

output "vm_name" {
  description = "Nom de la VM Linux hebergeant le conteneur web"
  value       = module.compute.vm_name
}

output "worker_name" {
  description = "Nom du conteneur worker (Azure Container Instances) de traitement asynchrone"
  value       = module.compute.worker_name
}

output "storage_account_name" {
  description = "Nom du compte de stockage applicatif"
  value       = module.storage.storage_account_name
}

output "key_vault_name" {
  description = "Nom du Key Vault"
  value       = module.security.key_vault_name
}
