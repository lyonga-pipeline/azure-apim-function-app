locals {
  tags    = merge(var.tags, { TerraformOwner = var.owner })
  plan_id = var.plan.mode == "create" ? module.plan[0].id : data.azurerm_service_plan.existing[0].id
  app_id  = var.os_type == "Windows" ? module.windows[0].id : module.linux[0].id
  site_config = {
    always_on                         = true
    minimum_tls_version               = "1.2"
    scm_minimum_tls_version           = "1.2"
    ftps_state                        = "Disabled"
    http2_enabled                     = true
    remote_debugging_enabled          = false
    use_32_bit_worker                 = false
    health_check_path                 = var.runtime.health_check_path
    health_check_eviction_time_in_min = var.runtime.health_check_eviction_time_in_min
    vnet_route_all_enabled            = var.runtime.route_all_enabled
  }
  telemetry_settings = var.monitoring.application_insights.enabled ? merge({
    APPLICATIONINSIGHTS_CONNECTION_STRING = module.application_observability[0].connection_string
    }, module.application_observability[0].authentication_string == null ? {} : {
    APPLICATIONINSIGHTS_AUTHENTICATION_STRING = module.application_observability[0].authentication_string
    }) : var.monitoring.application_insights_connection_string == null ? {} : {
    APPLICATIONINSIGHTS_CONNECTION_STRING = var.monitoring.application_insights_connection_string
  }
  settings = merge(var.application_settings, local.telemetry_settings)
}
data "azurerm_service_plan" "existing" {
  count               = var.plan.mode == "existing" ? 1 : 0
  name                = var.plan.name
  resource_group_name = var.plan.existing_resource_group_name
}
resource "terraform_data" "contract" {
  lifecycle {
    precondition {
      condition     = !var.plan.zone_balancing_enabled || var.plan.worker_count >= 2
      error_message = "Zone-redundant Web App hosting needs at least two plan workers; confirm regional/SKU availability with the plan owner."
    }
    precondition {
      condition     = startswith(var.runtime.health_check_path, "/") && var.runtime.health_check_eviction_time_in_min >= 2 && var.runtime.health_check_eviction_time_in_min <= 10 && floor(var.runtime.health_check_eviction_time_in_min) == var.runtime.health_check_eviction_time_in_min
      error_message = "Use an application health path and an integral health-check eviction setting from 2 to 10 minutes; this is not an end-to-end RTO."
    }
    precondition {
      condition     = var.os_type == "Linux" || var.runtime.stack != "python"
      error_message = "The Python profile requires Linux."
    }
    precondition {
      condition = var.plan.mode == "create" ? true : (
        data.azurerm_service_plan.existing[0].os_type == var.os_type &&
        contains(["P0v3", "P1v3", "P2v3", "P3v3"], data.azurerm_service_plan.existing[0].sku_name) &&
        lower(replace(data.azurerm_service_plan.existing[0].location, " ", "")) == lower(replace(var.location, " ", ""))
      )
      error_message = "Existing plan must match the application OS, Premium v3 baseline and region."
    }
    precondition {
      condition     = var.integration_subnet_id != var.private_endpoint.subnet_id && trimspace(var.identity.owner) != "" && trimspace(var.owner) != ""
      error_message = "Separate integration and endpoint subnets; identify application and identity owners."
    }
  }
}
module "plan" {
  source                 = "../../../modules/terraform-azurerm-compeer-service-plan"
  count                  = var.plan.mode == "create" ? 1 : 0
  name                   = var.plan.name
  resource_group_name    = var.resource_group_name
  location               = var.location
  os_type                = var.os_type
  sku_name               = var.plan.sku_name
  worker_count           = var.plan.worker_count
  zone_balancing_enabled = var.plan.zone_balancing_enabled
  tags                   = local.tags
}
module "windows" {
  source                                         = "../../../modules/terraform-azurerm-compeer-windows-web-app"
  count                                          = var.os_type == "Windows" ? 1 : 0
  name                                           = var.name
  resource_group_name                            = var.resource_group_name
  location                                       = var.location
  service_plan_id                                = local.plan_id
  public_network_access_enabled                  = false
  https_only                                     = true
  ftp_publish_basic_authentication_enabled       = false
  webdeploy_publish_basic_authentication_enabled = false
  virtual_network_subnet_id                      = var.integration_subnet_id
  key_vault_reference_identity_id                = var.identity.id
  identity                                       = [{ type = "UserAssigned", identity_ids = [var.identity.id] }]
  app_settings                                   = local.settings
  site_config = [merge(local.site_config, {
    application_stack = {
      current_stack  = var.runtime.stack
      dotnet_version = var.runtime.stack == "dotnet" ? "v${var.runtime.dotnet_version}" : null
      node_version   = var.runtime.stack == "node" ? var.runtime.node_version : null
    }
  })]
  tags       = local.tags
  depends_on = [terraform_data.contract]
}
module "linux" {
  source                                         = "../../../modules/terraform-azurerm-compeer-linux-web-app"
  count                                          = var.os_type == "Linux" ? 1 : 0
  name                                           = var.name
  resource_group_name                            = var.resource_group_name
  location                                       = var.location
  service_plan_id                                = local.plan_id
  public_network_access_enabled                  = false
  https_only                                     = true
  ftp_publish_basic_authentication_enabled       = false
  webdeploy_publish_basic_authentication_enabled = false
  virtual_network_subnet_id                      = var.integration_subnet_id
  key_vault_reference_identity_id                = var.identity.id
  identity                                       = { type = "UserAssigned", identity_ids = [var.identity.id] }
  app_settings                                   = local.settings
  site_config = [merge(local.site_config, {
    application_stack = [{
      dotnet_version = var.runtime.stack == "dotnet" ? var.runtime.dotnet_version : null
      node_version   = var.runtime.stack == "node" ? var.runtime.node_version : null
      python_version = var.runtime.stack == "python" ? var.runtime.python_version : null
    }]
  })]
  tags       = local.tags
  depends_on = [terraform_data.contract]
}
module "endpoint" {
  source              = "../../../modules/terraform-azurerm-compeer-private-endpoint"
  name                = var.private_endpoint.name
  resource_group_name = var.resource_group_name
  location            = var.location
  subnet_id           = var.private_endpoint.subnet_id
  private_service_connections = [{
    name                           = var.private_endpoint.name
    is_manual_connection           = false
    private_connection_resource_id = local.app_id
    subresource_names              = ["sites"]
  }]
  private_dns_zone_group = [{ name = "default", private_dns_zone_ids = [var.private_endpoint.private_dns_zone_id] }]
  tags                   = local.tags
}
module "diagnostics" {
  source                     = "../../../modules/terraform-azurerm-compeer-diagnostic-settings"
  count                      = var.monitoring.diagnostics_owner == "terraform" ? 1 : 0
  name                       = "central-law"
  target_resource_id         = local.app_id
  log_analytics_workspace_id = var.monitoring.log_analytics_workspace_id
  logs                       = { all = { category_group = "allLogs" } }
  metrics                    = { all = { category = "AllMetrics" } }
}
