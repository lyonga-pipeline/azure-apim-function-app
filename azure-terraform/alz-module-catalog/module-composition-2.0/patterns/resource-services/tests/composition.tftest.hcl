mock_provider "azapi" {}
run "optional_blob_pitr" {
  command = plan
  variables {
    storage_accounts = {
      data = {
        mode                            = "create"
        name                            = "examplepitr"
        blob_point_in_time_restore_days = 7
        private_endpoints               = { blob = { name = "data-blob-pe", subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Network/virtualNetworks/example/subnets/endpoints", private_dns_zone_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Network/privateDnsZones/privatelink.blob.core.windows.net" } }
      }
    }
  }
  assert {
    condition     = output.storage_data_protection["data"].blob_point_in_time_restore_days == 7 && !output.storage_data_protection["data"].isolated_immutable_backup
    error_message = "Blob restore does not implicitly provide isolated backup."
  }
}
run "reuse_cannot_mutate_blob_recovery" {
  command = plan
  variables {
    storage_accounts = { data = { mode = "existing", name = "existing", existing_resource_group_name = "foundation", existing_owner = "foundation-owner", blob_point_in_time_restore_days = 7 } }
  }
  expect_failures = [var.storage_accounts]
}
mock_provider "azurerm" {
  mock_data "azurerm_app_configuration" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.AppConfiguration/configurationStores/shared", endpoint = "https://shared.azconfig.io" }
  }
  mock_data "azurerm_resource_group" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example" }
  }
  mock_data "azurerm_client_config" { defaults = { tenant_id = "00000000-0000-0000-0000-000000000001" } }
  mock_data "azurerm_storage_account" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Storage/storageAccounts/examplehost", account_kind = "StorageV2", account_tier = "Standard" }
  }
  mock_data "azurerm_user_assigned_identity" {
    defaults = {
      id           = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.ManagedIdentity/userAssignedIdentities/example-identity"
      client_id    = "00000000-0000-0000-0000-000000000002"
      principal_id = "00000000-0000-0000-0000-000000000003"
    }
  }
  mock_data "azurerm_subnet" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Network/virtualNetworks/example/subnets/integration" }
  }
  mock_data "azurerm_service_plan" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Web/serverFarms/shared", sku_name = "P1v3", os_type = "Windows", location = "centralus" }
  }
  mock_data "azurerm_servicebus_namespace" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.ServiceBus/namespaces/shared", sku = "Premium" }
  }
  mock_data "azurerm_mssql_server" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Sql/servers/shared" }
  }
  mock_resource "azurerm_storage_account" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Storage/storageAccounts/examplehost" }
  }
  mock_resource "azurerm_key_vault" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.KeyVault/vaults/example-vault", vault_uri = "https://example-vault.vault.azure.net/" }
  }
  mock_resource "azurerm_user_assigned_identity" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.ManagedIdentity/userAssignedIdentities/example-identity" }
  }
  mock_resource "azurerm_service_plan" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Web/serverFarms/example" }
  }
  mock_resource "azurerm_windows_function_app" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Web/sites/example", default_hostname = "example.azurewebsites.net" }
  }
  mock_resource "azurerm_windows_web_app" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Web/sites/example" }
  }
  mock_resource "azurerm_linux_web_app" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Web/sites/example" }
  }
  mock_resource "azurerm_mssql_server" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Sql/servers/example" }
  }
  mock_resource "azurerm_mssql_database" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Sql/servers/example/databases/app" }
  }
  mock_resource "azurerm_servicebus_namespace" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.ServiceBus/namespaces/example" }
  }
  mock_resource "azurerm_servicebus_topic" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.ServiceBus/namespaces/example/topics/events" }
  }
  mock_resource "azurerm_servicebus_subscription" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.ServiceBus/namespaces/example/topics/events/subscriptions/app" }
  }
}
variables {
  monitoring          = { log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.OperationalInsights/workspaces/central", diagnostics_owner = "terraform" }
  location            = "centralus"
  resource_group_name = "example"
  owner               = "workload-workspace"
  tenant_id           = "00000000-0000-0000-0000-000000000001"
}
run "create" {
  command = plan
  variables {
    identities       = { app = { mode = "create", name = "example-identity" } }
    storage_accounts = { host = { mode = "create", name = "examplehost", private_endpoints = { blob = { name = "example-pe", subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Network/virtualNetworks/example/subnets/endpoints", private_dns_zone_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Network/privateDnsZones/privatelink.example" } } } }
    key_vaults       = { app = { mode = "create", name = "example-vault", private_endpoint = { name = "example-pe", subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Network/virtualNetworks/example/subnets/endpoints", private_dns_zone_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Network/privateDnsZones/privatelink.example" } } }
  }
  assert {
    condition     = module.storage["host"].security_configuration.public_network_access == "Disabled" && !module.storage["host"].security_configuration.shared_key_access
    error_message = "Created storage must not use public ingress or shared keys during bootstrap."
  }
  assert {
    condition     = length(module.identity) == 1 && length(module.storage) == 1 && length(module.vault) == 1 && length(module.storage_endpoint) == 1 && length(module.vault_endpoint) == 1
    error_message = "Expected composed identities, storage, vault and endpoints."
  }
  assert {
    condition     = output.composition_contract.dependencies["storage.host"].managed_here && output.composition_contract.dependencies["storage.host"].owner == var.owner && output.composition_contract.private_connections["storage.host.blob"].resource_reference == "storage.host" && !output.composition_contract.network_foundation_managed_here
    error_message = "Expose the actual storage owner and endpoint edge without claiming network ownership."
  }
}
run "reuse" {
  command = plan
  variables {
    identities       = { app = { mode = "existing", name = "example-identity", existing_resource_group_name = "example", existing_owner = "spoke" } }
    storage_accounts = { host = { mode = "existing", name = "examplehost", existing_resource_group_name = "example", existing_owner = "spoke" } }
    key_vaults       = { app = { mode = "existing", name = "example-vault", existing_resource_group_name = "example", existing_owner = "spoke" } }
  }
  assert {
    condition     = length(module.identity) == 0 && length(module.storage) == 0 && length(module.vault) == 0 && length(module.storage_endpoint) == 0
    error_message = "Reuse must not declare existing resources or endpoints for management."
  }
  assert {
    condition     = output.composition_contract.dependencies["storage.host"].owner == "spoke" && !output.composition_contract.dependencies["storage.host"].managed_here && length(output.composition_contract.private_connections) == 0 && !output.composition_contract.private_dns_zone_groups_managed_here
    error_message = "Reuse must expose its original owner with no owned endpoint/DNS group."
  }
}
run "reject_missing_existing_owner" {
  command = plan
  variables { identities = { app = { mode = "existing", name = "example-identity" } } }
  expect_failures = [var.identities]
}
run "reject_unconnected_new_storage" {
  command = plan
  variables { storage_accounts = { host = { mode = "create", name = "examplehost" } } }
  expect_failures = [var.storage_accounts]
}

run "disabled_dependencies_do_nothing" {
  command = plan
  variables {
    identities           = { off = { enabled = false, mode = "create", name = "off" } }
    storage_accounts     = { off = { enabled = false, mode = "create", name = "off" } }
    key_vaults           = { off = { enabled = false, mode = "existing", name = "off" } }
    configuration_stores = { off = { enabled = false, mode = "create", name = "off" } }
  }
  assert {
    condition     = length(module.identity) + length(module.storage) + length(module.vault) + length(module.configuration) + length(data.azurerm_key_vault.existing) + length(module.diagnostics) == 0
    error_message = "Disabled dependencies must create neither Azure resources nor lookups/diagnostics."
  }
  assert {
    condition     = length(output.composition_contract.dependencies) == 0 && length(output.composition_contract.private_connections) == 0 && length(output.composition_contract.role_assignments) == 0
    error_message = "Disabled entries must not leak phantom dependencies into the ownership contract."
  }
}
run "private_configuration_store" {
  command = plan
  variables {
    configuration_stores = {
      app = {
        mode = "create"
        name = "example-config"
        private_endpoint = {
          name                = "config-pe"
          subnet_id           = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Network/virtualNetworks/example/subnets/endpoints"
          private_dns_zone_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Network/privateDnsZones/privatelink.azconfig.io"
        }
      }
    }
  }
  assert {
    condition     = length(module.configuration) == 1 && length(module.configuration_endpoint) == 1
    error_message = "Configuration store must compose its private endpoint."
  }
}
run "reuse_configuration_store" {
  command = plan
  variables {
    configuration_stores = { app = { mode = "existing", name = "shared", existing_owner = "spoke", existing_resource_group_name = "example" } }
  }
  assert {
    condition     = length(module.configuration) == 0 && length(module.configuration_endpoint) == 0 && length(module.diagnostics) == 0
    error_message = "Reuse must remain read-only."
  }
}
run "scoped_application_access" {
  command = plan
  variables {
    identities       = { app = { mode = "existing", name = "example-identity", existing_owner = "identity-workspace", existing_resource_group_name = "example" } }
    storage_accounts = { data = { mode = "existing", name = "examplehost", existing_owner = "spoke", existing_resource_group_name = "example", manage_access = true } }
    access_bindings  = { read = { identity_key = "app", resource_type = "storage", resource_key = "data", role = "Storage Blob Data Reader" } }
  }
  assert {
    condition     = length(azurerm_role_assignment.application) == 1 && length(module.storage) == 0
    error_message = "Delegated access may be owned here without taking over the shared account."
  }
  assert {
    condition     = output.composition_contract.role_assignments["read"].writer == var.owner && output.composition_contract.role_assignments["read"].resource_reference == "storage.data" && output.composition_contract.dependencies["storage.data"].owner == "spoke"
    error_message = "A delegated role writer must not become the owner of its reused service."
  }
}
run "reject_unapproved_shared_access" {
  command = plan
  variables {
    identities       = { app = { mode = "existing", name = "example-identity", existing_owner = "identity-workspace", existing_resource_group_name = "example" } }
    storage_accounts = { data = { mode = "existing", name = "examplehost", existing_owner = "spoke", existing_resource_group_name = "example" } }
    access_bindings  = { read = { identity_key = "app", resource_type = "storage", resource_key = "data", role = "Storage Blob Data Reader" } }
  }
  expect_failures = [terraform_data.access_contract]
}
run "reject_administrative_access" {
  command = plan
  variables {
    access_bindings = { bad = { enabled = true, identity_key = "off", resource_type = "vault", resource_key = "off", role = "Owner" } }
  }
  expect_failures = [var.access_bindings]
}
run "reject_duplicate_resource_ownership" {
  command = plan
  variables {
    identities = { one = { mode = "create", name = "same" }, two = { mode = "create", name = "same" } }
  }
  expect_failures = [terraform_data.ownership_contract]
}
run "private_blob_containers" {
  command = plan
  variables {
    storage_accounts = { data = {
      mode              = "create"
      name              = "exampledata"
      containers        = ["documents", "artifacts"]
      private_endpoints = { blob = { name = "blob-pe", subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Network/virtualNetworks/example/subnets/endpoints", private_dns_zone_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Network/privateDnsZones/privatelink.blob.core.windows.net" } }
    } }
  }
  assert {
    condition     = length(azapi_resource.container) == 2
    error_message = "Declared private containers must be created through ARM without data-plane bootstrap."
  }
}

run "optional_application_telemetry_stays_off_for_existing_callers" {
  command = plan
  assert {
    condition     = length(module.application_observability) == 0 && output.application_insights == null
    error_message = "Existing callers must not acquire a second telemetry resource or owner."
  }
}
run "application_owned_insights_with_approved_defaults" {
  command = plan
  variables {
    tags = {
      application         = "Orders"
      owner               = "orders-team"
      source_repo         = "ado://Compeer/orders-app-infrastructure"
      created_on          = "2026-12-10"
      criticality_tier    = "tier-2"
      data_classification = "internal"
      lifecycle_state     = "active"
      cost_center         = "1000"
      gl_category         = "cloud-infrastructure"
      dr_tier             = "silver"
    }
    monitoring = {
      diagnostics_owner          = "policy"
      log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.OperationalInsights/workspaces/central"
      application_insights = {
        enabled                     = true
        naming                      = { appcode = "orders", domain = "internal-apps", environment = "dev" }
        private_link_ready          = true
        entra_instrumentation_ready = true
        sampling_percentage         = 25
        daily_data_cap_gb           = 10
      }
    }
  }
  assert {
    condition     = length(module.application_observability) == 1 && output.application_insights.managed_here && output.application_insights.owner == var.owner && output.application_insights.workspace_id == var.monitoring.log_analytics_workspace_id
    error_message = "Application telemetry must belong to this workload state and the approved central LAW."
  }
  assert {
    condition     = !output.application_insights.private_connectivity_managed_here && !output.application_insights.instrumentation_managed_here
    error_message = "Creation must not claim central AMPLS ownership or successful runtime instrumentation."
  }
}
