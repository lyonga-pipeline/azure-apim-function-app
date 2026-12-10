output "workspace_ids" {
  value = { for env, workspace in tfe_workspace.workspace : env => workspace.id }
}
