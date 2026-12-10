locals {
  spoke_reviewers = toset(var.reviewed_seed.reviewer_group_ids)
  spoke_statuses  = var.reviewed_seed.status_checks
}

resource "azuredevops_branch_policy_min_reviewers" "spoke" {
  count      = 1
  depends_on = [null_resource.seed_reviewed_bundle]
  project_id = var.project_id
  enabled    = true
  blocking   = true
  settings {
    reviewer_count                         = 2
    submitter_can_vote                     = false
    last_pusher_cannot_approve             = true
    allow_completion_with_rejects_or_waits = false
    on_push_reset_approved_votes           = true
    scope {
      repository_id  = azuredevops_git_repository.repository.id
      repository_ref = "refs/heads/main"
      match_type     = "Exact"
    }
  }
}

# One blocking policy per group requires both groups, not either one.
resource "azuredevops_branch_policy_auto_reviewers" "spoke" {
  for_each   = local.spoke_reviewers
  depends_on = [null_resource.seed_reviewed_bundle]
  project_id = var.project_id
  enabled    = true
  blocking   = true
  settings {
    auto_reviewer_ids           = [each.value]
    submitter_can_vote          = false
    minimum_number_of_reviewers = 1
    scope {
      repository_id  = azuredevops_git_repository.repository.id
      repository_ref = "refs/heads/main"
      match_type     = "Exact"
    }
  }
}

resource "azuredevops_branch_policy_status_check" "spoke" {
  for_each   = local.spoke_statuses
  depends_on = [null_resource.seed_reviewed_bundle]
  project_id = var.project_id
  enabled    = true
  blocking   = true
  settings {
    name                 = each.value.name
    genre                = each.value.genre
    author_id            = each.value.author_id
    invalidate_on_update = true
    applicability        = "default"
    filename_patterns    = each.value.paths
    display_name         = "HCP plan: ${each.key}"
    scope {
      repository_id  = azuredevops_git_repository.repository.id
      repository_ref = "refs/heads/main"
      match_type     = "Exact"
    }
  }
}
