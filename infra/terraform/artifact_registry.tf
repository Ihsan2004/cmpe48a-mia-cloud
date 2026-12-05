resource "google_artifact_registry_repository" "mia" {
  location      = var.region
  repository_id = "mia"
  description   = "CMPE 48A MIA Docker container images"
  format        = "DOCKER"
  depends_on    = [google_project_service.enabled_apis]
}
