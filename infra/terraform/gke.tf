resource "google_service_account" "gke_nodes" {
  account_id   = "mia-gke-node-sa"
  display_name = "GKE Worker Node Service Account"
  depends_on   = [google_project_service.enabled_apis]
}

resource "google_project_iam_member" "gke_node_roles" {
  for_each = toset([
    "roles/artifactregistry.reader",
    "roles/logging.logWriter",
    "roles/monitoring.metricWriter",
    "roles/monitoring.viewer",
  ])
  project = var.project_id
  role    = each.value
  member  = "serviceAccount:${google_service_account.gke_nodes.email}"
}

resource "google_container_cluster" "mia_gke" {
  name                     = "mia-gke"
  location                 = var.zone
  remove_default_node_pool = true
  initial_node_count       = 1
  deletion_protection      = false

  network    = google_compute_network.mia_vpc.name
  subnetwork = google_compute_subnetwork.mia_subnet.name

  ip_allocation_policy {
    cluster_secondary_range_name  = "gke-pods"
    services_secondary_range_name = "gke-services"
  }

  private_cluster_config {
    enable_private_nodes    = true
    enable_private_endpoint = false
    master_ipv4_cidr_block  = "172.16.0.0/28"
  }

  addons_config {
    http_load_balancing {
      disabled = false
    }
    horizontal_pod_autoscaling {
      disabled = false
    }
  }

  monitoring_config {
    enable_components = ["SYSTEM_COMPONENTS"]
  }

  depends_on = [
    google_project_service.enabled_apis,
    google_compute_router_nat.mia_nat,
  ]
}

resource "google_container_node_pool" "mia_pool" {
  name       = "mia-pool"
  location   = var.zone
  cluster    = google_container_cluster.mia_gke.name
  node_count = var.gke_node_count

  node_config {
    machine_type    = var.gke_machine_type
    disk_type       = "pd-balanced"
    disk_size_gb    = var.gke_disk_size_gb
    service_account = google_service_account.gke_nodes.email
    oauth_scopes    = ["https://www.googleapis.com/auth/cloud-platform"]
    tags            = ["gke-node"]
  }

  management {
    auto_repair  = true
    auto_upgrade = true
  }

  depends_on = [google_project_iam_member.gke_node_roles]
}
