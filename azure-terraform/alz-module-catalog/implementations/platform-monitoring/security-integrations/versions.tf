terraform {
  required_version = ">= 1.11.4, < 2.0.0"
  required_providers {
    azurerm = { source = "hashicorp/azurerm", version = "~> 4.81.0" }
    azapi   = { source = "Azure/azapi", version = "~> 2.4.0" }
  }
}
provider "azurerm" {
  features {}
  subscription_id                 = var.subscription_id
  tenant_id                       = var.tenant_id
  resource_provider_registrations = "none"
}
provider "azapi" {
  subscription_id  = var.subscription_id
  tenant_id        = var.tenant_id
  enable_preflight = true
}
