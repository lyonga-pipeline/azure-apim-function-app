mock_provider "azurerm" {
  mock_resource "azurerm_postgresql_flexible_server" { defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.DBforPostgreSQL/flexibleServers/example" } }
}
variables {
  location            = "centralus"
  resource_group_name = "example"
  owner               = "application-infrastructure-workspace"
  monitoring = {
    log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.OperationalInsights/workspaces/central"
    diagnostics_owner          = "terraform"
  }
  server = {
    name                    = "example-prod-pg"
    version                 = "16"
    sku_name                = "GP_Standard_D2s_v3"
    delegated_subnet_id     = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Network/virtualNetworks/spoke/subnets/postgres"
    private_dns_zone_id     = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Network/privateDnsZones/example.postgres.database.azure.com"
    tenant_id               = "00000000-0000-0000-0000-000000000001"
    administrator_object_id = "00000000-0000-0000-0000-000000000002"
    administrator_name      = "approved-database-admins"
    primary_zone            = "1"
    standby_zone            = "2"
    maintenance             = { day_of_week = 0, start_hour = 3 }
  }
  databases = { orders = { name = "orders" } }
}
run "secure_baseline" {
  command = plan
  assert {
    condition     = !azurerm_postgresql_flexible_server.this.public_network_access_enabled && !azurerm_postgresql_flexible_server.this.authentication[0].password_auth_enabled && azurerm_postgresql_flexible_server.this.high_availability[0].mode == "ZoneRedundant"
    error_message = "The secure baseline or composed child resources changed."
  }
}
run "policy_diagnostics" {
  command = plan
  variables { monitoring = { log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.OperationalInsights/workspaces/central", diagnostics_owner = "policy" } }
  assert {
    condition     = length(module.diagnostics) == 0
    error_message = "Terraform must not compete with policy diagnostic ownership."
  }
}
run "contract_edge_case" {
  command = plan
  variables { databases = {} }
  assert {
    condition     = length(azurerm_postgresql_flexible_server_database.this) == 0
    error_message = "Server-only onboarding must not silently create application databases."
  }
}
run "reject_diagnostic_dual_writer" {
  command = plan
  variables { monitoring = { log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.OperationalInsights/workspaces/central", diagnostics_owner = "both" } }
  expect_failures = [var.monitoring]
}
