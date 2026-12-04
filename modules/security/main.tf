data "azurerm_client_config" "current" {}

resource "random_string" "kv_suffix" {
  length  = 4
  special = false
  upper   = false
}

# --- User-Assigned Managed Identity ---
resource "azurerm_user_assigned_identity" "app" {
  name                = "id-${var.name_prefix}"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

# --- Azure Key Vault (autorisation RBAC uniquement) ---
resource "azurerm_key_vault" "main" {
  name                       = "kv-${substr(replace(var.name_prefix, "-", ""), 0, 14)}-${random_string.kv_suffix.result}"
  location                   = var.location
  resource_group_name        = var.resource_group_name
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  sku_name                   = "standard"
  rbac_authorization_enabled = true
  soft_delete_retention_days = 7
  purge_protection_enabled   = false
  tags                       = var.tags
}

# Droit pour le deployer Terraform afin d'injecter le secret genere
resource "azurerm_role_assignment" "deployer_kv_officer" {
  scope                = azurerm_key_vault.main.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = data.azurerm_client_config.current.object_id
}

# Temporisation automatique (60s) pour la propagation RBAC Key Vault avant creation du secret
resource "time_sleep" "wait_kv_rbac" {
  depends_on      = [azurerm_role_assignment.deployer_kv_officer]
  create_duration = "60s"
}

# Moindre privilege : la Managed Identity peut uniquement lire les secrets
resource "azurerm_role_assignment" "app_kv_secrets_user" {
  scope                = azurerm_key_vault.main.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.app.principal_id
}

# Secret applicatif genere dynamiquement
resource "random_password" "app_signing_secret" {
  length  = 32
  special = false
}

resource "azurerm_key_vault_secret" "app_signing_secret" {
  name         = "app-signing-secret"
  value        = random_password.app_signing_secret.result
  key_vault_id = azurerm_key_vault.main.id
  depends_on   = [time_sleep.wait_kv_rbac]
}

# --- Gouvernance : Azure Policy Assignment ---
resource "azurerm_resource_group_policy_assignment" "require_tags" {
  for_each             = toset(["owner", "project", "environment"])
  name                 = "pol-require-${each.key}-tag"
  display_name         = "Require mandatory ${each.key} tag on resources"
  resource_group_id    = var.resource_group_id
  policy_definition_id = "/providers/Microsoft.Authorization/policyDefinitions/871b6d14-10aa-478d-b590-94f262ecfa99"

  parameters = jsonencode({
    tagName = {
      value = each.key
    }
  })
}
