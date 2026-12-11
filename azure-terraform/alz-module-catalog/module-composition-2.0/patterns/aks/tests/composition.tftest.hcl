mock_provider "azurerm" {
  mock_resource "azurerm_kubernetes_cluster" {
    defaults = {
      id               = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.ContainerService/managedClusters/example"
      kubelet_identity = [{ client_id = "00000000-0000-0000-0000-000000000003", object_id = "00000000-0000-0000-0000-000000000004", user_assigned_identity_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.ManagedIdentity/userAssignedIdentities/kubelet" }]
    }
  }
}
variables {
  location            = "centralus"
  resource_group_name = "example"
  owner               = "application-infrastructure-workspace"
  monitoring = {
    log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.OperationalInsights/workspaces/central"
    diagnostics_owner          = "terraform"
  }
  cluster = {
    kubelet_identity = {
      id        = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.ManagedIdentity/userAssignedIdentities/kubelet"
      client_id = "00000000-0000-0000-0000-000000000003"
      object_id = "00000000-0000-0000-0000-000000000004"
    }
    name                   = "example-prod-aks"
    dns_prefix             = "example-prod"
    kubernetes_version     = "1.34.2" # Illustrative only: confirm supported patch in the target region.
    identity_id            = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.ManagedIdentity/userAssignedIdentities/aks"
    private_dns_zone_id    = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Network/privateDnsZones/privatelink.centralus.azmk8s.io"
    admin_group_object_ids = ["00000000-0000-0000-0000-000000000002"]
    tenant_id              = "00000000-0000-0000-0000-000000000001"
    node_subnet_id         = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Network/virtualNetworks/spoke/subnets/aks"
    service_cidr           = "172.20.0.0/16"
    pod_cidr               = "172.21.0.0/16"
    dns_service_ip         = "172.20.0.10"
    node_os_maintenance    = { day_of_week = "Sunday", start_time = "02:00" }
  }
  user_pools = {
    applications = { name = "apps", vm_size = "Standard_D4s_v5", subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Network/virtualNetworks/spoke/subnets/aks" }
  }
}
run "secure_baseline" {
  command = plan
  assert {
    condition     = azurerm_kubernetes_cluster.this.private_cluster_enabled && azurerm_kubernetes_cluster.this.local_account_disabled && azurerm_kubernetes_cluster.this.workload_identity_enabled && length(azurerm_kubernetes_cluster_node_pool.user) == 1
    error_message = "The secure baseline or composed child resources changed."
  }
}
run "policy_diagnostics" {
  command = plan
  variables { monitoring = { log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.OperationalInsights/workspaces/central", diagnostics_owner = "policy" } }
  assert {
    condition     = length(module.diagnostics) == 0
    error_message = "Terraform must not compete with policy diagnostic ownership."
  }
}
run "contract_edge_case" {
  command = plan
  variables { cluster = {
    kubelet_identity = {
      id        = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.ManagedIdentity/userAssignedIdentities/kubelet"
      client_id = "00000000-0000-0000-0000-000000000003"
      object_id = "00000000-0000-0000-0000-000000000004"
    }
    name                   = "bad"
    dns_prefix             = "bad"
    kubernetes_version     = "latest"
    identity_id            = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.ManagedIdentity/userAssignedIdentities/aks"
    private_dns_zone_id    = "System"
    admin_group_object_ids = []
    tenant_id              = "00000000-0000-0000-0000-000000000001"
    node_subnet_id         = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.Network/virtualNetworks/spoke/subnets/aks"
    service_cidr           = "172.20.0.0/16"
    pod_cidr               = "172.21.0.0/16"
    dns_service_ip         = "172.20.0.10"
    node_os_maintenance    = {}
  } }
  expect_failures = [var.cluster]
}

run "optional_application_telemetry_stays_off_for_existing_callers" {
  command = plan
  assert {
    condition     = length(module.application_observability) == 0 && output.application_insights == null
    error_message = "Existing callers must not acquire a second telemetry resource or owner."
  }
}
run "application_owned_insights_with_approved_defaults" {
  command = plan
  variables {
    tags = {
      application         = "Orders"
      owner               = "orders-team"
      source_repo         = "ado://Compeer/orders-app-infrastructure"
      created_on          = "2026-12-10"
      criticality_tier    = "tier-2"
      data_classification = "internal"
      lifecycle_state     = "active"
      cost_center         = "1000"
      gl_category         = "cloud-infrastructure"
      dr_tier             = "silver"
    }
    monitoring = {
      diagnostics_owner          = "policy"
      log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/example/providers/Microsoft.OperationalInsights/workspaces/central"
      application_insights = {
        enabled                     = true
        naming                      = { appcode = "orders", domain = "internal-apps", environment = "dev" }
        private_link_ready          = true
        entra_instrumentation_ready = true
        sampling_percentage         = 25
        daily_data_cap_gb           = 10
      }
    }
  }
  assert {
    condition     = length(module.application_observability) == 1 && output.application_insights.managed_here && output.application_insights.owner == var.owner && output.application_insights.workspace_id == var.monitoring.log_analytics_workspace_id
    error_message = "Application telemetry must belong to this workload state and the approved central LAW."
  }
  assert {
    condition     = !output.application_insights.private_connectivity_managed_here && !output.application_insights.instrumentation_managed_here
    error_message = "Creation must not claim central AMPLS ownership or successful runtime instrumentation."
  }
}
