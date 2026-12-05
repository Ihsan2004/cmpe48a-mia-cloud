# CMPE 48A — Autonomous GCP Deployment, Evaluation & Final Report Plan

> **Repository:** `https://github.com/Ihsan2004/cmpe48a-mia-cloud` (Public)  
> **Target Cloud:** Google Cloud Platform (`europe-west1` / `europe-west1-b`)  
> **Target Domain:** `https://cmpe48a.syncrun.net` (Cloudflare DNS-only `A` record -> GKE Ingress static IP + GCP Managed SSL)  
> **Account Policy:** Operate strictly under `faikihsan17@gmail.com` (`--account=faikihsan17@gmail.com` + `CLOUDSDK_CORE_ACCOUNT=faikihsan17@gmail.com` + `GOOGLE_OAUTH_ACCESS_TOKEN`). Never touch `admin@getpha.net` or `~/.config/gcloud/application_default_credentials.json`.

---

## Security & Secret Hygiene Rules

1. **Zero secrets in Git:** Never commit `.env`, `*.tfvars`, `*.tfstate*`, `.terraform/`, service-account JSON keys, or real API keys/passwords. Only `*.example` templates belong in version control.
2. **GCP Secret Manager:** All runtime credentials (`OPENAI_API_KEY`, `ELEVENLABS_API_KEY`, `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET`, `JWT_SECRET`, `DB_PASSWORD`, `MIA_BOT_API_KEY`, `INTERNAL_SERVICE_SHARED_SECRET`, `UNSUBSCRIBE_SIGNING_SECRET`, `LOCUST_PASSWORD`, `ALLOWED_SIGNUP_EMAILS`, optional `SMTP_*`) live in GCP Secret Manager.
3. **Auth & Cost Protection on `cmpe48a.syncrun.net`:**
   - `DISABLE_PASSWORD_SIGNUP=true` blocks `POST /api/auth/signup`, `/api/auth/forgot-password`, and `/api/auth/reset-password` with `403 Forbidden`, preventing anyone from claiming an email via password registration or reset while keeping `POST /api/auth/signin` active for the pre-seeded isolated Locust benchmark account (`DISABLE_PASSWORD_AUTH` stays `"false"`).
   - `ALLOWED_SIGNUP_EMAILS` restricts new user creation across `POST /api/auth/signup`, `GET /api/auth/google/callback`, and `POST /api/auth/google/desktop`, and Google verified-email status (`VerifiedEmail == true` / `EmailVerified == "true"`) is enforced on **all** Google logins (both new and existing users).
   - `mia-search` runs strictly behind GKE `ClusterIP` with `X-Internal-Service-Secret`.
   - `meeting-bot` VM port `3000` firewall admits only VPC subnet + GKE pod CIDR (`10.10.0.0/20`, `10.20.0.0/16`) and enforces `X-Bot-Api-Key`.
   - `brief-notifier` Cloud Function grants Cloud Run `roles/run.invoker` to `allUsers` and enforces constant-time HMAC `X-Internal-Service-Secret` verification inside `main.py` (supporting both `mia-backend`'s `CloudFunctionEmailTransport` and authenticated external Locust bursts).

---

## Phase 1: Backend Auth Hardening (`DISABLE_PASSWORD_SIGNUP` + `ALLOWED_SIGNUP_EMAILS` + Safety Fixes)

- **`services/backend/internal/routes/routes.go`:** Add `DISABLE_PASSWORD_SIGNUP=true` handling returning `403 PASSWORD_SIGNUP_DISABLED` on `/auth/signup`, `/auth/forgot-password`, `/auth/reset-password` while keeping `/auth/signin` active and preserving `DISABLE_PASSWORD_AUTH=true`.
- **`services/backend/internal/handlers/signup_guard.go` (+ tests):**
  - `isEmailAllowedForSignup(email string) bool`: empty env preserves open local dev/tests; comma-separated case-insensitive trim matching when set.
  - `isGoogleEmailVerified(verified *bool) bool` and `isGoogleTokenInfoEmailVerified(verified string) bool` (`strings.EqualFold(strings.TrimSpace(verified), "true")`).
- **Handlers (`auth_native.go`, `auth.go`, `auth_desktop.go`):**
  - Guard `SignUp`, `GoogleCallback`, and `GoogleDesktopSignIn` with `isEmailAllowedForSignup` before `CreateUser`.
  - Enforce verified Google email (`403 EMAIL_NOT_VERIFIED`) for **both** new and existing users in `GoogleCallback` and `GoogleDesktopSignIn` (returning `EmailVerified` from `resolveGoogleIdentity`).
  - Fix the nil-pointer dereference panic in `auth.go` (`Magic link user mismatch` when `user == nil`) and disable unauthenticated `magic_` OAuth state CSRF bypass when `DISABLE_PASSWORD_SIGNUP=true` or `DISABLE_PASSWORD_AUTH=true`.
- **`services/backend/internal/services/auth.go`:** Wrap `EnsureResetTokenTableExists()` in `sync.Once` (when `DB != nil`) so `AuthMiddleware` -> `NewAuthService()` does not execute DDL on every HTTP request under Locust load.
- **`env.example`:** Document `DISABLE_PASSWORD_SIGNUP` and `ALLOWED_SIGNUP_EMAILS`.
- **Verification Gate:** `cd services/backend && go vet ./... && go test -short ./...`, unbiased review, commit & push.

---

## Phase 2: Terraform IaC (`infra/terraform/`) — Full GCP Infrastructure (+5% Bonus)

- **Compute & Network Architecture (`europe-west1` / `europe-west1-b`):**
  - Custom VPC `mia-vpc`, subnet `mia-subnet` (`10.10.0.0/20`), secondary GKE pod (`10.20.0.0/16`) and service (`10.30.0.0/20`) ranges.
  - Cloud Router + Cloud NAT (`mia-router`, `mia-nat`) for outbound internet from private GKE nodes without per-node external IPs.
  - Private Service Access peering for Cloud SQL private IP.
  - Global static external IP `cmpe48a-ingress-ip` for GKE L7 Ingress.
  - Firewall rules: `mia-allow-internal-bot` (TCP `3000` strictly from `10.10.0.0/20` + `10.20.0.0/16` -> `meeting-bot` tag) and `mia-allow-iap-ssh` (TCP `22` from `35.235.240.0/20` -> `meeting-bot` tag).
- **Managed Services:**
  - Artifact Registry Docker repository `mia` (`europe-west1`).
  - Cloud SQL PostgreSQL 16 (`db-g1-small`, `20 GB` `PD_SSD`, private IP only, `database_flags { name = "max_connections", value = "100" }`, `deletion_protection = false`).
  - Zonal GKE cluster `mia-gke` in `europe-west1-b` with private nodes and dedicated node pool `mia-pool` (`2 x e2-medium`, `30 GB pd-balanced` boot disk, custom minimal SA).
  - GCE VM `mia-meeting-bot` (`e2-medium`, `30 GB pd-balanced`, Ubuntu 22.04 LTS, tag `meeting-bot`, external IP for WebRTC/ElevenLabs WS, custom SA `mia-bot-vm-sa`, idempotent startup & `/usr/local/bin/refresh-mia-bot.sh` running `--shm-size=1g`, `DATABASE_SSL=false`, `MAX_CONCURRENT_MEETINGS=1`).
  - 2nd Gen Cloud Function `brief-notifier` (`python312` matching `brief-notifier/README.md`, `256M`, `min_instance_count = 0`, `max_instance_count = 10`, SA `mia-brief-notifier-sa`, Secret Manager env bindings, Cloud Run `roles/run.invoker` for `allUsers` + in-app `X-Internal-Service-Secret`).
  - GCP Secret Manager resources (`random_password` for internal/DB/JWT/Locust secrets; user-managed secrets initialized with `ignore_changes = [secret_data]`).
- **Verification Gate:** Install missing CLI tools (`terraform`, `gke-gcloud-auth-plugin`), run `terraform init -backend=false && terraform validate && terraform fmt -check`, unbiased review, commit & push.

---

## Phase 3: Kubernetes Manifests (`infra/k8s/`) & Automation Scripts (`scripts/`)

- **`infra/k8s/`:**
  - `namespace.yaml` (`mia`), `backend-config.yaml` (`mia-backend-config` with `healthCheck: /health` port `8080` and `timeoutSec: 3600` for `/ws/*`; `mia-frontend-config` with `healthCheck: /` port `80`), `managed-cert.yaml` (`cmpe48a.syncrun.net`), `configmap.yaml.tpl`, `secrets.example.yaml`.
  - ConfigMap includes `DB_MAX_CONNS=10`, `DB_MIN_CONNS=2`, `LEGACY_BOT_COMPLETION_TRIGGER=true`, `DISABLE_PASSWORD_SIGNUP=true`, `DISABLE_PASSWORD_AUTH=false`, `ELEVENLABS_API_KEY=""`.
  - `mia-search.yaml` (`100m`/`256Mi` requests, `400m`/`512Mi` limits, `ClusterIP :8000`, HPA `1–4` @ 50% CPU).
  - `mia-backend.yaml` (`100m`/`128Mi` requests, `400m`/`512Mi` limits, `/health` probes, `ClusterIP :8080` with `BackendConfig` annotation, HPA `1–5` @ 50% CPU).
  - `mia-frontend.yaml` (`50m`/`64Mi` requests, `200m`/`192Mi` limits, `/` probes, `ClusterIP :80` with `BackendConfig` annotation).
  - `ingress.yaml` (GCE Ingress with `cmpe48a-ingress-ip`, `cmpe48a-cert`, `kubernetes.io/ingress.allow-http: "true"` kept open pre-DNS, `pathType: Prefix` routing `/api`, `/ws`, `/health` -> `mia-backend:8080`, `/` -> `mia-frontend:80`).
  - `db-init-job.yaml`: connects as `postgres` first to set `ALTER DATABASE mia OWNER TO mia; GRANT ALL ON SCHEMA public TO mia;` and create `pgcrypto`/`vector` extensions; then checks `SELECT to_regclass('public.users')` and applies `sql/000_init_postgres.sql` **as user `mia`** (guaranteeing `mia` owns all tables/indexes including `password_reset_tokens`) only when uninitialized; idempotently seeds `locust@cmpe48a.syncrun.net` with bcrypt hash from Secret Manager, mandatory `1.0` `user_consents` rows, and sample meetings/decisions.
- **`scripts/`:**
  - `scripts/build_push_images.sh` (`linux/amd64` images pushed to Artifact Registry, including `services/meeting-bot/Dockerfile.production`).
  - `scripts/sync_secrets_and_deploy.sh` (reads Terraform outputs + Secret Manager, applies K8s Secret/ConfigMap/DB-init Job/workloads, refreshes `meeting-bot` VM via IAP SSH with `MIA_BACKEND_URL` defaulting to `http://<INGRESS_STATIC_IP>` pre-DNS or `https://cmpe48a.syncrun.net` once DNS is configured).
  - `scripts/set_user_secrets.sh` (interactive/CLI helper to safely update user API keys, OAuth client, allowlist emails, and optional SMTP in Secret Manager).
- **Verification Gate:** Validate K8s YAML syntax (`kubectl apply --dry-run=client` / YAML parser) & `bash -n scripts/*.sh`, unbiased review, commit & push.

---

## Phase 4: Locust Load Testing Suite & Charting (`locust/`)

- **`locust/locustfile.py`:** Authenticates **once per Locust process** via `@events.test_start.add_listener` on `POST /api/auth/signin` (with ~20m periodic refresh for the 30m JWT TTL) to avoid tripping `authRateLimiter(10, time.Minute)` from a single client IP. Simulates weighted realistic endpoints (`/`, `/api/auth/me`, `/api/meetings`, `/api/briefs/upcoming`, `/api/chains`, `/api/flows/data`, `/api/profile`, `/api/usage/me`, `/api/consents/status`) without triggering paid OpenAI/ElevenLabs calls, plus optional `BriefNotifierUser` testing dry-run Cloud Function bursts with `X-Internal-Service-Secret`.
- **`locust/run_experiments.sh`:** Runs staged load tests (`10`, `50`, `120+` users + Cloud Function burst) while sampling `kubectl top pods/nodes` & `kubectl get hpa` every 5s into CSVs.
- **`locust/plot_results.py`:** Generates publication-grade charts in `docs/charts/` (`latency_throughput.png`, `hpa_scaling_timeline.png`, `error_rate_and_endpoints.png`).
- **Verification Gate:** Create `locust/.venv`, install dependencies, verify script syntax & CLI execution, unbiased review, commit & push.

---

## Phase 5: Live GCP Provisioning & Deployment (Autonomous)

- Create isolated project under `faikihsan17@gmail.com` (`cmpe48a-mia-cloud` or fallback unique ID) and link billing account `01D541-B59E8E-C2CAC5`. Verify ADC stays untouched (`admin@getpha.net` untouched).
- Provision full GCP infra via `terraform apply` using `GOOGLE_OAUTH_ACCESS_TOKEN`.
- Build/push `linux/amd64` container images, run `sync_secrets_and_deploy.sh`, wait for DB init Job + GKE deployments + GCE Ingress healthy + GCE VM `meeting-bot` healthy.
- Run live E2E verification (`/` 200, `/health` 200, `/api/auth/signup` 403, `/api/auth/signin` 200, `/api/meetings` 200, `mia-search` healthy, `meeting-bot` `:3000` reachable internally, `brief-notifier` 401 without secret / 200 dry-run with secret).
- **Verification Gate:** Unbiased review of live infra/security state -> Fix -> Commit & Push.

---

## Phase 6: Live Locust + HPA Experiments & Charts (Autonomous)

- Verify `metrics-server` metrics in GKE (`kubectl -n mia top pods`, `kubectl -n mia get hpa`).
- Execute `locust/run_experiments.sh` externally against live Ingress & Cloud Function; ensure real HPA scale-out is observed and recorded.
- Generate `docs/charts/*.png` via `locust/plot_results.py` and visually inspect all charts via `read_file`.
- **Verification Gate:** Unbiased review of data/charts -> Fix -> Commit & Push.

---

## Phase 7: Final Technical Report PDF, README, Demo Script & Clean Handoff

- Create `docs/architecture-final.svg` matching deployed GCP topology.
- Generate `docs/CMPE48A_Final_Report.pdf` (and root copy `../CMPE48A_Final_Report.pdf`) covering architecture, deployment walkthrough, Locust design & variables, embedded performance charts, bottleneck/scaling analysis, and `$300` cost compliance.
- Visually inspect every page of `docs/CMPE48A_Final_Report.pdf` via `read_file` AND run an unbiased subagent review; fix any issues.
- Update `README.md` with full reproducibility steps and write `docs/DEMO_SCRIPT.md` (`<= 2 min` video shotlist).
- Final git cleanliness/secret check, push to `origin/main`, and present concise handoff steps (Cloudflare DNS `A` record, Google OAuth Redirect URI, `./scripts/set_user_secrets.sh`, demo & `terraform destroy`).
