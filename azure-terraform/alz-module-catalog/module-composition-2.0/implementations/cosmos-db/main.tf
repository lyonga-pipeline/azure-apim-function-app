module "workload" {
  source              = "../../patterns/cosmos-db"
  location            = var.location
  resource_group_name = var.resource_group_name
  owner               = var.owner
  tags                = var.tags
  monitoring          = var.monitoring
  account             = var.account
  databases           = var.databases
  access              = var.access
}
