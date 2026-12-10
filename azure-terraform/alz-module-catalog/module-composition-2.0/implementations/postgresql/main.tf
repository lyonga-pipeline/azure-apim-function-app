module "workload" {
  source              = "../../patterns/postgresql"
  location            = var.location
  resource_group_name = var.resource_group_name
  owner               = var.owner
  tags                = var.tags
  monitoring          = var.monitoring
  server              = var.server
  databases           = var.databases
}
