# Terraform Infrastructure (IaC)

This directory contains the Terraform configurations (**Bonus +5%**) for provisioning all CMPE 48A GCP resources in `europe-west1`:

- **Networking (`network.tf`):** Custom VPC `mia-vpc`, subnet `mia-subnet` (`10.10.0.0/20`) with secondary pod/service CIDRs, Cloud Router + Cloud NAT, Private Service Access peering for Cloud SQL, global static IP `cmpe48a-ingress-ip`, and least-privilege firewall rules (`mia-allow-internal-bot` TCP `3000` only from VPC/pod CIDRs, IAP SSH on TCP `22`).
- **Artifact Registry (`artifact_registry.tf`):** Docker repository `mia` in `europe-west1`.
- **GCP Secret Manager (`secrets.tf`):** Auto-generated internal secrets + user-managed API/OAuth/allowlist secret containers (populated separately via `../../scripts/set_user_secrets.sh`).
- **Cloud SQL (`cloudsql.tf`):** Managed PostgreSQL 16 (`db-g1-small`, `20 GB` `PD_SSD`, private IP only, `max_connections = 100`).
- **Google Kubernetes Engine (`gke.tf`):** Private-node zonal cluster `mia-gke` in `europe-west1-b` with `2 x e2-medium` (`30 GB pd-balanced`) worker pool and HTTP Load Balancing + HPA add-ons.
- **Compute Engine VM (`compute_bot.tf`):** Dedicated `e2-medium` (`30 GB pd-balanced`) VM `mia-meeting-bot` running headless Playwright/Chromium + ElevenLabs Live WebSocket container with Secret Manager bootstrap.
- **Cloud Functions 2nd Gen (`cloud_function.tf`):** Serverless Python `brief-notifier` (`python312`, `256M`, `min_instance_count = 0`) wired to Secret Manager and protected in-app by `X-Internal-Service-Secret`.

## Usage

```bash
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars to set your GCP project_id

export CLOUDSDK_CORE_ACCOUNT=your-gcp-account@gmail.com
export GOOGLE_OAUTH_ACCESS_TOKEN="$(gcloud auth print-access-token)"

terraform init
terraform plan
terraform apply
```
