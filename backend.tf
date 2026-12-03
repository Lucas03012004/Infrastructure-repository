terraform {
  backend "azurerm" {
    resource_group_name  = "rg-tfstate-cleandrop"
    storage_account_name = "sttfstatecleandropgrp13"
    container_name       = "tfstate"
    key                  = "prod.terraform.tfstate"
    use_azuread_auth     = true
  }
}
