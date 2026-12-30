variable "tenant_id" {
  description = "Approved Entra tenant UUID; required for any nonempty inventory."
  type        = string
  default     = null
}
variable "execution_subscription_id" {
  description = "Provider context only. Each full route-table ID selects its actual subscription."
  type        = string
  default     = null
}
variable "allowed_subscription_ids" {
  description = "Approved target subscriptions in the same tenant."
  type        = set(string)
  default     = []
}
variable "producers" {
  description = "Existing HCP table-owner workspaces, keyed organization/workspace objects."
  type        = map(object({ organization = string, workspace = string }))
  default     = {}
}
# The pattern owns the detailed object types and validation for these inputs.
variable "route_tables" {
  description = "Existing approved tables with hub/spoke role, subscription_id, producer_key/output_key or resource_id, route_sets and ownership_handoff_confirmed."
  type        = any
  default     = {}
}
variable "route_sets" {
  description = "Route definitions entered once: set key -> route key -> address_prefix, next_hop_type, optional next_hop_key/IP and name."
  type        = any
  default     = {}
}
variable "next_hops" {
  description = "Named verified IPv4 appliance/ILB frontend addresses."
  type        = map(string)
  default     = {}
}
variable "deployment_controls" {
  description = "Recorded external approval, exclusive ownership and protected shared-network gate evidence."
  type = object({
    approval_reference           = string
    exclusive_ownership_verified = bool
    shared_network_gate_verified = bool
  })
  default = { approval_reference = "", exclusive_ownership_verified = false, shared_network_gate_verified = false }
}
variable "allow_local_cli_auth" {
  description = "Explicit approved local exception. Keep false in HCP."
  type        = bool
  default     = false
}
variable "tfc_azure_dynamic_credentials" {
  description = "HCP-injected credential file paths; never put tokens/secrets in tfvars."
  type = object({
    default = object({ client_id_file_path = string, oidc_token_file_path = string })
    aliases = map(object({ client_id_file_path = string, oidc_token_file_path = string }))
  })
  default = null
}
