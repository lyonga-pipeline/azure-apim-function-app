resource "tfe_project" "project" {
  organization = var.organization_name
  name         = var.project_name
  description  = var.project_config.description
  tags         = var.project_config.tags
  lifecycle { prevent_destroy = true }
}

# Credentials are deliberately never attached at project scope.
resource "tfe_team_project_access" "platform" {
  team_id    = var.platform_team_id
  project_id = tfe_project.project.id
  access     = "custom"
  project_access {
    settings      = "read"
    teams         = "none"
    variable_sets = "read"
  }
  workspace_access {
    runs             = "apply"
    state_versions   = "read-outputs"
    variables        = "read"
    create           = false
    delete           = false
    locking          = true
    move             = false
    run_tasks        = false
    policy_overrides = false
    sentinel_mocks   = "none"
  }
}
