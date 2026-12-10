terraform {
  required_version = "= 1.11.4"
  required_providers {
    tfe         = { source = "hashicorp/tfe", version = "= 0.82.0" }
    azuredevops = { source = "microsoft/azuredevops", version = "= 0.11.0" }
    null        = { source = "hashicorp/null", version = "= 3.3.2" }
    external    = { source = "hashicorp/external", version = "= 2.3.5" }
  }
}

provider "tfe" {
  hostname     = "app.terraform.io"
  organization = var.organization_name
}

provider "azuredevops" {
  org_service_url       = var.azuredevops_org_service_url
  personal_access_token = var.pat_token
}
