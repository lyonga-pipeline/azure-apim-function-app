variable "hosting_plan" {
  description = "Optional explicit create/reuse plan override; defaults to the existing application.plan_name create behavior."
  type = object({
    mode                         = string
    name                         = string
    existing_resource_group_name = optional(string)
    existing_owner               = optional(string)
    sku_name                     = optional(string, "P1v3")
    worker_count                 = optional(number, 2)
    zone_balancing_enabled       = optional(bool, false)
  })
  default = null
}
variable "runtime" {
  type = object({
    dotnet_version                    = optional(string, "v10.0")
    health_check_path                 = optional(string, "/api/health")
    health_check_eviction_time_in_min = optional(number, 5)
    route_all_enabled                 = optional(bool, true)
  })
  default = {}
}
variable "application_settings" {
  description = "Nonsecret settings or Key Vault references only; the Function pattern rejects reserved settings."
  type        = map(string)
  default     = {}
}
