variables {
  dependencies = {
    network = { mode = "existing", owner = "network-root", existing_id = "/example/network" }
    app     = { mode = "create", owner = "app-root", create_name = "example" }
  }
}

run "defaults" {
  command = plan
  assert {
    condition     = output.ownership_contract.infrastructure_settings.capacity_profile == "standard"
    error_message = "Default capacity changed."
  }
}

run "approved_override" {
  command = plan
  variables { infrastructure_overrides = { capacity_profile = "high" } }
  assert {
    condition     = output.ownership_contract.infrastructure_settings.capacity_profile == "high"
    error_message = "Explicit override was not applied."
  }
}

run "ambiguous_dependency" {
  command = plan
  variables {
    dependencies = { app = { mode = "create", owner = "app-root", create_name = "app", existing_id = "/existing" } }
  }
  expect_failures = [var.dependencies]
}

run "missing_owner" {
  command = plan
  variables {
    dependencies = { app = { mode = "create", owner = "", create_name = "app" } }
  }
  expect_failures = [var.dependencies]
}

run "unsupported_contract" {
  command = plan
  variables {
    dependencies = { app = { mode = "create", owner = "app-root", create_name = "app", contract_major = 2 } }
  }
  expect_failures = [var.dependencies]
}

run "protected_override" {
  command = plan
  variables { infrastructure_overrides = { public_network_access_enabled = "true" } }
  expect_failures = [var.infrastructure_overrides]
}

run "invalid_capacity" {
  command = plan
  variables { infrastructure_overrides = { capacity_profile = "unbounded" } }
  expect_failures = [var.infrastructure_overrides]
}

run "runtime_overlap" {
  command = plan
  variables { runtime_setting_keys = ["runtime_version"] }
  expect_failures = [var.runtime_setting_keys]
}
