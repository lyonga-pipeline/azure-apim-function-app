locals {
  create         = var.configuration.enabled && var.configuration.mode == "create"
  govern_tags    = var.configuration.enabled && (local.create || var.configuration.alerts.enabled)
  component_id   = !var.configuration.enabled ? null : local.create ? module.component[0].id : data.azurerm_application_insights.existing[0].id
  component_name = !var.configuration.enabled ? null : local.create ? module.component[0].name : data.azurerm_application_insights.existing[0].name
  connection     = !var.configuration.enabled ? null : local.create ? module.component[0].application_insights_connection_string : data.azurerm_application_insights.existing[0].connection_string
  resource_tags  = merge(local.govern_tags ? module.tags[0].tags : var.tags, { TerraformOwner = var.owner, TelemetryOwner = var.owner })
  publisher_ids  = merge(var.configuration.publisher_principal_ids, var.publishers)
  manage_access  = var.configuration.enabled && var.configuration.manage_telemetry_access && (local.create || var.configuration.manage_existing_telemetry_access)
}
module "naming" {
  count       = local.govern_tags ? 1 : 0
  source      = "../../../modules/terraform-azurerm-compeer-naming"
  scope       = "workload"
  region      = var.location
  appcode     = try(var.configuration.naming.appcode, null)
  domain      = try(var.configuration.naming.domain, null)
  environment = try(var.configuration.naming.environment, null)
}
module "tags" {
  count                 = local.govern_tags ? 1 : 0
  source                = "../../../modules/terraform-azurerm-compeer-platform-tags"
  appcode               = try(var.configuration.naming.appcode, null)
  environment           = try(var.configuration.naming.environment, null)
  application           = lookup(var.tags, "application", null)
  owner                 = lookup(var.tags, "owner", null)
  source_repo           = lookup(var.tags, "source_repo", null)
  created_on            = lookup(var.tags, "created_on", null)
  criticality_tier      = lookup(var.tags, "criticality_tier", null)
  data_classification   = lookup(var.tags, "data_classification", null)
  lifecycle_state       = lookup(var.tags, "lifecycle_state", null)
  cost_center           = lookup(var.tags, "cost_center", null)
  gl_category           = lookup(var.tags, "gl_category", null)
  dr_tier               = lookup(var.tags, "dr_tier", null)
  application_component = "observability"
  modified_on           = lookup(var.tags, "modified_on", null)
  expiration_date       = lookup(var.tags, "expiration_date", null)
  additional_tags       = { for key, value in var.tags : key => value if !contains(["environment", "application", "appcode", "owner", "source_repo", "created_on", "criticality_tier", "data_classification", "lifecycle_state", "cost_center", "gl_category", "application_component", "modified_on", "created_by", "dr_tier", "expiration_date"], key) }
}
data "azurerm_application_insights" "existing" {
  count               = var.configuration.enabled && !local.create ? 1 : 0
  name                = basename(var.configuration.existing.id)
  resource_group_name = split("/", var.configuration.existing.id)[4]
}
resource "terraform_data" "contract" {
  count = var.configuration.enabled ? 1 : 0
  lifecycle {
    precondition {
      condition = local.create ? true : (
        lower(data.azurerm_application_insights.existing[0].id) == lower(var.configuration.existing.id) &&
        try(lower(data.azurerm_application_insights.existing[0].workspace_id) == lower(var.log_analytics_workspace_id), false)
      )
      error_message = "Reused Application Insights must match its declared ID and approved central LAW; reuse never adopts or reconfigures it."
    }
    precondition {
      condition     = local.govern_tags ? length(module.tags[0].missing_mandatory) == 0 : true
      error_message = "New telemetry resources require the mandatory centrally governed application tags."
    }
    precondition {
      condition     = trimspace(var.owner) != "" && alltrue([for id in values(local.publisher_ids) : can(regex("(?i)^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", id))])
      error_message = "Identify the owning application workspace and valid runtime publisher principal IDs."
    }
    precondition {
      condition     = !local.manage_access || length(distinct([for id in values(local.publisher_ids) : try(lower(id), "")])) == length(local.publisher_ids)
      error_message = "Each managed telemetry publisher principal must appear once; duplicate keys for the same principal would create conflicting Azure role assignments."
    }
    precondition {
      condition     = alltrue([for key in setintersection(toset(keys(var.publishers)), toset(keys(var.configuration.publisher_principal_ids))) : try(lower(var.publishers[key]), "") == try(lower(var.configuration.publisher_principal_ids[key]), "")])
      error_message = "Explicit publisher IDs must not replace a composition-resolved runtime identity under the same key."
    }
    precondition {
      condition     = alltrue([for key in var.configuration.telemetry_identity_keys : contains(keys(var.publishers), key)])
      error_message = "Telemetry identity keys must resolve through the parent composition. Select declared identities in resource-services; other hosts use explicit publisher_principal_ids or their automatically wired runtime identity."
    }
    precondition {
      condition     = !var.configuration.alerts.enabled || lookup({ PT1M = 1, PT5M = 5, PT15M = 15, PT30M = 30, PT1H = 60, PT6H = 360, PT12H = 720, P1D = 1440 }, var.configuration.alerts.window_size, 0) >= lookup({ PT1M = 1, PT5M = 5, PT15M = 15, PT30M = 30, PT1H = 60 }, var.configuration.alerts.frequency, 1)
      error_message = "Alert evaluation windows must not be shorter than their frequency."
    }
  }
}
module "component" {
  count                                 = local.create ? 1 : 0
  source                                = "../../../modules/terraform-azurerm-compeer-application-insights"
  name                                  = "${module.naming[0].stem}-appi"
  location                              = var.location
  resource_group_name                   = var.resource_group_name
  workspace_id                          = var.log_analytics_workspace_id
  application_type                      = "web"
  sampling_percentage                   = var.configuration.sampling_percentage
  daily_data_cap_in_gb                  = var.configuration.daily_data_cap_gb
  daily_data_cap_notifications_disabled = false
  disable_ip_masking                    = false
  local_authentication_disabled         = !var.configuration.local_authentication_enabled
  internet_ingestion_enabled            = var.configuration.internet_ingestion_enabled
  internet_query_enabled                = var.configuration.internet_query_enabled
  retention_in_days                     = 90
  tags                                  = local.resource_tags
  depends_on                            = [terraform_data.contract]
}
resource "azurerm_role_assignment" "publisher" {
  for_each             = local.manage_access ? local.publisher_ids : {}
  scope                = local.component_id
  role_definition_name = "Monitoring Metrics Publisher"
  principal_id         = each.value
  principal_type       = "ServicePrincipal"
  depends_on           = [terraform_data.contract]
}
module "failed_requests" {
  count               = var.configuration.enabled && var.configuration.alerts.enabled ? 1 : 0
  source              = "../../../modules/terraform-azurerm-compeer-monitor-metric-alert"
  name                = "${module.naming[0].stem}-failed-requests"
  resource_group_name = var.resource_group_name
  scopes              = [local.component_id]
  severity            = var.configuration.alerts.severity
  frequency           = var.configuration.alerts.frequency
  window_size         = var.configuration.alerts.window_size
  description         = "Application-owned failed-request threshold alert routed through existing enterprise action groups."
  criteria = {
    failed_requests = {
      metric_namespace = "Microsoft.Insights/components"
      metric_name      = "requests/failed"
      aggregation      = "Count"
      operator         = "GreaterThanOrEqual"
      threshold        = var.configuration.alerts.threshold
    }
  }
  actions    = { for id in var.configuration.alerts.action_group_ids : id => { action_group_id = id } }
  tags       = local.resource_tags
  depends_on = [terraform_data.contract]
}
