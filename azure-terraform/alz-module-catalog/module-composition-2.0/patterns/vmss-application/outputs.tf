output "releases" {
  value = { for key, scale_set in azapi_resource.scale_set : key => {
    id                             = scale_set.id
    name                           = scale_set.name
    image_version_id               = var.releases[key].image_version_id
    gallery_application_version_id = var.releases[key].gallery_application_version_id
    owner                          = var.owner
  } }
}
