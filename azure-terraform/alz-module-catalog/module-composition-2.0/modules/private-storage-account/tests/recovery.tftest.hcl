mock_provider "azapi" {}
mock_provider "azurerm" {
  mock_data "azurerm_resource_group" {
    defaults = { id = "/subscriptions/00000000-0000-4000-8000-000000000001/resourceGroups/example" }
  }
}
variables {
  name                     = "exampleresilient"
  resource_group_name      = "example"
  location                 = "centralus"
  account_replication_type = "ZRS"
  retention_days           = 30
  tags                     = { owner = "app" }
}
run "legacy_default_does_not_enable_restore" {
  command = plan
  assert {
    condition     = !contains(keys(azapi_resource.blob_service.body.properties), "restorePolicy") && !output.data_protection.isolated_immutable_backup && !output.data_protection.live_restore_tested
    error_message = "Defaults must not change or claim an isolated/tested backup."
  }
}
run "block_blob_restore_has_all_prerequisites" {
  command = plan
  variables { blob_point_in_time_restore_days = 7 }
  assert {
    condition     = azapi_resource.blob_service.body.properties.restorePolicy.enabled && azapi_resource.blob_service.body.properties.restorePolicy.days == 7 && azapi_resource.blob_service.body.properties.isVersioningEnabled && azapi_resource.blob_service.body.properties.changeFeed.enabled && azapi_resource.blob_service.body.properties.deleteRetentionPolicy.days == 30
    error_message = "PITR needs versioning, change feed and longer soft-delete retention."
  }
}
run "restore_window_requires_longer_soft_delete" {
  command = plan
  variables { blob_point_in_time_restore_days = 30 }
  expect_failures = [azapi_resource.blob_service]
}
run "reject_fractional_restore_window" {
  command = plan
  variables { blob_point_in_time_restore_days = 7.5 }
  expect_failures = [var.blob_point_in_time_restore_days]
}
