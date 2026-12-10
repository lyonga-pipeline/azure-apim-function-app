module "workload" {
  source              = "../../patterns/azure-sql"
  location            = var.location
  resource_group_name = var.resource_group_name
  owner               = var.owner
  tags                = var.tags
  server              = var.server
  databases           = var.databases
  monitoring          = var.monitoring
}
