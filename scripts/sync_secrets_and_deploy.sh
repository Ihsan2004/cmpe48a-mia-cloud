#!/usr/bin/env bash
set -euo pipefail

# Sync GCP Secret Manager values + Terraform outputs into GKE and GCE VM.
# Never writes secrets to repository files.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
TF_DIR="$ROOT_DIR/infra/terraform"
K8S_DIR="$ROOT_DIR/infra/k8s"

export CLOUDSDK_CORE_ACCOUNT="${GCP_ACCOUNT:-faikihsan17@gmail.com}"
export PATH="/opt/homebrew/share/google-cloud-sdk/bin:$PATH"

IMAGE_TAG="${IMAGE_TAG:-latest}"
USE_DOMAIN="false"
for arg in "$@"; do
  case "$arg" in
    --use-domain) USE_DOMAIN="true" ;;
    *)
      echo "Unknown option: $arg (supported: --use-domain)" >&2
      exit 1
      ;;
  esac
done

PROJECT_ID="$(terraform -chdir="$TF_DIR" output -raw project_id)"
REGION="$(terraform -chdir="$TF_DIR" output -raw region)"
ZONE="$(terraform -chdir="$TF_DIR" output -raw zone)"
DOMAIN="$(terraform -chdir="$TF_DIR" output -raw domain)"
INGRESS_STATIC_IP="$(terraform -chdir="$TF_DIR" output -raw ingress_static_ip)"
CLOUD_SQL_PRIVATE_IP="$(terraform -chdir="$TF_DIR" output -raw cloud_sql_private_ip)"
ARTIFACT_REGISTRY_URL="$(terraform -chdir="$TF_DIR" output -raw artifact_registry_url)"
GKE_CLUSTER_NAME="$(terraform -chdir="$TF_DIR" output -raw gke_cluster_name)"
MEETING_BOT_VM_NAME="$(terraform -chdir="$TF_DIR" output -raw meeting_bot_vm_name)"
MEETING_BOT_INTERNAL_IP="$(terraform -chdir="$TF_DIR" output -raw meeting_bot_internal_ip)"
BRIEF_NOTIFIER_URL="$(terraform -chdir="$TF_DIR" output -raw brief_notifier_url)"

fetch_required_secret() {
  local name="$1"
  local val
  val="$(gcloud secrets versions access latest --secret="$name" --project="$PROJECT_ID")"
  if [ -z "$val" ]; then
    echo "ERROR: Required secret '${name}' is empty in project ${PROJECT_ID}" >&2
    exit 1
  fi
  printf '%s' "$val"
}

fetch_optional_secret() {
  local name="$1"
  local val
  val="$(gcloud secrets versions access latest --secret="$name" --project="$PROJECT_ID" 2>/dev/null || echo '')"
  if [ "$val" = "placeholder" ]; then
    val=""
  fi
  printf '%s' "$val"
}

DB_PASSWORD="$(fetch_required_secret mia-db-password)"
DB_ADMIN_PASSWORD="$(fetch_required_secret mia-db-admin-password)"
JWT_SECRET="$(fetch_required_secret mia-jwt-secret)"
MIA_BOT_API_KEY="$(fetch_required_secret mia-bot-api-key)"
INTERNAL_SERVICE_SHARED_SECRET="$(fetch_required_secret mia-internal-service-secret)"
UNSUBSCRIBE_SIGNING_SECRET="$(fetch_required_secret mia-unsubscribe-secret)"
LOCUST_PASSWORD="$(fetch_required_secret mia-locust-password)"
OPENAI_API_KEY="$(fetch_optional_secret mia-openai-api-key)"
GOOGLE_CLIENT_ID="$(fetch_optional_secret mia-google-client-id)"
GOOGLE_CLIENT_SECRET="$(fetch_optional_secret mia-google-client-secret)"
ALLOWED_SIGNUP_EMAILS="$(fetch_optional_secret mia-allowed-signup-emails)"

DATABASE_URL="postgresql://mia:${DB_PASSWORD}@${CLOUD_SQL_PRIVATE_IP}:5432/mia?sslmode=disable"

echo "==> Connecting kubectl to GKE cluster ${GKE_CLUSTER_NAME} (${ZONE})..."
gcloud container clusters get-credentials "$GKE_CLUSTER_NAME" \
  --zone="$ZONE" \
  --project="$PROJECT_ID" \
  --quiet

echo "==> Applying namespace and syncing mia-secrets & mia-sql-init..."
kubectl apply -f "$K8S_DIR/namespace.yaml"

