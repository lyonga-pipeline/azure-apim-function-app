locals {
  storage_containers = merge({}, [for k, v in var.storage_accounts : {
    for name in v.containers : "${k}/${name}" => { storage_key = k, name = name }
  } if v.enabled && v.mode == "create"]...)
}
resource "azapi_resource" "container" {
  for_each  = local.storage_containers
  type      = "Microsoft.Storage/storageAccounts/blobServices/containers@2023-05-01"
  name      = each.value.name
  parent_id = "${module.storage[each.value.storage_key].id}/blobServices/default"
  body      = { properties = { publicAccess = "None" } }
}
output "storage_container_ids" {
  value = { for k, v in azapi_resource.container : k => v.id }
}
