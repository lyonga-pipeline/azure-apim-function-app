locals {
  diagnostic_targets = merge(
    { for k, v in module.configuration : "configuration.${k}" => { id = v.id } },
    { for k, v in module.vault : "vault.${k}" => { id = v.id } },
    merge({}, [for k, v in module.storage : {
      for service in ["blobServices", "queueServices", "tableServices", "fileServices"] :
      "storage.${k}.${service}" => { id = "${v.id}/${service}/default" }
    }]...)
  )
}
module "diagnostics" {
  source                     = "../../../modules/terraform-azurerm-compeer-diagnostic-settings"
  for_each                   = var.monitoring.diagnostics_owner == "terraform" ? local.diagnostic_targets : {}
  name                       = "central-law"
  target_resource_id         = each.value.id
  log_analytics_workspace_id = var.monitoring.log_analytics_workspace_id
  logs                       = { all = { category_group = "allLogs" } }
}
