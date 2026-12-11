output "application_insights" {
  description = "Nonsecret create/reuse contract; never shares central workspace credentials or state."
  value = {
    id                                 = local.component_id
    name                               = local.component_name
    workspace_id                       = var.log_analytics_workspace_id
    owner                              = !var.configuration.enabled ? null : local.create ? var.owner : var.configuration.existing.owner
    managed_here                       = local.create
    alert_id                           = try(module.failed_requests[0].id, null)
    alert_owner                        = var.configuration.enabled && var.configuration.alerts.enabled ? var.owner : null
    publisher_role_assignment_owner    = local.manage_access && length(local.publisher_ids) > 0 ? var.owner : null
    publisher_role_assignment_ids      = { for key, assignment in azurerm_role_assignment.publisher : key => assignment.id }
    private_connectivity_managed_here  = false
    instrumentation_managed_here       = false
    private_link_registration_required = var.configuration.enabled && (!var.configuration.internet_ingestion_enabled || !var.configuration.internet_query_enabled)
  }
}
output "connection_string" {
  value     = local.connection
  sensitive = true
}
output "authentication_string" {
  value = !var.configuration.enabled || var.configuration.local_authentication_enabled ? null : (
    var.runtime_client_id == null ? "Authorization=AAD" : "ClientId=${var.runtime_client_id};Authorization=AAD"
  )
}
