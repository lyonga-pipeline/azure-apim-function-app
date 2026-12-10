terraform {
  required_version = ">= 1.11.4, < 2.0.0"
  required_providers { cloudflare = { source = "cloudflare/cloudflare", version = "= 5.8.2" } }
}
# Supply CLOUDFLARE_API_TOKEN through the runner's protected environment, not committed tfvars.
provider "cloudflare" {}
variable "ownership_confirmed" {
  type    = bool
  default = false
}
variable "storage_delivery_exception_approved" {
  description = "Meeting baseline excludes Blob Logpush. Enable only with explicit approval of this legacy alternative, schema and ingestion path."
  type        = bool
  default     = false
}
variable "jobs" {
  description = "Existing licensed datasets and approved destinations. Do not duplicate edge-owned jobs."
  type = map(object({
    name                    = string
    account_id              = optional(string)
    zone_id                 = optional(string)
    dataset                 = string
    field_names             = list(string)
    filter_json             = optional(string)
    enabled                 = optional(bool, false)
    licensing_confirmed     = bool
    destination_verified    = bool
    privacy_reviewed        = bool
    require_recent_delivery = optional(bool, true)
  }))
  validation {
    condition = alltrue([for job in values(var.jobs) :
      ((job.account_id == null) != (job.zone_id == null)) && job.licensing_confirmed && job.destination_verified && job.privacy_reviewed && length(job.field_names) > 0 &&
      (job.filter_json == null ? true : can(jsondecode(job.filter_json)))
    ])
    error_message = "Jobs need exactly one account/zone scope, approved licensing/destination/privacy and explicit fields/filter JSON."
  }
}
variable "destination_confs" {
  description = "Sensitive azure:// Blob destination strings with scoped SAS supplied by the destination owner; never output or commit."
  type        = map(string)
  sensitive   = true
}
variable "ownership_challenges" {
  description = "Destination ownership challenge contents, when required by Cloudflare."
  type        = map(string)
  sensitive   = true
  default     = {}
}
resource "terraform_data" "contract" {
  lifecycle {
    precondition {
      condition     = length(var.jobs) == 0 || var.storage_delivery_exception_approved
      error_message = "Blob Logpush is not the new-LZ baseline. Use the approved security ingestion path; a separate approved exception is required to create or retain jobs here."
    }
    precondition {
      condition     = var.ownership_confirmed
      error_message = "Confirm one Terraform owner for each Logpush job and the approved Azure Blob/Sentinel ingestion path."
    }
    precondition {
      condition     = alltrue([for key in keys(var.jobs) : try(startswith(var.destination_confs[key], "azure://"), false)])
      error_message = "Every job needs its own protected Azure Blob destination configuration."
    }
  }
}
resource "cloudflare_logpush_job" "delivery" {
  for_each                    = var.jobs
  account_id                  = each.value.account_id
  zone_id                     = each.value.zone_id
  name                        = each.value.name
  dataset                     = each.value.dataset
  enabled                     = each.value.enabled
  filter                      = each.value.filter_json
  destination_conf            = var.destination_confs[each.key]
  ownership_challenge         = lookup(var.ownership_challenges, each.key, null)
  max_upload_interval_seconds = 60
  max_upload_records          = 10000
  output_options = {
    output_type      = "ndjson"
    field_names      = each.value.field_names
    timestamp_format = "rfc3339"
  }
  depends_on = [terraform_data.contract]
}
output "delivery_inventory" {
  description = "Metadata-only input to check_delivery.py. Contains no destination SAS or API token."
  value = { for key, job in cloudflare_logpush_job.delivery : key => {
    id                      = job.id
    scope_type              = var.jobs[key].account_id == null ? "zones" : "accounts"
    scope_id                = coalesce(var.jobs[key].account_id, var.jobs[key].zone_id)
    enabled                 = var.jobs[key].enabled
    require_recent_delivery = var.jobs[key].require_recent_delivery
  } }
}
