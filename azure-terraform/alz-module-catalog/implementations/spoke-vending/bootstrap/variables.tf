variable "organization_name" {
  type    = string
  default = "Compeer-Financial-Services"
}

variable "azuredevops_org_service_url" {
  type    = string
  default = "https://dev.azure.com/Compeer-financial-cloud"
}

variable "pat_token" {
  description = "Protected bootstrap-only Azure DevOps credential. Never store in Git."
  type        = string
  sensitive   = true
}
