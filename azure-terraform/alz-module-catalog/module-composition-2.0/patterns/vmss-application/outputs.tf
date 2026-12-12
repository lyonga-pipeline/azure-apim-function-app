output "releases" {
  value = { for key, scale_set in azapi_resource.scale_set : key => {
    id                             = scale_set.id
    name                           = scale_set.name
    image_version_id               = var.releases[key].image_version_id
    gallery_application_version_id = var.releases[key].gallery_application_version_id
    owner                          = var.owner
  } }
}

output "recovery_configuration" {
  description = "Separate configured probe/health and repair timers; not measured detection time or an RTO/RPO guarantee."
  value = {
    health_extension = {
      interval_seconds     = local.health_extension.properties.settings.intervalInSeconds
      consecutive_probes   = local.health_extension.properties.settings.numberOfProbes
      grace_period_seconds = local.health_extension.properties.settings.gracePeriod
    }
    automatic_repairs      = local.automatic_repairs
    live_recovery_verified = false
  }
}
