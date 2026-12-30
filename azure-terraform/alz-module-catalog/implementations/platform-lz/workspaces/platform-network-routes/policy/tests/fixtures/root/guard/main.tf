# Built-in Terraform resource only; this fixture cannot call Azure or HCP.
variable "include_guard" {
  type = bool
}

resource "terraform_data" "inventory" {
  count = var.include_guard ? 1 : 0
}
