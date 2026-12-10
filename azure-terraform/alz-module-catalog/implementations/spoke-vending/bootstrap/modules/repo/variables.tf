variable "project_id" { type = string }
variable "project_name" { type = string }
variable "repo_name" { type = string }
variable "azuredevops_org_service_url" { type = string }
variable "vending_root" { type = string }
variable "pat_token" {
  type      = string
  sensitive = true
}
variable "reviewed_seed" {
  type = object({
    appcode            = string
    request_sha256     = string
    repository_kind    = optional(string, "foundation")
    reviewer_group_ids = list(string)
    status_checks = map(object({
      name      = string
      genre     = string
      author_id = string
      paths     = list(string)
    }))
  })
  validation {
    condition     = length(toset(var.reviewed_seed.reviewer_group_ids)) >= 2 && length(var.reviewed_seed.status_checks) > 0 && contains(["foundation", "application"], var.reviewed_seed.repository_kind)
    error_message = "Distinct platform/network groups and mandatory HCP status checks are required."
  }
}
