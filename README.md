# MIA — Cloud-Native Meeting Intelligence Platform (CMPE 48A Term Project)

**Course:** CMPE 48A — Cloud Computing  
**Student:** Faik İhsan Südüpak (`2022400084`)  
**Project Type:** Individual Term Project (+ Terraform IaC Bonus)  
**Target GCP Region:** `europe-west1` (`europe-west1-b`)  
**Live Deployment:** https://cmpe48a.syncrun.net  
**Demo Video (1:45):** https://youtu.be/BIbsF3BxHgI  
**Presentation Slides:** [docs/CMPE48A_MIA_Presentation.pdf](https://github.com/Ihsan2004/cmpe48a-mia-cloud/blob/main/docs/CMPE48A_MIA_Presentation.pdf) ([PPTX](https://github.com/Ihsan2004/cmpe48a-mia-cloud/blob/main/docs/CMPE48A_MIA_Presentation.pptx))

## Overview

**MIA** is a cloud-native AI meeting intelligence and pre-meeting briefing platform integrating **GKE (Kubernetes + HPA)**, a stateful **Compute Engine (GCE) VM**, **Cloud SQL for PostgreSQL 16 (`pgvector`)**, and **Google Cloud Functions (2nd Gen)**, provisioned end-to-end with **Terraform**.

An automated browser bot (`meeting-bot`) joins live online meetings (Google Meet, Microsoft Teams, Zoom), filters silence via local ONNX/WebRTC Voice Activity Detection (VAD), streams 16 kHz PCM audio over WebSocket to the **ElevenLabs Scribe v2 Realtime API**, and writes speaker-attributed `transcript_segments` into PostgreSQL. After the meeting ends, `mia-backend` triggers transcript correction, OpenAI summarization and decision extraction (`mia-search`), `pgvector` indexing, and serverless pre-meeting brief delivery (`brief-notifier`).

All Supabase runtime/build dependencies were removed so the stack runs on standard PostgreSQL + `pgvector` both locally (`docker compose`) and on **Google Cloud Platform (GCP)**.

---

## Repository Layout

```text
cmpe48a-mia-cloud/
├── docker-compose.yml             # Local full-stack orchestration (6 services)
├── env.example                    # Sanitized local environment template (zero secrets)
├── services/
│   ├── backend/                   # Go Fiber REST/WS API, auth guards, calendar sync, workers
│   ├── frontend/                  # React + Vite SPA + Nginx same-origin reverse proxy
│   ├── mia-search/                # Python FastAPI service (psycopg + pgvector + OpenAI)
│   ├── meeting-bot/               # Playwright + Chromium + VAD + ElevenLabs Live WS STT
│   └── cloud-functions/
│       └── brief-notifier/        # Google Cloud Functions 2nd Gen HTTP brief notifier
├── sql/
│   └── 000_init_postgres.sql      # Standalone PostgreSQL 16 + pgvector schema
├── infra/
│   ├── terraform/                 # GCP IaC: VPC, NAT, AR, Secret Manager, Cloud SQL, GKE, VM, CFv2
│   └── k8s/                       # GKE Deployments, Services, BackendConfigs, Ingress, HPA, DB Job
├── scripts/
│   ├── build_push_images.sh       # Cloud Build linux/amd64 container build & Artifact Registry push
│   ├── sync_secrets_and_deploy.sh # Sync GCP Secret Manager -> GKE Secrets + deploy GKE & GCE VM
│   └── set_user_secrets.sh        # Interactive helper to populate user API/OAuth secrets
├── locust/
│   ├── locustfile.py              # External Locust scenarios (GKE Ingress + Cloud Function)
│   ├── run_experiments.sh         # Staged benchmark runner + 5s GKE HPA/top metrics sampler
│   ├── plot_results.py            # Matplotlib chart generator -> docs/charts/
│   └── results/                   # Sanitized benchmark CSV summaries
└── docs/
    ├── architecture-phase1.svg    # Phase 1 tentative architecture diagram
    ├── architecture-final.svg     # Final deployed GCP architecture diagram
    ├── charts/                    # Rendered Locust + HPA performance charts
    ├── CMPE48A_Phase1_Report.pdf  # Phase 1 design & cost report
    ├── CMPE48A_Final_Report.pdf   # Final technical report & evaluation PDF
    ├── DEMO_SCRIPT.md             # ≤ 2-minute demo video shotlist
    └── GCP_DEPLOYMENT_PLAN.md     # Phased implementation & security plan
```

---

## Architecture Mapping (Local Docker -> GCP)

| Component | Local (`docker-compose.yml`) | Deployed GCP Resource (`europe-west1`) |
|---|---|---|
| `mia-frontend`, `mia-backend`, `mia-search` | Containers on `mia-network` | **Zonal Private GKE Cluster (`mia-gke`)** with 2× `e2-medium` (30 GB disk), GCE Ingress + Cloud Load Balancer + Managed SSL, HPA (`1–5` / `1–4` pods) |
| `meeting-bot` | Container with `Xvfb` + `PulseAudio` | **Compute Engine VM (`mia-meeting-bot`)** (`e2-medium`, 30 GB disk), `:3000` firewalled to VPC/pod CIDRs (`10.10.0.0/20`, `10.20.0.0/16`) |
| `brief-notifier` | Local `functions-framework` container | **Cloud Functions (2nd Gen)** (`python312`, 256 MB, `min=0, max=10`) with `X-Internal-Service-Secret` HMAC auth |
| PostgreSQL 16 + `pgvector` | `pgvector/pgvector:pg16` container | **Cloud SQL for PostgreSQL 16** (`db-g1-small` Enterprise, 20 GB SSD) over Private Service Access |
| Credentials & API Keys | Local `.env` (gitignored) | **GCP Secret Manager** (zero credentials committed to Git) |

---

## Option A: Local Quickstart (Docker Compose)

1. Copy the environment template and fill in local credentials:
   ```bash
   cp env.example .env
   ```
2. Build and start all 6 containers:
   ```bash
   docker compose up --build
   ```
3. Open `http://localhost:3000` (with `DISABLE_PASSWORD_SIGNUP=false`, native email/password signup and login work immediately).

---

## Option B: Full GCP Replication (Terraform + GKE + Locust)

### Prerequisites
- `gcloud` CLI, `terraform` (`>= 1.6`), `kubectl`, `gke-gcloud-auth-plugin`, `python3`

### 1. Provision GCP Infrastructure (Terraform IaC)
```bash
cd infra/terraform
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars with your GCP project_id and allowed signup emails

export CLOUDSDK_CORE_ACCOUNT=your-account@gmail.com
export GOOGLE_OAUTH_ACCESS_TOKEN="$(gcloud auth print-access-token)"

terraform init
terraform apply
```

### 2. Populate User API & OAuth Secrets (Optional for Benchmarks, Required for Live AI/OAuth)
```bash
./scripts/set_user_secrets.sh
```

### 3. Build & Push `linux/amd64` Images via Cloud Build
```bash
./scripts/build_push_images.sh
```

### 4. Deploy Kubernetes Workloads, Cloud SQL Schema & Bot VM
```bash
./scripts/sync_secrets_and_deploy.sh
# Once your DNS A record points to `terraform -chdir=infra/terraform output -raw ingress_static_ip`:
# ./scripts/sync_secrets_and_deploy.sh --use-domain
```

### 5. Run External Locust + HPA Performance Benchmarks
```bash
python3 -m venv locust/.venv
locust/.venv/bin/pip install -r locust/requirements.txt
./locust/run_experiments.sh
locust/.venv/bin/python locust/plot_results.py
```

### 6. Clean Teardown (Prevent Ongoing Billing)
```bash
cd infra/terraform
export GOOGLE_OAUTH_ACCESS_TOKEN="$(gcloud auth print-access-token)"
terraform destroy
```
