# ==============================================================================
# Auto-generated internal secrets (stored in GCP Secret Manager)
# ==============================================================================

resource "random_password" "db_password" {
  length  = 28
  special = false
}

resource "random_password" "db_admin_password" {
  length  = 28
  special = false
}

resource "random_password" "jwt_secret" {
  length  = 48
  special = false
}

resource "random_password" "bot_api_key" {
  length  = 32
  special = false
}

resource "random_password" "internal_service_secret" {
  length  = 32
  special = false
}

resource "random_password" "unsubscribe_secret" {
  length  = 32
  special = false
}

resource "random_password" "locust_password" {
  length  = 24
  special = false
}

locals {
  generated_secrets = {
    "mia-db-password"             = random_password.db_password.result
    "mia-db-admin-password"       = random_password.db_admin_password.result
    "mia-jwt-secret"              = random_password.jwt_secret.result
    "mia-bot-api-key"             = random_password.bot_api_key.result
    "mia-internal-service-secret" = random_password.internal_service_secret.result
    "mia-unsubscribe-secret"      = random_password.unsubscribe_secret.result
    "mia-locust-password"         = random_password.locust_password.result
  }

  # User-managed secret containers: Terraform seeds an initial non-secret value once;
  # subsequent values added via `./scripts/set_user_secrets.sh` or Cloud Console are preserved.
  user_secrets = {
    "mia-openai-api-key"        = "placeholder"
    "mia-elevenlabs-api-key"    = "placeholder"
    "mia-google-client-id"      = "placeholder"
    "mia-google-client-secret"  = "placeholder"
    "mia-allowed-signup-emails" = var.initial_allowed_signup_emails
    "mia-smtp-host"             = " "
    "mia-smtp-user"             = " "
    "mia-smtp-password"         = " "
    "mia-smtp-from"             = "noreply@cmpe48a.syncrun.net"
  }
}

resource "google_secret_manager_secret" "generated" {
  for_each  = local.generated_secrets
  secret_id = each.key

  replication {
    auto {}
  }

  depends_on = [google_project_service.enabled_apis]
}

resource "google_secret_manager_secret_version" "generated" {
  for_each    = local.generated_secrets
  secret      = google_secret_manager_secret.generated[each.key].id
  secret_data = each.value
}

resource "google_secret_manager_secret" "user_managed" {
  for_each  = local.user_secrets
  secret_id = each.key

  replication {
    auto {}
  }

  depends_on = [google_project_service.enabled_apis]
}

resource "google_secret_manager_secret_version" "user_managed_initial" {
  for_each    = local.user_secrets
  secret      = google_secret_manager_secret.user_managed[each.key].id
  secret_data = each.value

  lifecycle {
    ignore_changes = [secret_data]
  }
}
