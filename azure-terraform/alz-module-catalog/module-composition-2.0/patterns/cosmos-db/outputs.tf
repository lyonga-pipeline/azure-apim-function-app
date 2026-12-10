output "id" { value = local.target_id }
output "endpoint" { value = azurerm_cosmosdb_account.this.endpoint }
output "database_ids" { value = { for k, v in azurerm_cosmosdb_sql_database.this : k => v.id } }
