locals {
  tags    = merge(var.tags, { TerraformOwner = var.owner })
  plan_id = var.plan.mode == "create" ? module.plan[0].id : data.azurerm_service_plan.existing[0].id
}
data "azurerm_storage_account" "host" {
  name                = var.host_storage.name
  resource_group_name = var.host_storage.resource_group_name
}
data "azurerm_user_assigned_identity" "app" {
  name                = element(reverse(split("/", var.identity.id)), 0)
  resource_group_name = split("/", var.identity.id)[4]
}
data "azurerm_service_plan" "existing" {
  count               = var.plan.mode == "existing" ? 1 : 0
  name                = var.plan.name
  resource_group_name = var.plan.existing_resource_group_name
}
data "azurerm_subnet" "integration" {
  name                 = element(reverse(split("/", var.integration_subnet_id)), 0)
  virtual_network_name = split("/", var.integration_subnet_id)[8]
  resource_group_name  = split("/", var.integration_subnet_id)[4]
}
resource "terraform_data" "contract" {
  lifecycle {
    precondition {
      condition = (data.azurerm_storage_account.host.id == var.host_storage.id &&
        data.azurerm_storage_account.host.account_kind == "StorageV2" &&
      data.azurerm_storage_account.host.account_tier == "Standard")
      error_message = "Host storage must match the contract and be Standard StorageV2."
    }
    precondition {
      condition = (data.azurerm_user_assigned_identity.app.id == var.identity.id &&
        data.azurerm_user_assigned_identity.app.client_id == var.identity.client_id &&
      data.azurerm_user_assigned_identity.app.principal_id == var.identity.principal_id)
      error_message = "Identity contract does not match Azure."
    }
    precondition {
      condition = var.plan.mode == "create" ? true : (
        data.azurerm_service_plan.existing[0].os_type == "Windows" &&
        contains(["P0v3", "P1v3", "P2v3", "P3v3"], data.azurerm_service_plan.existing[0].sku_name) &&
        lower(replace(data.azurerm_service_plan.existing[0].location, " ", "")) == lower(replace(var.location, " ", ""))
      )
      error_message = "Existing plan must be dedicated Windows Premium v3 in the application region."
    }
    precondition {
      condition     = data.azurerm_subnet.integration.id == var.integration_subnet_id && (var.private_endpoint.mode != "create" || var.integration_subnet_id != var.private_endpoint.subnet_id)
      error_message = "Integration subnet must match Azure and be distinct from the private endpoint subnet."
    }
    precondition {
      condition     = trimspace(var.host_storage.owner) != "" && trimspace(var.identity.owner) != ""
      error_message = "Consumed resource contracts must name their owners."
    }
  }
}
module "plan" {
  source                 = "../../../modules/terraform-azurerm-compeer-service-plan"
  count                  = var.plan.mode == "create" ? 1 : 0
  name                   = var.plan.name
  location               = var.location
  resource_group_name    = var.resource_group_name
  os_type                = "Windows"
  sku_name               = var.plan.sku_name
  worker_count           = var.plan.worker_count
  zone_balancing_enabled = var.plan.zone_balancing_enabled
  tags                   = local.tags
}
resource "azurerm_role_assignment" "host" {
  for_each             = var.host_rbac_owner == "terraform" ? toset(["Storage Blob Data Owner", "Storage Queue Data Contributor", "Storage Table Data Contributor"]) : toset([])
  scope                = var.host_storage.id
  role_definition_name = each.key
  principal_id         = var.identity.principal_id
  principal_type       = "ServicePrincipal"
}
module "function" {
  source                                         = "../../../modules/terraform-azurerm-compeer-windows-function-app"
  name                                           = var.name
  location                                       = var.location
  resource_group_name                            = var.resource_group_name
  service_plan_id                                = local.plan_id
  storage_account_name                           = var.host_storage.name
  storage_uses_managed_identity                  = true
  content_share_force_disabled                   = true
  key_vault_reference_identity_id                = var.identity.id
  public_network_access_enabled                  = false
  https_only                                     = true
  ftp_publish_basic_authentication_enabled       = false
  webdeploy_publish_basic_authentication_enabled = false
  virtual_network_subnet_id                      = var.integration_subnet_id
  identity                                       = [{ type = "UserAssigned", identity_ids = [var.identity.id] }]
  app_settings = merge(var.application_settings, {
    FUNCTIONS_WORKER_RUNTIME         = "dotnet-isolated"
    AzureWebJobsStorage__accountName = var.host_storage.name
    AzureWebJobsStorage__credential  = "managedidentity"
    AzureWebJobsStorage__clientId    = var.identity.client_id
    }, var.monitoring.application_insights.enabled && !var.monitoring.application_insights.local_authentication_enabled ? {
    APPLICATIONINSIGHTS_AUTHENTICATION_STRING = module.application_observability[0].authentication_string
  } : {})
  site_config = [{
    always_on                              = true
    ftps_state                             = "Disabled"
    minimum_tls_version                    = "1.2"
    scm_minimum_tls_version                = "1.2"
    http2_enabled                          = true
    remote_debugging_enabled               = false
    use_32_bit_worker                      = false
    vnet_route_all_enabled                 = var.runtime.route_all_enabled
    health_check_path                      = var.runtime.health_check_path
    health_check_eviction_time_in_min      = var.runtime.health_check_eviction_time_in_min
    application_insights_connection_string = var.monitoring.application_insights.enabled ? module.application_observability[0].connection_string : var.monitoring.application_insights_connection_string
    application_stack                      = { dotnet_version = var.runtime.dotnet_version, use_dotnet_isolated_runtime = true }
  }]
  tags       = local.tags
  depends_on = [terraform_data.contract, azurerm_role_assignment.host]
}
module "endpoint" {
  source              = "../../../modules/terraform-azurerm-compeer-private-endpoint"
  count               = var.private_endpoint.mode == "create" ? 1 : 0
  name                = var.private_endpoint.name
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.private_endpoint.subnet_id
  private_service_connections = [{
    name                           = var.private_endpoint.name
    is_manual_connection           = false
    private_connection_resource_id = module.function.id
    subresource_names              = ["sites"]
  }]
  private_dns_zone_group = [{ name = "default", private_dns_zone_ids = [var.private_endpoint.private_dns_zone_id] }]
  tags                   = local.tags
}
module "diagnostics" {
  source                     = "../../../modules/terraform-azurerm-compeer-diagnostic-settings"
  count                      = var.monitoring.diagnostics_owner == "terraform" ? 1 : 0
  name                       = "central-law"
  target_resource_id         = module.function.id
  log_analytics_workspace_id = var.monitoring.log_analytics_workspace_id
  logs                       = { all = { category_group = "allLogs" } }
  metrics                    = { all = { category = "AllMetrics" } }
}
