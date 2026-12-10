mock_provider "cloudflare" {}
variables {
  storage_delivery_exception_approved = true
  ownership_confirmed                 = true
  jobs = { http = {
    name                = "http-prod", zone_id = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", dataset = "http_requests", field_names = ["RayID", "EdgeResponseStatus"], enabled = false
    licensing_confirmed = true, destination_verified = true, privacy_reviewed = true
  } }
  destination_confs = { http = "azure://example.blob.core.windows.net/cloudflare?REDACTED_TEST_SAS" }
}
run "reject_unapproved_blob_logpush" {
  command = plan
  variables { storage_delivery_exception_approved = false }
  expect_failures = [terraform_data.contract]
}
run "disabled_job_commissioning" {
  command = plan
  assert {
    condition     = !cloudflare_logpush_job.delivery["http"].enabled && cloudflare_logpush_job.delivery["http"].output_options.output_type == "ndjson"
    error_message = "Commission Logpush disabled with explicit structured output."
  }
}
run "reject_wrong_destination" {
  command = plan
  variables { destination_confs = { http = "s3://not-azure" } }
  expect_failures = [terraform_data.contract]
}
run "reject_unapproved_license" {
  command = plan
  variables { jobs = { http = { name = "bad", zone_id = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", dataset = "http_requests", field_names = ["RayID"], licensing_confirmed = false, destination_verified = true, privacy_reviewed = true } } }
  expect_failures = [var.jobs]
}
