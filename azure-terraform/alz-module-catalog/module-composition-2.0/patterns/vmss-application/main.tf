locals {
  automatic_repairs = { enabled = true, gracePeriod = "PT30M", repairAction = "Replace" }
  release_names = {
    for key, release in var.releases : key => "${var.name}-${key}-${substr(sha256("${release.image_version_id}:${release.gallery_application_version_id}"), 0, 8)}"
  }
  health_extension = {
    name = "application-health"
    properties = {
      publisher               = "Microsoft.ManagedServices"
      type                    = var.os_type == "Windows" ? "ApplicationHealthWindows" : "ApplicationHealthLinux"
      typeHandlerVersion      = "2.0"
      autoUpgradeMinorVersion = true
      settings = {
        protocol          = var.health.protocol
        port              = var.health.port
        requestPath       = var.health.request_path
        intervalInSeconds = 15
        numberOfProbes    = 3
        gracePeriod       = var.health.grace_period_seconds
      }
    }
  }
  monitoring_extensions = var.monitoring.owner == "terraform" ? [{
    name = "azure-monitor-agent"
    properties = {
      publisher               = "Microsoft.Azure.Monitor"
      type                    = var.os_type == "Windows" ? "AzureMonitorWindowsAgent" : "AzureMonitorLinuxAgent"
      typeHandlerVersion      = "1.0"
      autoUpgradeMinorVersion = true
      enableAutomaticUpgrade  = true
      settings                = { authentication = { managedIdentity = { "identifier-name" = "mi_res_id", "identifier-value" = var.identity_id } } }
    }
  }] : []
}
resource "terraform_data" "contract" {
  lifecycle {
    precondition {
      condition     = var.application_state_externalized
      error_message = "VMSS replacement requires application state externalized and application readiness approved."
    }
    precondition {
      condition     = alltrue([for r in values(var.releases) : r.instances != 0 || (var.allow_scale_to_zero && var.environment != "prod")])
      error_message = "Scale-to-zero requires explicit approval and is prohibited for production."
    }
    precondition {
      condition     = var.os_type == "Windows" ? try(length(var.admin_password) >= 16, false) : try(trimspace(var.ssh_public_key) != "", false)
      error_message = "Windows requires a protected bootstrap password (16+ characters); Linux requires an SSH public key."
    }
  }
}
resource "azapi_resource" "scale_set" {
  for_each                  = var.releases
  type                      = "Microsoft.Compute/virtualMachineScaleSets@2024-11-01"
  name                      = local.release_names[each.key]
  parent_id                 = var.resource_group_id
  location                  = var.location
  tags                      = merge(var.tags, { TerraformOwner = var.owner, ApplicationRelease = each.key })
  schema_validation_enabled = true
  body = {
    sku      = { name = each.value.sku, tier = "Standard", capacity = each.value.instances }
    zones    = sort(tolist(each.value.zones))
    identity = { type = "UserAssigned", userAssignedIdentities = { (var.identity_id) = {} } }
    properties = {
      orchestrationMode        = "Uniform"
      overprovision            = false
      singlePlacementGroup     = false
      zoneBalance              = true
      platformFaultDomainCount = 1
      upgradePolicy            = { mode = "Manual" }
      automaticRepairsPolicy   = local.automatic_repairs
      virtualMachineProfile = merge({
        osProfile = merge({
          computerNamePrefix = "appnode"
          adminUsername      = var.admin_username
          }, jsondecode(var.os_type == "Windows" ? jsonencode({
            windowsConfiguration = { provisionVMAgent = true, enableAutomaticUpdates = false }
            }) : jsonencode({
            linuxConfiguration = {
              provisionVMAgent              = true
              disablePasswordAuthentication = true
              ssh                           = { publicKeys = [{ path = "/home/${var.admin_username}/.ssh/authorized_keys", keyData = var.ssh_public_key }] }
            }
        })))
        storageProfile = {
          imageReference = { id = each.value.image_version_id }
          osDisk         = { createOption = "FromImage", caching = "ReadWrite", managedDisk = { storageAccountType = "Premium_LRS" } }
        }
        securityProfile    = { securityType = "TrustedLaunch", uefiSettings = { secureBootEnabled = true, vTpmEnabled = true } }
        diagnosticsProfile = { bootDiagnostics = { enabled = true } }
        applicationProfile = {
          galleryApplications = [{
            packageReferenceId              = each.value.gallery_application_version_id
            order                           = 1
            enableAutomaticUpgrade          = false
            treatFailureAsDeploymentFailure = true
          }]
        }
        extensionProfile = { extensions = concat([local.health_extension], local.monitoring_extensions) }
        networkProfile = {
          networkInterfaceConfigurations = [{
            name = "application"
            properties = {
              primary              = true
              networkSecurityGroup = { id = var.network.network_security_group_id }
              ipConfigurations = [{
                name = "private"
                properties = {
                  primary                               = true
                  subnet                                = { id = var.network.subnet_id }
                  applicationGatewayBackendAddressPools = [for id in var.network.application_gateway_backend_pool_ids : { id = id }]
                  loadBalancerBackendAddressPools       = [for id in var.network.load_balancer_backend_pool_ids : { id = id }]
                }
              }]
            }
          }]
        }
      }, var.os_type == "Windows" ? { licenseType = var.windows_license_type } : {})
    }
  }
  sensitive_body         = var.os_type == "Windows" ? { properties = { virtualMachineProfile = { osProfile = { adminPassword = var.admin_password } } } } : {}
  response_export_values = []
  lifecycle { create_before_destroy = true }
  depends_on = [terraform_data.contract]
}
resource "azurerm_monitor_data_collection_rule_association" "this" {
  for_each                = var.monitoring.owner == "terraform" ? var.releases : {}
  name                    = "application-telemetry"
  target_resource_id      = azapi_resource.scale_set[each.key].id
  data_collection_rule_id = var.monitoring.data_collection_rule_id
}
