locals {
  declared_names = {
    identities    = [for v in values(var.identities) : lower("${v.mode == "existing" ? coalesce(v.existing_resource_group_name, "<missing>") : var.resource_group_name}/${v.name}") if v.enabled]
    storage       = [for v in values(var.storage_accounts) : lower(v.name) if v.enabled]
    vaults        = [for v in values(var.key_vaults) : lower(v.name) if v.enabled]
    configuration = [for v in values(var.configuration_stores) : lower("${v.mode == "existing" ? coalesce(v.existing_resource_group_name, "<missing>") : var.resource_group_name}/${v.name}") if v.enabled]
  }
}
resource "terraform_data" "ownership_contract" {
  lifecycle {
    precondition {
      condition     = alltrue([for names in values(local.declared_names) : length(names) == length(distinct(names))])
      error_message = "The same resource cannot be declared under multiple keys or simultaneously created and reused."
    }
    precondition {
      condition     = alltrue([for v in values(var.storage_accounts) : !v.enabled || v.mode != "create" || (contains(["LRS", "ZRS", "GRS", "RAGRS", "GZRS", "RAGZRS"], v.replication_type) && v.retention_days >= 1 && v.retention_days <= 365)])
      error_message = "Created storage requires supported Standard replication and 1-365 day retention."
    }
    precondition {
      condition     = alltrue([for v in values(var.key_vaults) : !v.enabled || v.mode != "create" || (contains(["standard", "premium"], v.sku_name) && v.retention_days >= 7 && v.retention_days <= 90)])
      error_message = "Created Key Vaults require standard/premium SKU and 7-90 day retention."
    }
  }
}
