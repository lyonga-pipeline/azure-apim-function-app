module "application_observability" {
  source                     = "../../modules/application-observability"
  count                      = var.monitoring.application_insights.enabled ? 1 : 0
  configuration              = var.monitoring.application_insights
  location                   = var.location
  resource_group_name        = split("/", var.resource_group_id)[4]
  owner                      = var.owner
  log_analytics_workspace_id = var.monitoring.log_analytics_workspace_id
  tags                       = var.tags
}
output "application_insights" {
  description = "Application-scoped telemetry contract. Existing components remain with their current owner."
  value       = var.monitoring.application_insights.enabled ? module.application_observability[0].application_insights : null
}
