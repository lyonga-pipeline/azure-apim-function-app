output "databases" {
  value = { for k, v in module.database : k => { id = v.id, owner = var.owner } }
}
output "server_id" { value = local.server_id }
