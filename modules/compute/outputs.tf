output "acr_name" {
  value = azurerm_container_registry.main.name
}

output "acr_login_server" {
  value = azurerm_container_registry.main.login_server
}

output "vm_id" {
  value = azurerm_linux_virtual_machine.app.id
}

output "vm_name" {
  value = azurerm_linux_virtual_machine.app.name
}

output "worker_name" {
  value = azurerm_container_group.worker.name
}
