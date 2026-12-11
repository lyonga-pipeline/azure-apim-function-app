mock_provider "azapi" {}
run "one_application_owned_telemetry_component" {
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
      log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.OperationalInsights/workspaces/central"
      diagnostics_owner          = "terraform"
      application_insights = {
        enabled                     = true
        naming                      = { appcode = "orders", domain = "internal-apps", environment = "dev" }
        private_link_ready          = true
        entra_instrumentation_ready = true
      }
    }
    application = {
      name                            = "example-function"
      plan_name                       = "example-plan"
      host_storage_key                = "host"
      identity_key                    = "app"
      integration_subnet_id           = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Network/virtualNetworks/example/subnets/integration"
      private_endpoint_name           = "example-function-pe"
      private_endpoint_subnet_id      = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Network/virtualNetworks/example/subnets/endpoints"
      app_service_private_dns_zone_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Network/privateDnsZones/privatelink.azurewebsites.net"
    }
  }
  assert {
    condition     = output.application_insights.managed_here && output.application_insights.owner == var.owner && module.services.application_insights == null
    error_message = "Only the application layer should own telemetry; dependency composition must not create a duplicate component."
  }
}
mock_provider "azurerm" {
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
  # Dummy deployment values. Replace with approved subscription, network and workspace contracts.
  subscription_id      = "00000000-0000-0000-0000-000000000000"
  deployment_tenant_id = "00000000-0000-0000-0000-000000000001"
  location             = "centralus"
  owner                = "example-application-workspace"
  tags                 = { Application = "example", Environment = "nonprod" }
  resource_group_name  = "example"
  tenant_id            = "00000000-0000-0000-0000-000000000001"
  identities           = { app = { mode = "create", name = "example-identity" } }
  storage_accounts = {
    host = {
      mode = "create"
      name = "examplehost"
      private_endpoints = {
        blob  = { name = "host-blob-pe", subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Network/virtualNetworks/example/subnets/endpoints", private_dns_zone_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Network/privateDnsZones/privatelink.blob.core.windows.net" }
        queue = { name = "host-queue-pe", subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Network/virtualNetworks/example/subnets/endpoints", private_dns_zone_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Network/privateDnsZones/privatelink.queue.core.windows.net" }
        table = { name = "host-table-pe", subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Network/virtualNetworks/example/subnets/endpoints", private_dns_zone_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Network/privateDnsZones/privatelink.table.core.windows.net" }
      }
    }
  }
  key_vaults = {
    app = {
      mode             = "create"
      name             = "example-app-vault"
      private_endpoint = { name = "vault-pe", subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Network/virtualNetworks/example/subnets/endpoints", private_dns_zone_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Network/privateDnsZones/privatelink.vaultcore.azure.net" }
    }
  }
  monitoring = { log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.OperationalInsights/workspaces/central", diagnostics_owner = "terraform" }

  application = {
    name                                   = "example-function"
    plan_name                              = "example-plan"
    host_storage_key                       = "host"
    identity_key                           = "app"
    integration_subnet_id                  = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Network/virtualNetworks/example/subnets/integration"
    private_endpoint_name                  = "example-function-pe"
    private_endpoint_subnet_id             = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Network/virtualNetworks/example/subnets/endpoints"
    app_service_private_dns_zone_id        = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Network/privateDnsZones/privatelink.azurewebsites.net"
    application_insights_connection_string = "InstrumentationKey=00000000-0000-0000-0000-000000000004"
  }
}
run "same_root_composition" {
  command = plan
  assert {
    condition     = output.composition_contract.host.role_assignments.writer_workspace == var.owner && output.composition_contract.hosting_plan.managed_here && output.services.composition_contract.dependencies["storage.host"].managed_here && length(output.services.private_endpoint_ids) == 4
    error_message = "The stack must expose host, dependency and endpoint ownership without flattening their lifecycles."
  }
}

run "reject_duplicate_host_queue_role" {
  command = plan
  variables {
    access_bindings = { duplicate = { identity_key = "app", resource_type = "storage", resource_key = "host", role = "Storage Queue Data Contributor" } }
  }
  expect_failures = [terraform_data.composition_contract]
}
run "reject_duplicate_host_table_role" {
  command = plan
  variables {
    access_bindings = { duplicate = { identity_key = "app", resource_type = "storage", resource_key = "host", role = "Storage Table Data Contributor" } }
  }
  expect_failures = [terraform_data.composition_contract]
}
run "allow_distinct_application_data_role" {
  command = plan
  variables {
    access_bindings = { read = { identity_key = "app", resource_type = "storage", resource_key = "host", role = "Storage Blob Data Reader" } }
  }
  assert {
    condition     = length(output.services.access_binding_ids) == 1
    error_message = "Separate application data grants must remain available."
  }
}
run "external_host_roles_are_not_created_here" {
  command = plan
  variables { host_rbac_owner = "external" }
  assert {
    condition     = length(output.composition_contract.host.role_assignments.ids) == 0 && output.composition_contract.host.role_assignments.writer_workspace == null && output.composition_contract.host.role_assignments.external_writer_evidence_required
    error_message = "External authorization must not gain a second writer or a fabricated workspace owner."
  }
}
run "reused_plan_keeps_its_owner" {
  command = plan
  variables {
    hosting_plan = { mode = "existing", name = "shared", existing_resource_group_name = "example", existing_owner = "shared-hosting-workspace" }
  }
  assert {
    condition     = !output.composition_contract.hosting_plan.managed_here && output.composition_contract.hosting_plan.owner == "shared-hosting-workspace"
    error_message = "App hosting-plan reuse must not imply ownership transfer."
  }
}
run "new_host_storage_needs_all_host_service_paths" {
  command = plan
  variables {
    storage_accounts = { host = {
      mode              = "create"
      name              = "examplehost"
      private_endpoints = { blob = { name = "blob-pe", subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Network/virtualNetworks/example/subnets/endpoints", private_dns_zone_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Network/privateDnsZones/privatelink.blob.core.windows.net" } }
    } }
  }
  expect_failures = [terraform_data.composition_contract]
}
