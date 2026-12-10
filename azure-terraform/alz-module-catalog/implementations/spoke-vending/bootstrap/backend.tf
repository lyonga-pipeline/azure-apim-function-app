terraform {
  cloud {
    hostname     = "app.terraform.io"
    organization = "Compeer-Financial-Services"
    workspaces {
      name = "compeer-spoke-self-service-bootstrap"
    }
  }
}
