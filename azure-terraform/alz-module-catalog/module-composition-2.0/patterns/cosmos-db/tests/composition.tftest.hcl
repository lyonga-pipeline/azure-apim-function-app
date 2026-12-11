mock_provider "azurerm" {
  mock_resource "azurerm_cosmosdb_account" { defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.DocumentDB/databaseAccounts/example" } }
}
run "primary_region_must_match_account_location" {
  command = plan
  variables { location = "eastus2" }
  expect_failures = [terraform_data.region_contract]
}
run "reject_region_alias_duplicates" {
  command = plan
  variables {
    account = {
      name             = "example-prod-cosmos"
      regions          = [{ location = "Central US" }, { location = "centralus" }]
      private_endpoint = { name = "example-cosmos-pe", subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Network/virtualNetworks/spoke/subnets/endpoints", private_dns_zone_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Network/privateDnsZones/privatelink.documents.azure.com" }
    }
  }
  expect_failures = [terraform_data.region_contract]
}
variables {
  location            = "centralus"
  resource_group_name = "example"
  owner               = "application-infrastructure-workspace"
  monitoring = {
    log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.OperationalInsights/workspaces/central"
    diagnostics_owner          = "terraform"
  }
  account = {
    name    = "example-prod-cosmos"
    regions = [{ location = "centralus" }, { location = "eastus2" }]
    private_endpoint = {
      name                = "example-cosmos-pe"
      subnet_id           = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Network/virtualNetworks/spoke/subnets/endpoints"
      private_dns_zone_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Network/privateDnsZones/privatelink.documents.azure.com"
    }
  }
  databases = {
    orders = {
      name       = "orders"
      containers = { orders = { name = "orders", partition_key_paths = ["/tenantId"] } }
    }
  }
  access = { application = { principal_id = "00000000-0000-0000-0000-000000000003", role = "contributor" } }
}
run "secure_baseline" {
  command = plan
  assert {
    condition     = !azurerm_cosmosdb_account.this.public_network_access_enabled && !azurerm_cosmosdb_account.this.local_authentication_enabled && azurerm_cosmosdb_account.this.automatic_failover_enabled && length(azurerm_cosmosdb_sql_container.this) == 1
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
  variables { access = { bad = { principal_id = "00000000-0000-0000-0000-000000000002", role = "Owner" } } }
  expect_failures = [var.access]
}
