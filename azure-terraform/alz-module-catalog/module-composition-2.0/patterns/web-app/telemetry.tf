module "application_observability" {
  source                     = "../../modules/application-observability"
  count                      = var.monitoring.application_insights.enabled ? 1 : 0
  configuration              = var.monitoring.application_insights
  location                   = var.location
  resource_group_name        = var.resource_group_name
  owner                      = var.owner
  log_analytics_workspace_id = var.monitoring.log_analytics_workspace_id
  tags                       = var.tags
  runtime_client_id          = var.identity.client_id
  publishers                 = { application = var.identity.principal_id }
}
output "application_insights" {
  description = "Application-scoped telemetry contract. Existing components remain with their current owner."
  value       = var.monitoring.application_insights.enabled ? module.application_observability[0].application_insights : null
}
