locals {
  tags         = merge(var.tags, { TerraformOwner = var.owner })
  namespace_id = var.namespace.mode == "create" ? module.namespace[0].id : data.azurerm_servicebus_namespace.existing[0].id
}
data "azurerm_servicebus_namespace" "existing" {
  count               = var.namespace.mode == "existing" ? 1 : 0
  name                = var.namespace.name
  resource_group_name = var.namespace.existing_resource_group_name
}
resource "terraform_data" "contract" {
  lifecycle {
    precondition {
      condition     = alltrue([for v in values(var.subscriptions) : contains(keys(var.topics), v.topic_key)])
      error_message = "Every subscription must reference a declared owned topic."
    }
    precondition {
      condition = alltrue([for v in values(var.access) :
        (v.queue_key == null ? true : contains(keys(var.queues), v.queue_key)) &&
        (v.topic_key == null ? true : contains(keys(var.topics), v.topic_key))
      ])
      error_message = "Access scope must reference a declared queue or topic."
    }
    precondition {
      condition     = var.namespace.mode == "create" ? true : data.azurerm_servicebus_namespace.existing[0].sku == "Premium"
      error_message = "Existing namespace must be Premium for this private-connectivity pattern."
    }
  }
}
module "namespace" {
  source                        = "../../../modules/terraform-azurerm-compeer-service-bus"
  count                         = var.namespace.mode == "create" ? 1 : 0
  name                          = var.namespace.name
  resource_group_name           = var.resource_group_name
  location                      = var.location
  sku                           = "Premium"
  capacity                      = var.namespace.capacity
  premium_messaging_partitions  = var.namespace.partitions
  public_network_access_enabled = false
  local_auth_enabled            = false
  network_rule_set              = { default_action = "Deny", public_network_access_enabled = false, trusted_services_allowed = false }
  tags                          = local.tags
}
resource "azurerm_servicebus_queue" "this" {
  for_each                                = var.queues
  name                                    = each.value.name
  namespace_id                            = local.namespace_id
  max_delivery_count                      = each.value.max_delivery_count
  lock_duration                           = each.value.lock_duration
  default_message_ttl                     = each.value.default_message_ttl
  requires_duplicate_detection            = true
  duplicate_detection_history_time_window = each.value.duplicate_detection_history_time_window
  requires_session                        = each.value.requires_session
  dead_lettering_on_message_expiration    = true
}
resource "azurerm_servicebus_topic" "this" {
  for_each                     = var.topics
  name                         = each.value.name
  namespace_id                 = local.namespace_id
  default_message_ttl          = each.value.default_message_ttl
  requires_duplicate_detection = true
}
resource "azurerm_servicebus_subscription" "this" {
  for_each                             = var.subscriptions
  name                                 = each.value.name
  topic_id                             = try(azurerm_servicebus_topic.this[each.value.topic_key].id, null)
  max_delivery_count                   = each.value.max_delivery_count
  requires_session                     = each.value.requires_session
  dead_lettering_on_message_expiration = true
  depends_on                           = [terraform_data.contract]
}
resource "azurerm_servicebus_subscription_rule" "filter" {
  for_each        = { for k, v in var.subscriptions : k => v if v.sql_filter != null }
  name            = "$Default"
  subscription_id = azurerm_servicebus_subscription.this[each.key].id
  filter_type     = "SqlFilter"
  sql_filter      = each.value.sql_filter
}
resource "azurerm_role_assignment" "access" {
  for_each             = var.access
  principal_id         = each.value.principal_id
  role_definition_name = each.value.role
  scope = each.value.queue_key != null ? try(azurerm_servicebus_queue.this[each.value.queue_key].id, null) : (
    each.value.topic_key != null ? try(azurerm_servicebus_topic.this[each.value.topic_key].id, null) : local.namespace_id
  )
  depends_on = [terraform_data.contract]
}
module "endpoint" {
  source              = "../../../modules/terraform-azurerm-compeer-private-endpoint"
  count               = var.namespace.mode == "create" ? 1 : 0
  name                = var.namespace.private_endpoint.name
  resource_group_name = var.resource_group_name
  location            = var.location
  subnet_id           = var.namespace.private_endpoint.subnet_id
  private_service_connections = [{
    name                           = var.namespace.private_endpoint.name
    is_manual_connection           = false
    private_connection_resource_id = local.namespace_id
    subresource_names              = ["namespace"]
  }]
  private_dns_zone_group = [{ name = "default", private_dns_zone_ids = [var.namespace.private_endpoint.private_dns_zone_id] }]
  tags                   = local.tags
}
module "diagnostics" {
  source                     = "../../../modules/terraform-azurerm-compeer-diagnostic-settings"
  count                      = var.monitoring.diagnostics_owner == "terraform" && var.namespace.mode == "create" ? 1 : 0
  name                       = "central-law"
  target_resource_id         = local.namespace_id
  log_analytics_workspace_id = var.monitoring.log_analytics_workspace_id
  logs                       = { all = { category_group = "allLogs" } }
  metrics                    = { all = { category = "AllMetrics" } }
}
