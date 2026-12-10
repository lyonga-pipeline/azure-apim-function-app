terraform {
  required_version = ">= 1.7, < 2.0"
  required_providers {
    azapi   = { source = "Azure/azapi", version = ">= 2.0, < 3.0" }
    azurerm = { source = "hashicorp/azurerm", version = ">= 4.42, < 5.0" }
  }
}
variable "name" {
  type = string
  validation {
    condition     = can(regex("^[a-z0-9]{3,24}$", var.name))
    error_message = "Storage names must be globally unique 3-24 lowercase alphanumerics."
  }
}
variable "location" { type = string }
variable "resource_group_name" { type = string }
variable "account_replication_type" {
  type = string
  validation {
    condition     = contains(["LRS", "ZRS", "GRS", "RAGRS", "GZRS", "RAGZRS"], var.account_replication_type)
    error_message = "Select a supported Standard replication type."
  }
}
variable "retention_days" {
  type = number
  validation {
    condition     = var.retention_days >= 1 && var.retention_days <= 365 && floor(var.retention_days) == var.retention_days
    error_message = "Retention must be an integer from 1 to 365 days."
  }
}
variable "tags" { type = map(string) }
data "azurerm_resource_group" "existing" { name = var.resource_group_name }

# ARM-only provisioning avoids waiting for data-plane access before creating PEs.
resource "azapi_resource" "account" {
  type      = "Microsoft.Storage/storageAccounts@2023-05-01"
  name      = var.name
  parent_id = data.azurerm_resource_group.existing.id
  location  = var.location
  tags      = var.tags
  body = {
    kind = "StorageV2"
    sku  = { name = "Standard_${var.account_replication_type}" }
    properties = {
      accessTier                   = "Hot"
      supportsHttpsTrafficOnly     = true
      minimumTlsVersion            = "TLS1_2"
      allowBlobPublicAccess        = false
      allowSharedKeyAccess         = false
      publicNetworkAccess          = "Disabled"
      defaultToOAuthAuthentication = true
      allowCrossTenantReplication  = false
      networkAcls                  = { bypass = "None", defaultAction = "Deny", ipRules = [], virtualNetworkRules = [] }
      encryption = {
        keySource                       = "Microsoft.Storage"
        requireInfrastructureEncryption = true
        services                        = { blob = { enabled = true, keyType = "Account" }, file = { enabled = true, keyType = "Account" } }
      }
    }
  }
  response_export_values = []
}
resource "azapi_resource" "blob_service" {
  type      = "Microsoft.Storage/storageAccounts/blobServices@2023-05-01"
  name      = "default"
  parent_id = azapi_resource.account.id
  body = {
    properties = {
      isVersioningEnabled            = true
      changeFeed                     = { enabled = true }
      deleteRetentionPolicy          = { enabled = true, days = var.retention_days }
      containerDeleteRetentionPolicy = { enabled = true, days = var.retention_days }
    }
  }
  response_export_values = []
}
output "id" {
  value      = azapi_resource.account.id
  depends_on = [azapi_resource.blob_service]
}
output "name" { value = var.name }
output "security_configuration" {
  value = {
    public_network_access = azapi_resource.account.body.properties.publicNetworkAccess
    shared_key_access     = azapi_resource.account.body.properties.allowSharedKeyAccess
    tls                   = azapi_resource.account.body.properties.minimumTlsVersion
  }
}
output "resource_group_name" { value = var.resource_group_name }
