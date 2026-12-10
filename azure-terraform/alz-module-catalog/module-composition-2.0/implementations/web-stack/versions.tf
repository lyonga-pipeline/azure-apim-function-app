terraform {
  required_version = ">= 1.9, < 2.0"
  required_providers {
    azurerm = { source = "hashicorp/azurerm", version = "= 4.81.0" }
    azapi   = { source = "Azure/azapi", version = "= 2.14.0" }
  }
}
provider "azurerm" {
  features {}
  subscription_id = var.subscription_id
  tenant_id       = var.deployment_tenant_id
}
provider "azapi" {
  subscription_id = var.subscription_id
  tenant_id       = var.deployment_tenant_id
}
