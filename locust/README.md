# Locust Load Testing & Performance Evaluation (`locust/`)

This directory implements the external load testing suite for evaluating MIA on Google Cloud Platform (GCP) from outside the VPC.

## Experiment Variables

- **Independent Variables:**
  - Concurrent simulated users (`10`, `50`, `150` users against GKE Ingress; `40` users against 2nd Gen Cloud Function)
  - Request spawn rate (`2`, `10`, `30` users/s) and think-time intervals
- **Dependent Variables:**
  - Request latency (`p50`, `avg`, `p95`, `p99` in ms)
  - Sustained throughput (requests/sec)
  - HTTP error rate (`%`)
  - GKE `mia-backend` CPU utilization (millicores / target `%`) and HPA active pod replica count (`1 -> N`)

## Security & Cost Controls

- `MiaPlatformUser` authenticates once per Locust run via `POST /api/auth/signin` using the isolated benchmark account `locust@cmpe48a.syncrun.net`, avoiding brute-force IP login rate limits (`10/min`).
- Benchmarks exercise static delivery (`/`), JWT auth (`/api/auth/me`), PostgreSQL queries (`/api/meetings`, `/api/flows/data`, `/api/briefs/upcoming`, `/api/chains`, `/api/profile`, `/api/consents/status`, `/api/usage/me`), and `brief-notifier` dry-run invocations (`X-Internal-Service-Secret`), avoiding billable external OpenAI or ElevenLabs calls.

## Replicating Locally

```bash
python3 -m venv locust/.venv
locust/.venv/bin/pip install -r locust/requirements.txt

./locust/run_experiments.sh
locust/.venv/bin/python locust/plot_results.py
```
