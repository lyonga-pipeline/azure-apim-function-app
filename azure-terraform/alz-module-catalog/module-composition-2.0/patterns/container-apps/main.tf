locals {
  environment_id = var.environment.mode == "create" ? azurerm_container_app_environment.this[0].id : data.azurerm_container_app_environment.existing[0].id
}
data "azurerm_container_app_environment" "existing" {
  count               = var.environment.mode == "existing" ? 1 : 0
  name                = var.environment.name
  resource_group_name = var.environment.existing_resource_group_name
}
resource "terraform_data" "contract" {
  lifecycle {
    precondition {
      condition     = var.environment.mode == "create" ? true : data.azurerm_container_app_environment.existing[0].internal_load_balancer_enabled
      error_message = "Reused environments must be internal; validate zones, DNS and monitoring with their owner."
    }
  }
}
resource "azurerm_container_app_environment" "this" {
  count                          = var.environment.mode == "create" ? 1 : 0
  name                           = var.environment.name
  resource_group_name            = var.resource_group_name
  location                       = var.location
  infrastructure_subnet_id       = var.environment.infrastructure_subnet_id
  internal_load_balancer_enabled = true
  public_network_access          = "Disabled"
  zone_redundancy_enabled        = true
  logs_destination               = "log-analytics"
  log_analytics_workspace_id     = var.monitoring.log_analytics_workspace_id
  workload_profile {
    name                  = "Consumption"
    workload_profile_type = "Consumption"
  }
  tags = merge(var.tags, { TerraformOwner = var.owner })
}
resource "azurerm_container_app" "this" {
  for_each                     = var.applications
  name                         = each.value.name
  resource_group_name          = var.resource_group_name
  container_app_environment_id = local.environment_id
  revision_mode                = "Single"
  workload_profile_name        = "Consumption"
  identity {
    type         = "UserAssigned"
    identity_ids = [each.value.identity_id]
  }
  registry {
    server   = each.value.registry_server
    identity = each.value.identity_id
  }
  dynamic "secret" {
    for_each = each.value.secret_references
    content {
      name                = secret.key
      identity            = each.value.identity_id
      key_vault_secret_id = secret.value.key_vault_secret_id
    }
  }
  template {
    min_replicas = each.value.min_replicas
    max_replicas = each.value.max_replicas
    container {
      name   = "application"
      image  = each.value.image
      cpu    = each.value.cpu
      memory = each.value.memory
      dynamic "env" {
        for_each = each.value.environment_variables
        content {
          name  = env.key
          value = env.value
        }
      }
      dynamic "env" {
        for_each = each.value.secret_references
        content {
          name        = env.value.environment_variable
          secret_name = env.key
        }
      }
      startup_probe {
        transport               = "HTTP"
        port                    = each.value.target_port
        path                    = each.value.startup_path
        failure_count_threshold = 30
        interval_seconds        = 10
      }
      readiness_probe {
        transport = "HTTP"
        port      = each.value.target_port
        path      = each.value.health_path
      }
      liveness_probe {
        transport = "HTTP"
        port      = each.value.target_port
        path      = each.value.liveness_path
      }
    }
    http_scale_rule {
      name                = "http"
      concurrent_requests = "50"
    }
  }
  // External to the environment, but reachable only through its internal load balancer.
  ingress {
    external_enabled           = true
    allow_insecure_connections = false
    target_port                = each.value.target_port
    transport                  = "auto"
    traffic_weight {
      latest_revision = true
      percentage      = 100
    }
  }
  tags       = merge(var.tags, { TerraformOwner = var.owner })
  depends_on = [terraform_data.contract]
}
module "diagnostics" {
  source                     = "../../../modules/terraform-azurerm-compeer-diagnostic-settings"
  count                      = var.environment.mode == "create" && var.monitoring.diagnostics_owner == "terraform" ? 1 : 0
  name                       = "central-law-metrics"
  target_resource_id         = local.environment_id
  log_analytics_workspace_id = var.monitoring.log_analytics_workspace_id
  metrics                    = { all = { category = "AllMetrics" } }
}
