variable "organization_name" { type = string }
variable "project_name" { type = string }
variable "platform_team_id" { type = string }
variable "project_config" {
  type = object({ description = string, tags = map(string) })
}
