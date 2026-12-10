locals { target_id = azurerm_kubernetes_cluster.this.id }
resource "azurerm_kubernetes_cluster" "this" {
  name                                = var.cluster.name
  resource_group_name                 = var.resource_group_name
  location                            = var.location
  dns_prefix                          = var.cluster.dns_prefix
  kubernetes_version                  = var.cluster.kubernetes_version
  sku_tier                            = "Standard"
  private_cluster_enabled             = true
  private_cluster_public_fqdn_enabled = false
  private_dns_zone_id                 = var.cluster.private_dns_zone_id
  local_account_disabled              = true
  role_based_access_control_enabled   = true
  run_command_enabled                 = false
  oidc_issuer_enabled                 = true
  workload_identity_enabled           = true
  key_vault_secrets_provider {
    secret_rotation_enabled  = true
    secret_rotation_interval = "2m"
  }
  azure_policy_enabled = true
  oms_agent {
    log_analytics_workspace_id      = var.monitoring.log_analytics_workspace_id
    msi_auth_for_monitoring_enabled = true
  }
  node_os_upgrade_channel = var.cluster.node_os_upgrade_channel
  identity {
    type         = "UserAssigned"
    identity_ids = [var.cluster.identity_id]
  }
  kubelet_identity {
    user_assigned_identity_id = var.cluster.kubelet_identity.id
    client_id                 = var.cluster.kubelet_identity.client_id
    object_id                 = var.cluster.kubelet_identity.object_id
  }
  azure_active_directory_role_based_access_control {
    tenant_id              = var.cluster.tenant_id
    azure_rbac_enabled     = true
    admin_group_object_ids = var.cluster.admin_group_object_ids
  }
  default_node_pool {
    name                         = "system"
    vm_size                      = var.cluster.system_vm_size
    node_count                   = var.cluster.system_node_count
    vnet_subnet_id               = var.cluster.node_subnet_id
    zones                        = var.cluster.zones
    only_critical_addons_enabled = true
    os_sku                       = "AzureLinux"
    max_pods                     = 110
    host_encryption_enabled      = true
    temporary_name_for_rotation  = "systemtemp"
    upgrade_settings { max_surge = "33%" }
  }
  network_profile {
    network_plugin      = "azure"
    network_plugin_mode = "overlay"
    network_policy      = "cilium"
    network_data_plane  = "cilium"
    outbound_type       = "userDefinedRouting"
    service_cidr        = var.cluster.service_cidr
    pod_cidr            = var.cluster.pod_cidr
    dns_service_ip      = var.cluster.dns_service_ip
  }
  maintenance_window_node_os {
    frequency   = "Weekly"
    interval    = 1
    day_of_week = var.cluster.node_os_maintenance.day_of_week
    start_time  = var.cluster.node_os_maintenance.start_time
    utc_offset  = var.cluster.node_os_maintenance.utc_offset
    duration    = var.cluster.node_os_maintenance.duration
  }
  tags = merge(var.tags, { TerraformOwner = var.owner })
}
resource "azurerm_kubernetes_cluster_node_pool" "user" {
  for_each                = var.user_pools
  name                    = each.value.name
  kubernetes_cluster_id   = local.target_id
  vm_size                 = each.value.vm_size
  node_count              = each.value.node_count
  vnet_subnet_id          = each.value.subnet_id
  zones                   = each.value.zones
  os_sku                  = "AzureLinux"
  max_pods                = 110
  host_encryption_enabled = true
  orchestrator_version    = var.cluster.kubernetes_version
  node_labels             = each.value.node_labels
  node_taints             = each.value.node_taints
  upgrade_settings { max_surge = "33%" }
  tags = merge(var.tags, { TerraformOwner = var.owner })
}
module "diagnostics" {
  source                     = "../../../modules/terraform-azurerm-compeer-diagnostic-settings"
  count                      = var.monitoring.diagnostics_owner == "terraform" ? 1 : 0
  name                       = "central-law"
  target_resource_id         = local.target_id
  log_analytics_workspace_id = var.monitoring.log_analytics_workspace_id
  logs                       = { all = { category_group = "allLogs" } }
  metrics                    = { all = { category = "AllMetrics" } }
}
