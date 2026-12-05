resource "google_sql_database_instance" "postgres" {
  name                = "mia-postgres"
  database_version    = "POSTGRES_16"
  region              = var.region
  deletion_protection = false

  settings {
    tier              = var.db_tier
    edition           = "ENTERPRISE"
    disk_size         = var.db_disk_size_gb
    disk_type         = "PD_SSD"
    availability_type = "ZONAL"

    ip_configuration {
      ipv4_enabled                                  = false
      private_network                               = google_compute_network.mia_vpc.id
      enable_private_path_for_google_cloud_services = true
    }

    database_flags {
      name  = "max_connections"
      value = "100"
    }

    backup_configuration {
      enabled = false
    }
  }

  depends_on = [google_service_networking_connection.private_vpc_connection]
}

resource "google_sql_database" "mia" {
  name     = "mia"
  instance = google_sql_database_instance.postgres.name
}

resource "google_sql_user" "mia" {
  name     = "mia"
  instance = google_sql_database_instance.postgres.name
  password = random_password.db_password.result
}

resource "google_sql_user" "postgres_admin" {
  name     = "postgres"
  instance = google_sql_database_instance.postgres.name
  password = random_password.db_admin_password.result
}
