resource "azurerm_virtual_machine_run_command" "dc_probe" {
  for_each           = { for key, vm in var.agents : key => vm if vm.profile == "domain_controller" && var.dc_health_probe.enabled }
  name               = "platform-dc-health-probe"
  location           = var.location
  virtual_machine_id = each.value.virtual_machine_id
  source { script = file("${path.module}/scripts/install-dc-probe.ps1") }
  tags       = var.tags
  depends_on = [azurerm_monitor_data_collection_rule_association.vm, terraform_data.deployment_contract]
  lifecycle {
    postcondition {
      condition     = try(self.instance_view[0].exit_code == 0 && self.instance_view[0].execution_state == "Succeeded", false)
      error_message = "DC probe installation failed. Verify the VM agent and execution prerequisites."
    }
  }
}

locals {
  dc_alerts = merge({}, [for key, vm in var.agents : {
    "dc-replication-${key}" = {
      name        = "${local.prefix}-${key}-replication", severity = 1, evaluation_frequency = "PT5M", window_duration = "PT15M"
      description = "The local AD probe reports replication failure older than 60 minutes."
      query       = <<-KQL
        Event
        | where TimeGenerated > ago(15m) and tolower(_ResourceId) == ${jsonencode(lower(vm.virtual_machine_id))}
        | where Source == 'Compeer.PlatformMonitoring' and EventID in (9100,9101)
        | summarize arg_max(TimeGenerated, *) by Computer
        | extend FailureMinutes=toint(extract('DurationMinutes=([0-9]+)',1,RenderedDescription))
        | where EventID == 9101 and FailureMinutes > 60
      KQL
    }
    "dc-dns-${key}" = {
      name        = "${local.prefix}-${key}-dns-service", severity = 1, evaluation_frequency = "PT1M", window_duration = "PT10M"
      description = "The local DC probe reports DNS stopped or its probe failed."
      query       = <<-KQL
        Event
        | where TimeGenerated > ago(10m) and tolower(_ResourceId) == ${jsonencode(lower(vm.virtual_machine_id))}
        | where Source == 'Compeer.PlatformMonitoring' and EventID in (9102,9103,9104)
        | summarize arg_max(TimeGenerated, *) by Computer
        | where EventID in (9102,9104)
      KQL
    }
    "dc-probe-${key}" = {
      name        = "${local.prefix}-${key}-dc-probe-silent", severity = 1, evaluation_frequency = "PT5M", window_duration = "PT15M"
      description = "No DC probe result; do not assume a missing scheduled task is healthy."
      query       = <<-KQL
        Event
        | where TimeGenerated > ago(15m) and tolower(_ResourceId) == ${jsonencode(lower(vm.virtual_machine_id))}
        | where Source == 'Compeer.PlatformMonitoring' and EventID between (9100 .. 9104)
        | summarize Records=count()
        | where Records == 0
      KQL
    }
  } if vm.profile == "domain_controller" && var.dc_health_probe.enabled]...)
}
