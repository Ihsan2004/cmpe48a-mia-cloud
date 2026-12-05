#!/usr/bin/env bash
set -euo pipefail

# Execute staged external Locust benchmarks against live GCP endpoints while
# sampling GKE HPA replica counts and pod/node resource metrics every 5 seconds.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
TF_DIR="$ROOT_DIR/infra/terraform"
RESULTS_DIR="$SCRIPT_DIR/results"
VENV_LOCUST="$SCRIPT_DIR/.venv/bin/locust"

export CLOUDSDK_CORE_ACCOUNT="${GCP_ACCOUNT:-faikihsan17@gmail.com}"
export PATH="/opt/homebrew/share/google-cloud-sdk/bin:$PATH"

if [ ! -x "$VENV_LOCUST" ]; then
  echo "Missing $VENV_LOCUST. Run: python3 -m venv locust/.venv && locust/.venv/bin/pip install -r locust/requirements.txt" >&2
  exit 1
fi

PROJECT_ID="${PROJECT_ID:-$(terraform -chdir="$TF_DIR" output -raw project_id)}"
ZONE="${ZONE:-$(terraform -chdir="$TF_DIR" output -raw zone)}"
GKE_CLUSTER_NAME="${GKE_CLUSTER_NAME:-$(terraform -chdir="$TF_DIR" output -raw gke_cluster_name)}"
INGRESS_IP="${INGRESS_IP:-$(terraform -chdir="$TF_DIR" output -raw ingress_static_ip)}"
BRIEF_NOTIFIER_URL="${BRIEF_NOTIFIER_URL:-$(terraform -chdir="$TF_DIR" output -raw brief_notifier_url)}"
BRIEF_NOTIFIER_URL="${BRIEF_NOTIFIER_URL%/}"

TARGET_HOST="${TARGET_HOST:-http://${INGRESS_IP}}"
TARGET_HOST="${TARGET_HOST%/}"

export LOCUST_EMAIL="${LOCUST_EMAIL:-locust@cmpe48a.syncrun.net}"
export LOCUST_PASSWORD="${LOCUST_PASSWORD:-$(gcloud secrets versions access latest --secret=mia-locust-password --project="$PROJECT_ID")}"
export INTERNAL_SERVICE_SHARED_SECRET="${INTERNAL_SERVICE_SHARED_SECRET:-$(gcloud secrets versions access latest --secret=mia-internal-service-secret --project="$PROJECT_ID")}"

