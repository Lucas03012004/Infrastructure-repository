resource "random_string" "compute_suffix" {
  length  = 4
  special = false
  upper   = false
}

# Paire de cles SSH generee automatiquement
resource "tls_private_key" "vm_ssh" {
  algorithm = "RSA"
  rsa_bits  = 4096
}

# --- Azure Container Registry ---
resource "azurerm_container_registry" "main" {
  name                = "acr${substr(replace(var.name_prefix, "-", ""), 0, 14)}${random_string.compute_suffix.result}"
  resource_group_name = var.resource_group_name
  location            = var.location
  sku                 = "Basic"
  admin_enabled       = false
  tags                = var.tags
}

resource "azurerm_role_assignment" "mi_acr_pull" {
  scope                = azurerm_container_registry.main.id
  role_definition_name = "AcrPull"
  principal_id         = var.managed_identity_principal_id
}

# Droit de push sur le registre pour la personne qui deploie (authentification Entra ID, pas de compte admin)
data "azurerm_client_config" "current" {}

resource "azurerm_role_assignment" "deployer_acr_push" {
  scope                = azurerm_container_registry.main.id
  role_definition_name = "AcrPush"
  principal_id         = data.azurerm_client_config.current.object_id
}

# --- Compute 1 : VM Linux + Docker ---
resource "azurerm_network_interface" "app_vm" {
  name                = "nic-vm-${var.name_prefix}"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags

  ip_configuration {
    name                          = "internal"
    subnet_id                     = var.app_subnet_id
    private_ip_address_allocation = "Dynamic"
  }
}

resource "azurerm_network_interface_backend_address_pool_association" "app_vm" {
  network_interface_id    = azurerm_network_interface.app_vm.id
  ip_configuration_name   = "internal"
  backend_address_pool_id = var.lb_backend_pool_id
}

resource "azurerm_linux_virtual_machine" "app" {
  name                = "vm-app-${var.name_prefix}"
  resource_group_name = var.resource_group_name
  location            = var.location
  size                = "Standard_B2als_v2"
  admin_username      = "azureuser"
  network_interface_ids = [
    azurerm_network_interface.app_vm.id
  ]
  tags = var.tags

  admin_ssh_key {
    username   = "azureuser"
    public_key = tls_private_key.vm_ssh.public_key_openssh
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }

  identity {
    type         = "UserAssigned"
    identity_ids = [var.managed_identity_id]
  }

  custom_data = base64encode(templatefile("${path.module}/cloud-init.tftpl", {
    mi_client_id         = var.managed_identity_client_id
    acr_name             = azurerm_container_registry.main.name
    acr_login_server     = azurerm_container_registry.main.login_server
    image_tag            = var.app_image_tag
    storage_account_name = var.storage_account_name
    key_vault_uri        = var.key_vault_uri
    app_insights_conn    = var.app_insights_connection_string
  }))

  depends_on = [azurerm_role_assignment.mi_acr_pull]
}

# Alerte 4 : CPU eleve sur la VM (> 80% sur 5 min)
resource "azurerm_monitor_metric_alert" "vm_high_cpu" {
  name                = "alert-vm-cpu-${var.name_prefix}"
  resource_group_name = var.resource_group_name
  scopes              = [azurerm_linux_virtual_machine.app.id]
  description         = "Alerte declenchee si le CPU moyen de la VM depasse 80%"
  severity            = 2
  frequency           = "PT1M"
  window_size         = "PT5M"
  tags                = var.tags

  criteria {
    metric_namespace = "Microsoft.Compute/virtualMachines"
    metric_name      = "Percentage CPU"
    aggregation      = "Average"
    operator         = "GreaterThan"
    threshold        = 80
  }

  action {
    action_group_id = var.action_group_id
  }
}

# --- Compute 2 : conteneur worker sur Azure Container Instances (traitement asynchrone) ---
resource "azurerm_container_group" "worker" {
  name                = "aci-worker-${var.name_prefix}"
  location            = coalesce(var.worker_location, var.location)
  resource_group_name = var.resource_group_name
  os_type             = "Linux"
  ip_address_type     = "None"
  restart_policy      = "Always"
  tags                = var.tags

  identity {
    type         = "UserAssigned"
    identity_ids = [var.managed_identity_id]
  }

  image_registry_credential {
    server                    = azurerm_container_registry.main.login_server
    user_assigned_identity_id = var.managed_identity_id
  }

  container {
    name   = "worker"
    image  = "${azurerm_container_registry.main.login_server}/cleandrop-worker:${var.app_image_tag}"
    cpu    = 0.5
    memory = 1

    environment_variables = {
      AZURE_CLIENT_ID      = var.managed_identity_client_id
      STORAGE_ACCOUNT_NAME = var.storage_account_name
    }
  }

  depends_on = [azurerm_role_assignment.mi_acr_pull]
}
