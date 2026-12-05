variable "project_id" {
  description = "GCP Project ID created under the user's account"
  type        = string
}

variable "region" {
  description = "Primary GCP region"
  type        = string
  default     = "europe-west1"
}

variable "zone" {
  description = "Primary GCP compute zone for zonal GKE and GCE VM"
  type        = string
  default     = "europe-west1-b"
}

variable "domain" {
  description = "Public HTTPS domain routed to the GKE Ingress"
  type        = string
  default     = "cmpe48a.syncrun.net"
}

variable "gke_node_count" {
  description = "Number of worker nodes in the zonal GKE node pool"
  type        = number
  default     = 2
}

variable "gke_machine_type" {
  description = "Machine type for GKE worker nodes"
  type        = string
  default     = "e2-medium"
}

variable "gke_disk_size_gb" {
  description = "Boot disk size (GB) per GKE node to keep budget under $300"
  type        = number
  default     = 30
}

variable "bot_machine_type" {
  description = "Machine type for the dedicated GCE meeting-bot VM"
  type        = string
  default     = "e2-medium"
}

variable "bot_disk_size_gb" {
  description = "Boot disk size (GB) for the GCE meeting-bot VM"
  type        = number
  default     = 30
}

variable "db_tier" {
  description = "Cloud SQL PostgreSQL 16 tier"
  type        = string
  default     = "db-g1-small"
}

variable "db_disk_size_gb" {
  description = "Cloud SQL SSD disk size (GB)"
  type        = number
  default     = 20
}

variable "meeting_bot_image_tag" {
  description = "Artifact Registry container image tag for meeting-bot"
  type        = string
  default     = "latest"
}

variable "initial_allowed_signup_emails" {
  description = "Initial comma-separated email allowlist seeded into Secret Manager (safe to update in Secret Manager later)"
  type        = string
  default     = "faikihsan17@gmail.com"
}
