resource "google_service_account" "bot_vm" {
  account_id   = "mia-bot-vm-sa"
  display_name = "GCE Meeting Bot VM Service Account"
  depends_on   = [google_project_service.enabled_apis]
}

resource "google_project_iam_member" "bot_vm_ar_reader" {
  project = var.project_id
  role    = "roles/artifactregistry.reader"
  member  = "serviceAccount:${google_service_account.bot_vm.email}"
}

resource "google_project_iam_member" "bot_vm_log_writer" {
  project = var.project_id
  role    = "roles/logging.logWriter"
  member  = "serviceAccount:${google_service_account.bot_vm.email}"
}

resource "google_secret_manager_secret_iam_member" "bot_vm_db_password" {
  secret_id = google_secret_manager_secret.generated["mia-db-password"].secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.bot_vm.email}"
}

resource "google_secret_manager_secret_iam_member" "bot_vm_api_key" {
  secret_id = google_secret_manager_secret.generated["mia-bot-api-key"].secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.bot_vm.email}"
}

resource "google_secret_manager_secret_iam_member" "bot_vm_elevenlabs" {
  secret_id = google_secret_manager_secret.user_managed["mia-elevenlabs-api-key"].secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.bot_vm.email}"
}

resource "google_compute_instance" "meeting_bot" {
  name         = "mia-meeting-bot"
  machine_type = var.bot_machine_type
  zone         = var.zone
  tags         = ["meeting-bot"]

  boot_disk {
    initialize_params {
      image = "ubuntu-os-cloud/ubuntu-2204-lts"
      size  = var.bot_disk_size_gb
      type  = "pd-balanced"
    }
  }

  network_interface {
    subnetwork = google_compute_subnetwork.mia_subnet.id
    access_config {}
  }

  service_account {
    email  = google_service_account.bot_vm.email
    scopes = ["cloud-platform"]
  }

  metadata_startup_script = templatefile("${path.module}/scripts/bot_startup.sh.tpl", {
    project_id            = var.project_id
    region                = var.region
    artifact_registry_url = "${var.region}-docker.pkg.dev/${var.project_id}/${google_artifact_registry_repository.mia.repository_id}"
    image_tag             = var.meeting_bot_image_tag
    cloud_sql_private_ip  = google_sql_database_instance.postgres.private_ip_address
    default_backend_url   = "http://${google_compute_global_address.ingress_ip.address}"
  })

  depends_on = [
    google_secret_manager_secret_version.generated,
    google_secret_manager_secret_version.user_managed_initial,
    google_secret_manager_secret_iam_member.bot_vm_db_password,
    google_secret_manager_secret_iam_member.bot_vm_api_key,
    google_secret_manager_secret_iam_member.bot_vm_elevenlabs,
    google_project_iam_member.bot_vm_ar_reader,
    google_sql_user.mia,
  ]
}
