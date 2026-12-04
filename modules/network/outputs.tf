output "vnet_id" {
  value = azurerm_virtual_network.main.id
}

output "app_subnet_id" {
  value = azurerm_subnet.app.id
}

output "data_subnet_id" {
  value = azurerm_subnet.data.id
}

output "lb_id" {
  value = azurerm_lb.main.id
}

output "lb_public_ip" {
  value = azurerm_public_ip.lb.ip_address
}

output "lb_backend_pool_id" {
  value = azurerm_lb_backend_address_pool.app.id
}