mkdir -p "$RESULTS_DIR"
rm -f "$RESULTS_DIR"/*.csv "$RESULTS_DIR"/*.html "$RESULTS_DIR"/*.log

gcloud container clusters get-credentials "$GKE_CLUSTER_NAME" \
  --zone="$ZONE" \
  --project="$PROJECT_ID" \
  --quiet

METRICS_CSV="$RESULTS_DIR/k8s_metrics.csv"
echo "timestamp,elapsed_sec,stage,backend_replicas,backend_desired,backend_cpu_pct,backend_cpu_m,backend_mem_mi,search_replicas,search_cpu_m,frontend_cpu_m" > "$METRICS_CSV"

STAGE_FILE="$RESULTS_DIR/.current_stage"
echo "warmup" > "$STAGE_FILE"
START_EPOCH="$(date +%s)"

sample_k8s_metrics() {
  while true; do
    local now ts elapsed stage hpa_be hpa_sr pods_top be_rep be_des be_pct be_cpu be_mem sr_rep sr_cpu fe_cpu
    now="$(date +%s)"
    elapsed="$((now - START_EPOCH))"
    ts="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"
    stage="$(cat "$STAGE_FILE" 2>/dev/null || echo 'unknown')"

    hpa_be="$(kubectl -n mia get hpa mia-backend-hpa -o jsonpath='{.status.currentReplicas},{.status.desiredReplicas},{.status.currentMetrics[0].resource.current.averageUtilization}' 2>/dev/null || true)"
    hpa_sr="$(kubectl -n mia get hpa mia-search-hpa -o jsonpath='{.status.currentReplicas}' 2>/dev/null || true)"
    pods_top="$(kubectl -n mia top pods --no-headers 2>/dev/null || true)"

    IFS=',' read -r be_rep be_des be_pct <<< "$hpa_be"
    be_rep="${be_rep:-1}"
    be_des="${be_des:-$be_rep}"
    be_pct="${be_pct:-0}"
    [ -z "$be_rep" ] && be_rep=1
    [ -z "$be_des" ] && be_des="$be_rep"
    [ -z "$be_pct" ] && be_pct=0

    be_cpu="$(echo "$pods_top" | awk '/^mia-backend-/{gsub(/m/,"",$2); sum+=$2} END{print sum+0}')"
    be_mem="$(echo "$pods_top" | awk '/^mia-backend-/{gsub(/Mi/,"",$3); sum+=$3} END{print sum+0}')"
    sr_rep="${hpa_sr:-1}"
    [ -z "$sr_rep" ] && sr_rep=1
    sr_cpu="$(echo "$pods_top" | awk '/^mia-search-/{gsub(/m/,"",$2); sum+=$2} END{print sum+0}')"
    fe_cpu="$(echo "$pods_top" | awk '/^mia-frontend-/{gsub(/m/,"",$2); sum+=$2} END{print sum+0}')"

    echo "${ts},${elapsed},${stage},${be_rep},${be_des},${be_pct},${be_cpu},${be_mem},${sr_rep},${sr_cpu},${fe_cpu}" >> "$METRICS_CSV"
    sleep 5
  done
}

sample_k8s_metrics &
SAMPLER_PID=$!
trap 'kill "$SAMPLER_PID" >/dev/null 2>&1 || true; rm -f "$STAGE_FILE"' EXIT

run_gke_stage() {
  local stage_name="$1"
  local users="$2"
  local spawn_rate="$3"
  local run_time="$4"
  local min_wait="$5"
  local max_wait="$6"

  echo "$stage_name" > "$STAGE_FILE"
  echo "==> Running ${stage_name}: ${users} users (spawn ${spawn_rate}/s) for ${run_time} against ${TARGET_HOST}"
  LOCUST_MIN_WAIT="$min_wait" LOCUST_MAX_WAIT="$max_wait" \
    "$VENV_LOCUST" \
    -f "$SCRIPT_DIR/locustfile.py" \
    MiaPlatformUser \
    --headless \
    --host="$TARGET_HOST" \
    -u "$users" \
    -r "$spawn_rate" \
    -t "$run_time" \
    --csv="$RESULTS_DIR/${stage_name}" \
    --csv-full-history \
    --html="$RESULTS_DIR/${stage_name}_report.html" \
    --only-summary
}

# Stage 1: Low-load baseline
run_gke_stage "stage1_baseline" 10 2 "60s" "0.2" "0.5"
sleep 10

# Stage 2: Moderate sustained load
run_gke_stage "stage2_moderate" 50 10 "120s" "0.1" "0.35"
sleep 10

# Stage 3: Peak load designed to trigger HPA scale-out on mia-backend
run_gke_stage "stage3_peak_hpa" 150 30 "180s" "0.02" "0.12"

# Observe post-peak stabilization briefly
echo "cooldown" > "$STAGE_FILE"
echo "==> Observing cooldown for 30s..."
sleep 30

# Stop K8s sampler before Cloud Function benchmark
kill "$SAMPLER_PID" >/dev/null 2>&1 || true
wait "$SAMPLER_PID" 2>/dev/null || true

echo "==> Running stage4_cloudfunction: 40 concurrent users (spawn 10/s) for 60s against ${BRIEF_NOTIFIER_URL}"
"$VENV_LOCUST" \
  -f "$SCRIPT_DIR/locustfile.py" \
  BriefNotifierUser \
  --headless \
  --host="$BRIEF_NOTIFIER_URL" \
  -u 40 \
  -r 10 \
  -t "60s" \
  --csv="$RESULTS_DIR/stage4_cloudfunction" \
  --csv-full-history \
  --html="$RESULTS_DIR/stage4_cloudfunction_report.html" \
  --only-summary

echo "All Locust experiments complete. Results saved under ${RESULTS_DIR}."
