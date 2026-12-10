locals {
  package_root        = abspath("${path.module}/..")
  bootstrap_workspace = "compeer-spoke-self-service-bootstrap"
  input_files = {
    for name in fileset(local.package_root, "**") : name => filesha256("${local.package_root}/${name}")
    if can(regex("\\.(json|py|tf|hcl|yml|snapshot)$", name)) && !startswith(name, "bootstrap/.terraform/")
  }
  manifests = {
    for name in fileset(local.package_root, "manifests/*.json") :
    name => jsondecode(file("${local.package_root}/${name}"))
  }
  projects = { for manifest in local.manifests : manifest.names.project => manifest.bootstrap }
  application_projects = {
    for project_name, project in local.projects : project_name => project.application_infrastructure
    if contains(keys(project), "application_infrastructure")
  }
  workspaces = merge({}, [for project_name, project in local.projects : {
    for appcode, workspace in project.workspaces : appcode => {
      appcode              = appcode
      project_id           = module.projects[project_name].id
      environment_settings = workspace.environment_settings
      tags                 = workspace.tags
      repo                 = module.repos[project_name].repo_identifier
    }
  }]...)
  application_workspaces = merge({}, [for project_name, project in local.application_projects : {
    for appcode, workspace in project.workspaces : appcode => {
      appcode              = appcode
      project_id           = module.projects[project_name].id
      environment_settings = workspace.environment_settings
      tags                 = workspace.tags
      repo                 = module.application_repos[project_name].repo_identifier
    }
  }]...)
}

data "external" "validated_inputs" {
  program = ["python3", "-B", "${local.package_root}/scripts/plan_inputs.py"]
  query = {
    root         = local.package_root
    input_digest = sha256(jsonencode(local.input_files))
  }
}

resource "terraform_data" "ownership_guard" {
  lifecycle {
    precondition {
      condition = (
        data.external.validated_inputs.result.verified == "true" &&
        data.external.validated_inputs.result.input_digest == sha256(jsonencode(local.input_files)) &&
        data.external.validated_inputs.result.bootstrap_workspace == local.bootstrap_workspace &&
        data.external.validated_inputs.result.organization == var.organization_name
      )
      error_message = "Validated inputs must target only this dedicated self-service bootstrap state."
    }
    precondition {
      condition = alltrue([for manifest in local.manifests :
        manifest.bootstrap_state.workspace == local.bootstrap_workspace &&
        manifest.bootstrap_state.organization == var.organization_name &&
        manifest.bootstrap.workspace_profile == "spoke" &&
        length(manifest.bootstrap.project_variable_sets) == 0 &&
        manifest.bootstrap.branch_name == "main" &&
        manifest.bootstrap.organization_name == var.organization_name &&
        "https://dev.azure.com/${manifest.bootstrap.ado_organization}" == trimsuffix(var.azuredevops_org_service_url, "/")
      ])
      error_message = "Only reviewed, isolated, new-resource manifests for this bootstrap are allowed."
    }
  }
}

module "repos" {
  source     = "./modules/repo"
  for_each   = local.projects
  depends_on = [terraform_data.ownership_guard]

  project_id                  = each.value.project_id
  project_name                = each.value.project_name
  repo_name                   = each.value.repository_name
  azuredevops_org_service_url = var.azuredevops_org_service_url
  pat_token                   = var.pat_token
  reviewed_seed               = each.value.reviewed_seed
  vending_root                = local.package_root
}

module "projects" {
  source     = "./modules/projects"
  for_each   = local.projects
  depends_on = [terraform_data.ownership_guard]

  organization_name = var.organization_name
  project_name      = each.key
  project_config    = each.value
  platform_team_id  = each.value.platform_team_id
}

module "workspaces" {
  source     = "./modules/workspaces"
  for_each   = local.workspaces
  depends_on = [terraform_data.ownership_guard]

  organization_name = var.organization_name
  workspace         = each.value
  repo_identifier   = each.value.repo
}

module "application_repos" {
  source     = "./modules/repo"
  for_each   = local.application_projects
  depends_on = [terraform_data.ownership_guard]

  project_id                  = local.projects[each.key].project_id
  project_name                = local.projects[each.key].project_name
  repo_name                   = each.value.repository_name
  azuredevops_org_service_url = var.azuredevops_org_service_url
  pat_token                   = var.pat_token
  reviewed_seed               = each.value.reviewed_seed
  vending_root                = local.package_root
}

module "application_workspaces" {
  source     = "./modules/workspaces"
  for_each   = local.application_workspaces
  depends_on = [terraform_data.ownership_guard]

  organization_name = var.organization_name
  workspace         = each.value
  repo_identifier   = each.value.repo
}
