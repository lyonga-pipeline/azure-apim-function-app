terraform {
  required_version = ">= 1.11.4, < 2.0.0"
}

variable "include_guard" {
  type    = bool
  default = false
}

module "network_routes" {
  source        = "./guard"
  include_guard = var.include_guard
}
