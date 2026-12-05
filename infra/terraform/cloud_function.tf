resource "google_service_account" "brief_notifier" {
  account_id   = "mia-brief-notifier-sa"
  display_name = "Cloud Function Brief Notifier Service Account"
  depends_on   = [google_project_service.enabled_apis]
}

locals {
  cf_secret_ids = {
    internal_secret = google_secret_manager_secret.generated["mia-internal-service-secret"].secret_id
    smtp_host       = google_secret_manager_secret.user_managed["mia-smtp-host"].secret_id
    smtp_user       = google_secret_manager_secret.user_managed["mia-smtp-user"].secret_id
    smtp_password   = google_secret_manager_secret.user_managed["mia-smtp-password"].secret_id
    smtp_from       = google_secret_manager_secret.user_managed["mia-smtp-from"].secret_id
  }
}

resource "google_secret_manager_secret_iam_member" "cf_secret_access" {
  for_each  = local.cf_secret_ids
  secret_id = each.value
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.brief_notifier.email}"
}

resource "google_storage_bucket" "cf_source" {
  name                        = "cmpe48a-cf-src-${var.project_id}"
  location                    = var.region
  uniform_bucket_level_access = true
  force_destroy               = true
  depends_on                  = [google_project_service.enabled_apis]
}

data "archive_file" "brief_notifier_zip" {
  type        = "zip"
  source_dir  = "${path.module}/../../services/cloud-functions/brief-notifier"
  output_path = "${path.module}/.terraform-brief-notifier.zip"
  excludes = [
    "__pycache__",
    "__pycache__/**",
    "**/__pycache__/**",
    "**/*.pyc",
    ".pytest_cache",
    ".pytest_cache/**",
    "test_main.py",
    "Dockerfile",
    ".gcloudignore",
    "README.md",
  ]
}

resource "google_storage_bucket_object" "brief_notifier_zip" {
  name   = "brief-notifier-${data.archive_file.brief_notifier_zip.output_md5}.zip"
  bucket = google_storage_bucket.cf_source.name
  source = data.archive_file.brief_notifier_zip.output_path
}

resource "google_cloudfunctions2_function" "brief_notifier" {
  name     = "brief-notifier"
  location = var.region

  build_config {
    runtime     = "python312"
    entry_point = "brief_notifier"
    source {
      storage_source {
        bucket = google_storage_bucket.cf_source.name
        object = google_storage_bucket_object.brief_notifier_zip.name
      }
    }
  }

  service_config {
    max_instance_count    = 10
    min_instance_count    = 0
    available_memory      = "256M"
    timeout_seconds       = 60
    ingress_settings      = "ALLOW_ALL"
    service_account_email = google_service_account.brief_notifier.email

    environment_variables = {
      SMTP_PORT      = "587"
      SMTP_FROM_NAME = "MIA Meeting Assistant"
    }

    secret_environment_variables {
      key        = "INTERNAL_SERVICE_SHARED_SECRET"
      project_id = var.project_id
      secret     = google_secret_manager_secret.generated["mia-internal-service-secret"].secret_id
      version    = "latest"
    }

    secret_environment_variables {
      key        = "SMTP_HOST"
      project_id = var.project_id
      secret     = google_secret_manager_secret.user_managed["mia-smtp-host"].secret_id
      version    = "latest"
    }

    secret_environment_variables {
      key        = "SMTP_USER"
      project_id = var.project_id
      secret     = google_secret_manager_secret.user_managed["mia-smtp-user"].secret_id
      version    = "latest"
    }

    secret_environment_variables {
      key        = "SMTP_PASSWORD"
      project_id = var.project_id
      secret     = google_secret_manager_secret.user_managed["mia-smtp-password"].secret_id
      version    = "latest"
    }

    secret_environment_variables {
      key        = "SMTP_FROM_EMAIL"
      project_id = var.project_id
      secret     = google_secret_manager_secret.user_managed["mia-smtp-from"].secret_id
      version    = "latest"
    }
  }

  depends_on = [
    google_project_service.enabled_apis,
    google_secret_manager_secret_iam_member.cf_secret_access,
    google_secret_manager_secret_version.generated,
    google_secret_manager_secret_version.user_managed_initial,
  ]
}

# Cloud Run underlay accepts unauthenticated HTTP requests; main.py enforces
# constant-time HMAC verification on X-Internal-Service-Secret.
resource "google_cloud_run_service_iam_member" "brief_notifier_invoker" {
  project  = google_cloudfunctions2_function.brief_notifier.project
  location = google_cloudfunctions2_function.brief_notifier.location
  service  = google_cloudfunctions2_function.brief_notifier.name
  role     = "roles/run.invoker"
  member   = "allUsers"
}
