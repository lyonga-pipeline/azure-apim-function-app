output "vended_foundations" {
  value = {
    for project_name, project in local.projects : project_name => {
      project_id     = module.projects[project_name].id
      repository_id  = module.repos[project_name].repo_id
      repository_url = module.repos[project_name].repo_url
      workspaces = merge({}, [for appcode, workspace in project.workspaces : {
        for env, settings in workspace.environment_settings : env => {
          id       = module.workspaces[appcode].workspace_ids[env]
          name     = settings.name
          selected = settings.selected
          oidc_subjects = settings.selected ? {
            for phase in ["plan", "apply"] : phase =>
            "organization:${var.organization_name}:project:${project_name}:workspace:${settings.name}:run_phase:${phase}"
          } : {}
        }
      }]...)
    }
  }
}

output "vended_application_infrastructure" {
  value = {
    for project_name, project in local.application_projects : project_name => {
      project_id     = module.projects[project_name].id
      repository_id  = module.application_repos[project_name].repo_id
      repository_url = module.application_repos[project_name].repo_url
      workspaces = merge({}, [for appcode, workspace in project.workspaces : {
        for env, settings in workspace.environment_settings : env => {
          id                   = module.application_workspaces[appcode].workspace_ids[env]
          name                 = settings.name
          selected             = settings.selected
          foundation_workspace = local.projects[project_name].workspaces[appcode].environment_settings[env].name
          oidc_subjects = settings.selected ? {
            for phase in ["plan", "apply"] : phase =>
            "organization:${var.organization_name}:project:${project_name}:workspace:${settings.name}:run_phase:${phase}"
          } : {}
        }
      }]...)
    }
  }
}
