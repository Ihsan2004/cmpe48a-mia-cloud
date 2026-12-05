resource "google_compute_network" "mia_vpc" {
  name                    = "mia-vpc"
  auto_create_subnetworks = false
  depends_on              = [google_project_service.enabled_apis]
}

resource "google_compute_subnetwork" "mia_subnet" {
  name                     = "mia-subnet"
  ip_cidr_range            = "10.10.0.0/20"
  region                   = var.region
  network                  = google_compute_network.mia_vpc.id
  private_ip_google_access = true

  secondary_ip_range {
    range_name    = "gke-pods"
    ip_cidr_range = "10.20.0.0/16"
  }

  secondary_ip_range {
    range_name    = "gke-services"
    ip_cidr_range = "10.30.0.0/20"
  }
}

resource "google_compute_router" "mia_router" {
  name    = "mia-router"
  region  = var.region
  network = google_compute_network.mia_vpc.id
}

resource "google_compute_router_nat" "mia_nat" {
  name                               = "mia-nat"
  router                             = google_compute_router.mia_router.name
  region                             = var.region
  nat_ip_allocate_option             = "AUTO_ONLY"
  source_subnetwork_ip_ranges_to_nat = "ALL_SUBNETWORKS_ALL_IP_RANGES"
}

resource "google_compute_global_address" "private_ip_address" {
  name          = "mia-private-service-ip"
  purpose       = "VPC_PEERING"
  address_type  = "INTERNAL"
  prefix_length = 16
  network       = google_compute_network.mia_vpc.id
  depends_on    = [google_project_service.enabled_apis]
}

resource "google_service_networking_connection" "private_vpc_connection" {
  network                 = google_compute_network.mia_vpc.id
  service                 = "servicenetworking.googleapis.com"
  reserved_peering_ranges = [google_compute_global_address.private_ip_address.name]
  depends_on              = [google_project_service.enabled_apis]
}

resource "google_compute_global_address" "ingress_ip" {
  name       = "cmpe48a-ingress-ip"
  depends_on = [google_project_service.enabled_apis]
}

resource "google_compute_firewall" "allow_internal_bot" {
  name    = "mia-allow-internal-bot"
  network = google_compute_network.mia_vpc.name

  allow {
    protocol = "tcp"
    ports    = ["3000"]
  }

  source_ranges = ["10.10.0.0/20", "10.20.0.0/16"]
  target_tags   = ["meeting-bot"]
}

resource "google_compute_firewall" "allow_iap_ssh" {
  name    = "mia-allow-iap-ssh"
  network = google_compute_network.mia_vpc.name

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }

  source_ranges = ["35.235.240.0/20"]
  target_tags   = ["meeting-bot"]
}
