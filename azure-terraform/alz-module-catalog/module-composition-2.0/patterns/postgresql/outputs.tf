output "id" { value = local.target_id }
output "fqdn" { value = azurerm_postgresql_flexible_server.this.fqdn }
output "database_ids" { value = { for k, v in azurerm_postgresql_flexible_server_database.this : k => v.id } }
