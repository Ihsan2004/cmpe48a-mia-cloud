#!/usr/bin/env bash
set -euo pipefail

# Build and push all 4 linux/amd64 container images to GCP Artifact Registry
# via Cloud Build using the isolated personal account (never modifying global ADC).

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
TF_DIR="$ROOT_DIR/infra/terraform"

export CLOUDSDK_CORE_ACCOUNT="${GCP_ACCOUNT:-faikihsan17@gmail.com}"
export PATH="/opt/homebrew/share/google-cloud-sdk/bin:$PATH"

IMAGE_TAG="${IMAGE_TAG:-latest}"

PROJECT_ID="${PROJECT_ID:-$(terraform -chdir="$TF_DIR" output -raw project_id)}"
REGION="${REGION:-$(terraform -chdir="$TF_DIR" output -raw region)}"
AR_URL="${AR_URL:-$(terraform -chdir="$TF_DIR" output -raw artifact_registry_url)}"

echo "Using GCP account: $CLOUDSDK_CORE_ACCOUNT"
echo "Project: $PROJECT_ID | Region: $REGION | Registry: $AR_URL | Tag: $IMAGE_TAG"

PROJECT_NUMBER="$(gcloud projects describe "$PROJECT_ID" --format='value(projectNumber)')"
CLOUDBUILD_SA="${PROJECT_NUMBER}@cloudbuild.gserviceaccount.com"
COMPUTE_SA="${PROJECT_NUMBER}-compute@developer.gserviceaccount.com"

# Ensure Cloud Build / default Compute Engine build SAs can push to Artifact Registry
for sa in "$CLOUDBUILD_SA" "$COMPUTE_SA"; do
  gcloud artifacts repositories add-iam-policy-binding mia \
    --location="$REGION" \
    --project="$PROJECT_ID" \
    --member="serviceAccount:${sa}" \
    --role="roles/artifactregistry.writer" \
    --quiet >/dev/null || true
done

build_service() {
  local name="$1"
  local context_dir="$2"
  local dockerfile="$3"
  local extra_build_args="${4:-}"

  local tmp_cfg
  tmp_cfg="$(mktemp /tmp/cloudbuild-${name}.XXXXXX.yaml)"
  trap 'rm -f "$tmp_cfg"' RETURN

  cat > "$tmp_cfg" <<EOF
steps:
  - name: 'gcr.io/cloud-builders/docker'
    env:
      - 'DOCKER_BUILDKIT=1'
    args:
      - 'build'
      - '--platform=linux/amd64'
      - '-f'
      - '${dockerfile}'
EOF

  if [ -n "$extra_build_args" ]; then
    # Split space-separated --build-arg flags cleanly
    for tok in $extra_build_args; do
      printf "      - '%s'\n" "$tok" >> "$tmp_cfg"
    done
  fi

  cat >> "$tmp_cfg" <<EOF
      - '-t'
      - '${AR_URL}/${name}:${IMAGE_TAG}'
      - '.'
images:
  - '${AR_URL}/${name}:${IMAGE_TAG}'
options:
  machineType: 'E2_HIGHCPU_8'
EOF

  echo "==> Building & pushing ${name}:${IMAGE_TAG} via Cloud Build..."
  gcloud builds submit "$ROOT_DIR/$context_dir" \
    --project="$PROJECT_ID" \
    --region="$REGION" \
    --config="$tmp_cfg" \
    --quiet
}

build_service "mia-frontend" "services/frontend" "Dockerfile" "--build-arg VITE_API_URL=/api"
build_service "mia-backend" "services/backend" "Dockerfile"
build_service "mia-search" "services/mia-search" "Dockerfile"
build_service "meeting-bot" "services/meeting-bot" "Dockerfile.production"

echo "All 4 images built and pushed successfully to ${AR_URL} (tag: ${IMAGE_TAG})."
