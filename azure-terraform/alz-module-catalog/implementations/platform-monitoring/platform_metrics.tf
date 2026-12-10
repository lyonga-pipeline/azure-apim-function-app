locals {
  native_profile_namespaces = {
    expressroute  = "Microsoft.Network/expressRouteCircuits"
    firewall_vm   = "Microsoft.Compute/virtualMachines"
    load_balancer = "Microsoft.Network/loadBalancers"
    key_vault     = "Microsoft.KeyVault/vaults"
    logic_app     = "Microsoft.Logic/workflows"
    ddos_ip       = "Microsoft.Network/publicIPAddresses"
  }
  native_profile_specs = {
    expressroute = [
      { metric = "BgpAvailability", aggregation = "Average", operator = "LessThan", threshold = 100, severity = 1, window = "PT5M" },
      { metric = "ArpAvailability", aggregation = "Average", operator = "LessThan", threshold = 100, severity = 1, window = "PT5M" },
      { metric = "BitsInPerSecond", aggregation = "Average", operator = "GreaterThan", threshold = 0.8, severity = 2, window = "PT15M" },
      { metric = "BitsOutPerSecond", aggregation = "Average", operator = "GreaterThan", threshold = 0.8, severity = 2, window = "PT15M" },
    ]
    firewall_vm = [
      { metric = "VmAvailabilityMetric", aggregation = "Average", operator = "LessThan", threshold = 1, severity = 1, window = "PT5M" },
      { metric = "Percentage CPU", aggregation = "Average", operator = "GreaterThan", threshold = 80, severity = 2, window = "PT15M" },
    ]
    load_balancer = [
      { metric = "DipAvailability", aggregation = "Average", operator = "LessThan", threshold = 100, severity = 1, window = "PT5M" },
      { metric = "VipAvailability", aggregation = "Average", operator = "LessThan", threshold = 100, severity = 1, window = "PT5M" },
    ]
    key_vault = [
      { metric = "Availability", aggregation = "Average", operator = "LessThan", threshold = 99.9, severity = 2, window = "PT5M" },
      { metric = "ServiceApiLatency", aggregation = "Average", operator = "GreaterThan", threshold = 1000, severity = 2, window = "PT5M" },
      { metric = "SaturationShoebox", aggregation = "Average", operator = "GreaterThan", threshold = 75, severity = 2, window = "PT5M" },
    ]
    logic_app = [
      { metric = "RunsFailed", aggregation = "Total", operator = "GreaterThan", threshold = 0, severity = 2, window = "PT5M" },
    ]
    ddos_ip = [
      { metric = "IfUnderDDoSAttack", aggregation = "Maximum", operator = "GreaterThan", threshold = 0, severity = 1, window = "PT5M" },
    ]
  }
  platform_profile_alerts = merge({}, [for key, profile in var.platform_metric_profiles : {
    for spec in lookup(local.native_profile_specs, profile.kind, []) : "profile-${key}-${replace(lower(spec.metric), " ", "-")}" => {
      name                     = "${local.prefix}-${key}-${replace(lower(spec.metric), " ", "-")}"
      scopes                   = toset([profile.resource_id])
      metric_namespace         = local.native_profile_namespaces[profile.kind]
      metric_name              = spec.metric
      aggregation              = spec.aggregation
      operator                 = spec.operator
      threshold                = contains(["BitsInPerSecond", "BitsOutPerSecond"], spec.metric) ? spec.threshold * coalesce(profile.bandwidth_mbps, 1) * 1000000 : spec.threshold
      severity                 = spec.severity
      frequency                = "PT1M"
      window_size              = spec.window
      target_resource_type     = null
      target_resource_location = null
      dimensions               = profile.kind == "expressroute" ? { peering = { name = "PeeringType", operator = "Include", values = ["*"] }, peer = { name = "Peer", operator = "Include", values = ["*"] } } : {}
    }
  }]...)
}
