output "id" { value = local.target_id }
output "oidc_issuer_url" { value = azurerm_kubernetes_cluster.this.oidc_issuer_url }
output "kubelet_object_id" { value = azurerm_kubernetes_cluster.this.kubelet_identity[0].object_id }
output "private_fqdn" { value = azurerm_kubernetes_cluster.this.private_fqdn }
output "user_pool_ids" { value = { for k, v in azurerm_kubernetes_cluster_node_pool.user : k => v.id } }
