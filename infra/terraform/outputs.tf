output "project_id" {
  value = var.project_id
}

output "region" {
  value = var.region
}

output "zone" {
  value = var.zone
}

output "domain" {
  value = var.domain
}

output "ingress_static_ip" {
  value = google_compute_global_address.ingress_ip.address
}

output "cloud_sql_private_ip" {
  value = google_sql_database_instance.postgres.private_ip_address
}

output "cloud_sql_connection_name" {
  value = google_sql_database_instance.postgres.connection_name
}

output "artifact_registry_url" {
  value = "${var.region}-docker.pkg.dev/${var.project_id}/${google_artifact_registry_repository.mia.repository_id}"
}

output "gke_cluster_name" {
  value = google_container_cluster.mia_gke.name
}

output "meeting_bot_vm_name" {
  value = google_compute_instance.meeting_bot.name
}

output "meeting_bot_internal_ip" {
  value = google_compute_instance.meeting_bot.network_interface[0].network_ip
}

output "meeting_bot_external_ip" {
  value = google_compute_instance.meeting_bot.network_interface[0].access_config[0].nat_ip
}

output "brief_notifier_url" {
  value = google_cloudfunctions2_function.brief_notifier.url
}
