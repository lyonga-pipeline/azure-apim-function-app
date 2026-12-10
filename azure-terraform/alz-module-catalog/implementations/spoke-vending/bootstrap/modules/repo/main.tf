resource "azuredevops_git_repository" "repository" {
  project_id     = var.project_id
  name           = var.repo_name
  default_branch = "refs/heads/main"
  initialization { init_type = "Clean" }
  lifecycle {
    prevent_destroy = true
    ignore_changes  = [initialization]
  }
}

resource "null_resource" "seed_reviewed_bundle" {
  triggers = { request_sha256 = var.reviewed_seed.request_sha256 }
  lifecycle {
    replace_triggered_by = [azuredevops_git_repository.repository.id]
  }
  provisioner "local-exec" {
    environment = {
      AZURE_DEVOPS_EXT_PAT  = var.pat_token
      SPOKE_VENDING_ROOT    = var.vending_root
      SPOKE_APP_CODE        = var.reviewed_seed.appcode
      SPOKE_REQUEST_SHA256  = var.reviewed_seed.request_sha256
      SPOKE_REPOSITORY_ID   = azuredevops_git_repository.repository.id
      SPOKE_REPOSITORY_KIND = var.reviewed_seed.repository_kind
    }
    command = "python3 \"$SPOKE_VENDING_ROOT/scripts/automation.py\" seed --root \"$SPOKE_VENDING_ROOT\""
  }
}
