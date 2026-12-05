# MIA: Cloud-Native Meeting Intelligence Platform — Demo Script (≤ 2 Minutes)

> Target Duration: **1 min 45 sec – 1 min 55 sec**  
> Live Endpoint: `https://cmpe48a.syncrun.net` (`136.81.26.160`)

## Pre-Recording Checklist (Do Once Before Recording)
1. Confirm Cloudflare DNS `A` record points `cmpe48a.syncrun.net` -> `136.81.26.160` (`DNS only` / grey cloud).
2. Confirm Google Cloud OAuth Client has `https://cmpe48a.syncrun.net/auth/callback` in Authorized Redirect URIs.
3. Confirm secrets are populated via `./scripts/set_user_secrets.sh` and synced via `./scripts/sync_secrets_and_deploy.sh --use-domain`.
4. Confirm `kubectl -n mia get managedcertificate` shows `Active`.

---

## Shot-by-Shot Script

### [0:00 – 0:20] Cloud Topology & Infrastructure-as-Code (20s)
- **Visual:** Split terminal showing `infra/terraform/` outputs + `kubectl -n mia get pods,hpa,ingress` + GCP Console GKE/Cloud SQL/VM/Cloud Function tabs.
- **Narration:** *"Hi, I'm Faik İhsan Südüpak. This is MIA, a cloud-native meeting intelligence platform deployed on GCP in `europe-west1` using Terraform IaC, GKE with HPA, a dedicated Compute Engine VM, Cloud SQL with pgvector, and a 2nd Gen Cloud Function."*

### [0:20 – 0:50] Security Guard + Live Application Flow (`cmpe48a.syncrun.net`) (30s)
- **Visual:** Browser at `https://cmpe48a.syncrun.net`:
  1. Show a quick curl/terminal check or UI confirming unauthorized email signup is blocked (`403 PASSWORD_SIGNUP_DISABLED`).
  2. Click **"Sign in with Google"** with your allowlisted account (`faikihsan17@gmail.com`) -> show synced Google Calendar events and past meeting summaries/decisions.
- **Narration:** *"Public password signup is disabled and OAuth registration is gated by `ALLOWED_SIGNUP_EMAILS` plus verified Google emails, while all API credentials live in GCP Secret Manager."*

### [0:50 – 1:25] Stateful GCE Meeting Bot & Serverless Cloud Function (35s)
- **Visual:**
  1. Paste a live Google Meet test URL -> dispatch `meeting-bot` -> run `gcloud compute ssh mia-meeting-bot --zone=europe-west1-b --tunnel-through-iap --command="sudo docker ps && sudo docker logs --tail 15 mia-meeting-bot"` showing Chromium + VAD + ElevenLabs Live WebSocket streaming transcript segments.
  2. Show `brief-notifier` Cloud Function (`curl` dry-run returning `200 {"dry_run": true}` with `X-Internal-Service-Secret`, and `401` without it).
- **Narration:** *"Stateful 30–60 minute WebRTC meetings run on an isolated `e2-medium` GCE VM locked down to internal VPC CIDRs, while pre-meeting email delivery scales from zero via a 2nd Gen Cloud Function."*

### [1:25 – 1:55] Locust Load Evaluation & Live GKE HPA Scaling (30s)
- **Visual:** Show `docs/charts/hpa_scaling_timeline.png` & `docs/charts/latency_throughput.png` (or run quick `kubectl -n mia get hpa` during burst).
- **Narration:** *"In external Locust load testing from 10 to 150 concurrent users, `mia-backend` sustained 882.9 requests/sec at 120ms p95 latency and 0.00% errors while GKE HPA scaled pods from 1 up to 5—keeping projected 2-month term spend well inside the $300 GCP trial credit."*
