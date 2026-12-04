locals {
  name_prefix = "${var.project}-${var.environment}"

  common_tags = {
    owner       = var.owner
    project     = var.project
    environment = var.environment
  }
}

resource "azurerm_resource_group" "main" {
  name     = "rg-${local.name_prefix}"
  location = var.location
  tags     = local.common_tags
}

module "network" {
  source = "./modules/network"

  name_prefix         = local.name_prefix
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  vnet_cidr           = var.vnet_cidr
  app_subnet_cidr     = var.app_subnet_cidr
  data_subnet_cidr    = var.data_subnet_cidr
  tags                = local.common_tags
}

module "security" {
  source = "./modules/security"

  name_prefix         = local.name_prefix
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  resource_group_id   = azurerm_resource_group.main.id
  tags                = local.common_tags
}

module "storage" {
  source = "./modules/storage"

  name_prefix                   = local.name_prefix
  location                      = azurerm_resource_group.main.location
  resource_group_name           = azurerm_resource_group.main.name
  vnet_id                       = module.network.vnet_id
  data_subnet_id                = module.network.data_subnet_id
  managed_identity_principal_id = module.security.managed_identity_principal_id
  tags                          = local.common_tags
}

module "monitoring" {
  source = "./modules/monitoring"

  name_prefix         = local.name_prefix
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  resource_group_id   = azurerm_resource_group.main.id
  lb_id               = module.network.lb_id
  alert_email         = var.alert_email
  budget_start_date   = var.budget_start_date
  tags                = local.common_tags
}

module "compute" {
  source = "./modules/compute"

  name_prefix                    = local.name_prefix
  location                       = azurerm_resource_group.main.location
  resource_group_name            = azurerm_resource_group.main.name
  app_subnet_id                  = module.network.app_subnet_id
  lb_backend_pool_id             = module.network.lb_backend_pool_id
  managed_identity_id            = module.security.managed_identity_id
  managed_identity_principal_id  = module.security.managed_identity_principal_id
  managed_identity_client_id     = module.security.managed_identity_client_id
  key_vault_uri                  = module.security.key_vault_uri
  storage_account_name           = module.storage.storage_account_name
  app_insights_connection_string = module.monitoring.app_insights_connection_string
  action_group_id                = module.monitoring.action_group_id
  app_image_tag                  = var.app_image_tag
  tags                           = local.common_tags
}
