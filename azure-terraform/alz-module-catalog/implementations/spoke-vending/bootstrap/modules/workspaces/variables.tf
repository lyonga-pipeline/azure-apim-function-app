variable "organization_name" { type = string }
variable "repo_identifier" { type = string }
variable "oauth_client_name" {
  type    = string
  default = "Compeer Azure DevOps Services"
}
variable "workspace" {
  type = object({
    appcode    = string
    project_id = string
    tags       = map(string)
    environment_settings = map(object({
      name             = string
      selected         = bool
      branch           = string
      agent_pool_id    = optional(string)
      variable_set_ids = optional(list(string), [])
      plan_client_id   = optional(string)
      apply_client_id  = optional(string)
      team_id          = optional(string)
    }))
  })
  validation {
    condition = (
      toset(keys(var.workspace.environment_settings)) == toset(["dev", "test", "uat", "prod"]) &&
      alltrue([for settings in var.workspace.environment_settings :
        settings.branch == "main" && (settings.selected ? (
          settings.agent_pool_id != null && settings.plan_client_id != null && settings.apply_client_id != null
          ) : (
          settings.agent_pool_id == null && length(settings.variable_set_ids) == 0 && settings.plan_client_id == null && settings.apply_client_id == null && settings.team_id == null
        ))
      ])
    )
    error_message = "Four explicit main-branch environments are required; reserved environments must have no credentials or agent pool."
  }
}
