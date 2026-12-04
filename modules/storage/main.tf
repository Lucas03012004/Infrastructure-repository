resource "random_string" "st_suffix" {
  length  = 5
  special = false
  upper   = false
}

# --- Storage Account principal ---
resource "azurerm_storage_account" "app" {
  name                            = "st${substr(replace(var.name_prefix, "-", ""), 0, 14)}${random_string.st_suffix.result}"
  resource_group_name             = var.resource_group_name
  location                        = var.location
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  min_tls_version                 = "TLS1_2"
  allow_nested_items_to_be_public = false
  tags                            = var.tags
}

# --- Solution 1 : Azure Blob Storage (conteneurs prives + Lifecycle Policy) ---
resource "azurerm_storage_container" "uploads" {
  name                  = "uploads"
  storage_account_id    = azurerm_storage_account.app.id
  container_access_type = "private"
}

resource "azurerm_storage_container" "processed" {
  name                  = "processed"
  storage_account_id    = azurerm_storage_account.app.id
  container_access_type = "private"
}

resource "azurerm_storage_management_policy" "lifecycle" {
  storage_account_id = azurerm_storage_account.app.id

  rule {
    name    = "auto-tier-and-expire-files"
    enabled = true

    filters {
      prefix_match = ["uploads/", "processed/"]
      blob_types   = ["blockBlob"]
    }

    actions {
      base_blob {
        tier_to_cool_after_days_since_modification_greater_than = 30
        delete_after_days_since_modification_greater_than       = 90
      }
    }
  }
}

# --- Solution 2 : Azure Table Storage (NoSQL cle-valeur pour les metadonnees) ---
resource "azurerm_storage_table" "files" {
  name                 = "filemetadata"
  storage_account_name = azurerm_storage_account.app.name
}

# --- Solution 3 : Azure Queue Storage (decouplage asynchrone Web -> Function) ---
resource "azurerm_storage_queue" "jobs" {
  name                 = "sanitize-jobs"
  storage_account_name = azurerm_storage_account.app.name
}

# --- RBAC Moindre Privilege sur le compte de stockage ---
resource "azurerm_role_assignment" "mi_blob_contributor" {
  scope                = azurerm_storage_account.app.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = var.managed_identity_principal_id
}

resource "azurerm_role_assignment" "mi_table_contributor" {
  scope                = azurerm_storage_account.app.id
  role_definition_name = "Storage Table Data Contributor"
  principal_id         = var.managed_identity_principal_id
}

resource "azurerm_role_assignment" "mi_queue_contributor" {
  scope                = azurerm_storage_account.app.id
  role_definition_name = "Storage Queue Data Contributor"
  principal_id         = var.managed_identity_principal_id
}

# --- Integration reseau prive dans snet-data (Private Endpoint Blob + DNS Prive) ---
resource "azurerm_private_dns_zone" "blob" {
  name                = "privatelink.blob.core.windows.net"
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "blob" {
  name                  = "link-blob-vnet"
  resource_group_name   = var.resource_group_name
  private_dns_zone_name = azurerm_private_dns_zone.blob.name
  virtual_network_id    = var.vnet_id
  tags                  = var.tags
}

resource "azurerm_private_endpoint" "blob" {
  name                = "pe-blob-${var.name_prefix}"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.data_subnet_id
  tags                = var.tags

  private_service_connection {
    name                           = "psc-blob-${var.name_prefix}"
    private_connection_resource_id = azurerm_storage_account.app.id
    subresource_names              = ["blob"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "default"
    private_dns_zone_ids = [azurerm_private_dns_zone.blob.id]
  }
}
