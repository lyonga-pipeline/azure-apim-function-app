module "workload" {
  source              = "../../patterns/container-apps"
  location            = var.location
  resource_group_name = var.resource_group_name
  owner               = var.owner
  tags                = var.tags
  monitoring          = var.monitoring
  environment         = var.environment
  applications        = var.applications
}
