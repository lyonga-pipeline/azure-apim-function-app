terraform {
  required_version = ">= 1.7, < 2.0"
  required_providers {
    azapi   = { source = "Azure/azapi", version = ">= 2.0, < 3.0" }
    azurerm = { source = "hashicorp/azurerm", version = ">= 4.42, < 5.0" }
  }
}
provider "azurerm" {
  features {}
  subscription_id = var.subscription_id
  tenant_id       = var.deployment_tenant_id
}
