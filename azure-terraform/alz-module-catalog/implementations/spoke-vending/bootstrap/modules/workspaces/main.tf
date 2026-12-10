data "tfe_oauth_client" "azure_devops" {
  organization     = var.organization_name
  service_provider = "ado_services"
  name             = var.oauth_client_name
}

resource "tfe_workspace" "workspace" {
  for_each              = var.workspace.environment_settings
  organization          = var.organization_name
  name                  = each.value.name
  description           = "Spoke foundation ${each.key}; ${each.value.selected ? "selected" : "reserved without VCS or credentials"}"
  project_id            = var.workspace.project_id
  working_directory     = each.value.selected ? "environments/${each.key}" : ""
  terraform_version     = "1.11.4"
  queue_all_runs        = false
  allow_destroy_plan    = false
  speculative_enabled   = each.value.selected
  file_triggers_enabled = true
  trigger_patterns      = each.value.selected ? ["/environments/${each.key}/**/*"] : []
  tags                  = merge(var.workspace.tags, { environment = each.key })
  dynamic "vcs_repo" {
    for_each = each.value.selected ? [true] : []
    content {
      identifier     = var.repo_identifier
      branch         = each.value.branch
      oauth_token_id = data.tfe_oauth_client.azure_devops.oauth_token_id
    }
  }
  lifecycle { prevent_destroy = true }
}

resource "tfe_workspace_settings" "settings" {
  for_each             = var.workspace.environment_settings
  workspace_id         = tfe_workspace.workspace[each.key].id
  execution_mode       = each.value.selected ? "agent" : "remote"
  agent_pool_id        = each.value.selected ? each.value.agent_pool_id : null
  auto_apply           = false
  global_remote_state  = false
  project_remote_state = false
}

locals {
  variable_set_links = merge({}, [for env, settings in var.workspace.environment_settings : {
    for id in settings.variable_set_ids : "${env}-${id}" => { environment = env, id = id } if settings.selected
  }]...)
  credential_variables = merge({}, [for env, settings in var.workspace.environment_settings : {
    for name, value in {
      TFC_AZURE_PROVIDER_AUTH   = "true"
      TFC_AZURE_PLAN_CLIENT_ID  = settings.plan_client_id
      TFC_AZURE_APPLY_CLIENT_ID = settings.apply_client_id
    } : "${env}-${name}" => { environment = env, key = name, value = value } if settings.selected
  }]...)
}

resource "tfe_workspace_variable_set" "variable_set" {
  for_each        = local.variable_set_links
  workspace_id    = tfe_workspace.workspace[each.value.environment].id
  variable_set_id = each.value.id
}

resource "tfe_variable" "federated_credentials" {
  for_each     = local.credential_variables
  workspace_id = tfe_workspace.workspace[each.value.environment].id
  key          = each.value.key
  value        = each.value.value
  category     = "env"
}

# Application teams receive only selected application workspace grants, never project grants.
resource "tfe_team_access" "application" {
  for_each     = { for env, settings in var.workspace.environment_settings : env => settings if settings.selected && settings.team_id != null }
  team_id      = each.value.team_id
  workspace_id = tfe_workspace.workspace[each.key].id
  permissions {
    runs              = "apply"
    variables         = "read"
    state_versions    = "read-outputs"
    sentinel_mocks    = "none"
    workspace_locking = true
    run_tasks         = false
    policy_overrides  = false
  }
}
