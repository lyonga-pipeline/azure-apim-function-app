module "workload" {
  source              = "../../patterns/service-bus"
  location            = var.location
  resource_group_name = var.resource_group_name
  owner               = var.owner
  tags                = var.tags
  namespace           = var.namespace
  queues              = var.queues
  topics              = var.topics
  subscriptions       = var.subscriptions
  access              = var.access
  monitoring          = var.monitoring
}
