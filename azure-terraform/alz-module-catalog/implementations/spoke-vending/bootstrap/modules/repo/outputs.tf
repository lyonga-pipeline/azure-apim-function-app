output "repo_id" { value = azuredevops_git_repository.repository.id }
output "repo_url" {
  value = "${trimsuffix(var.azuredevops_org_service_url, "/")}/${var.project_name}/_git/${var.repo_name}"
}
output "repo_identifier" {
  value      = "${trimsuffix(trimprefix(var.azuredevops_org_service_url, "https://dev.azure.com/"), "/")}/${var.project_name}/_git/${azuredevops_git_repository.repository.name}"
  depends_on = [null_resource.seed_reviewed_bundle, azuredevops_branch_policy_min_reviewers.spoke, azuredevops_branch_policy_auto_reviewers.spoke, azuredevops_branch_policy_status_check.spoke]
}