kubectl -n mia create secret generic mia-secrets \
  --from-literal="DATABASE_URL=${DATABASE_URL}" \
  --from-literal="DB_PASSWORD=${DB_PASSWORD}" \
  --from-literal="DB_ADMIN_PASSWORD=${DB_ADMIN_PASSWORD}" \
  --from-literal="JWT_SECRET=${JWT_SECRET}" \
  --from-literal="MIA_BOT_API_KEY=${MIA_BOT_API_KEY}" \
  --from-literal="INTERNAL_SERVICE_SHARED_SECRET=${INTERNAL_SERVICE_SHARED_SECRET}" \
  --from-literal="UNSUBSCRIBE_SIGNING_SECRET=${UNSUBSCRIBE_SIGNING_SECRET}" \
  --from-literal="LOCUST_PASSWORD=${LOCUST_PASSWORD}" \
  --from-literal="OPENAI_API_KEY=${OPENAI_API_KEY}" \
  --from-literal="GOOGLE_CLIENT_ID=${GOOGLE_CLIENT_ID}" \
  --from-literal="GOOGLE_CLIENT_SECRET=${GOOGLE_CLIENT_SECRET}" \
  --from-literal="ALLOWED_SIGNUP_EMAILS=${ALLOWED_SIGNUP_EMAILS}" \
  --dry-run=client -o yaml | kubectl apply -f -

kubectl -n mia create configmap mia-sql-init \
  --from-file="000_init_postgres.sql=${ROOT_DIR}/sql/000_init_postgres.sql" \
  --dry-run=client -o yaml | kubectl apply -f -

RENDER_DIR="$(mktemp -d /tmp/mia-k8s-render.XXXXXX)"
trap 'rm -rf "$RENDER_DIR"' EXIT

python3 - "$K8S_DIR" "$RENDER_DIR" <<PYEOF
import pathlib, sys

src = pathlib.Path(sys.argv[1])
dst = pathlib.Path(sys.argv[2])
replacements = {
    "__ARTIFACT_REGISTRY_URL__": """${ARTIFACT_REGISTRY_URL}""",
    "__IMAGE_TAG__": """${IMAGE_TAG}""",
    "__CLOUD_SQL_PRIVATE_IP__": """${CLOUD_SQL_PRIVATE_IP}""",
    "__MEETING_BOT_INTERNAL_IP__": """${MEETING_BOT_INTERNAL_IP}""",
    "__BRIEF_NOTIFIER_URL__": """${BRIEF_NOTIFIER_URL}""",
    "__INGRESS_STATIC_IP__": """${INGRESS_STATIC_IP}""",
    "__DOMAIN__": """${DOMAIN}""",
}

for tpl in src.glob("*.yaml.tpl"):
    text = tpl.read_text(encoding="utf-8")
    for k, v in replacements.items():
        text = text.replace(k, v)
    out_name = tpl.name[:-4]
    (dst / out_name).write_text(text, encoding="utf-8")
PYEOF

echo "==> Applying ConfigMap, BackendConfigs, and ManagedCertificate..."
kubectl apply -f "${RENDER_DIR}/configmap.yaml"
kubectl apply -f "${K8S_DIR}/backend-config.yaml"
kubectl apply -f "${K8S_DIR}/managed-cert.yaml"

echo "==> Running idempotent Cloud SQL schema init + Locust seed Job..."
kubectl -n mia delete job mia-db-init --ignore-not-found
kubectl apply -f "${K8S_DIR}/db-init-job.yaml"
kubectl -n mia wait --for=condition=complete job/mia-db-init --timeout=300s

echo "==> Applying GKE workloads, HPAs, and Ingress..."
kubectl apply -f "${RENDER_DIR}/mia-search.yaml"
kubectl apply -f "${RENDER_DIR}/mia-backend.yaml"
kubectl apply -f "${RENDER_DIR}/mia-frontend.yaml"
kubectl apply -f "${K8S_DIR}/ingress.yaml"

echo "==> Restarting Deployments to pick up latest Secret/ConfigMap values..."
kubectl -n mia rollout restart deployment/mia-search deployment/mia-backend deployment/mia-frontend
kubectl -n mia rollout status deployment/mia-search --timeout=240s
kubectl -n mia rollout status deployment/mia-backend --timeout=240s
kubectl -n mia rollout status deployment/mia-frontend --timeout=240s

echo "==> Refreshing meeting-bot container on GCE VM ${MEETING_BOT_VM_NAME}..."
BOT_BACKEND_URL="http://${INGRESS_STATIC_IP}"
if [ "$USE_DOMAIN" = "true" ]; then
  BOT_BACKEND_URL="https://${DOMAIN}"
fi

gcloud compute ssh "$MEETING_BOT_VM_NAME" \
  --zone="$ZONE" \
  --project="$PROJECT_ID" \
  --tunnel-through-iap \
  --quiet \
  --command="printf '%s\n' '${BOT_BACKEND_URL}' | sudo tee /etc/mia-backend-url >/dev/null && sudo /usr/local/bin/refresh-mia-bot.sh"

echo "Deploy complete."
echo "  Static Ingress URL (HTTP): http://${INGRESS_STATIC_IP}"
echo "  Target Domain URL (HTTPS): https://${DOMAIN}"
echo "  Cloud Function URL:        ${BRIEF_NOTIFIER_URL}"
