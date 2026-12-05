#!/usr/bin/env bash
set -euo pipefail

# Interactive/env-driven helper to add user-supplied API keys & OAuth credentials
# directly into GCP Secret Manager without writing any secret to local git files.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
TF_DIR="$ROOT_DIR/infra/terraform"

export CLOUDSDK_CORE_ACCOUNT="${GCP_ACCOUNT:-faikihsan17@gmail.com}"
export PATH="/opt/homebrew/share/google-cloud-sdk/bin:$PATH"
PROJECT_ID="${PROJECT_ID:-$(terraform -chdir="$TF_DIR" output -raw project_id)}"

update_secret_from_prompt() {
  local secret_name="$1"
  local label="$2"
  local is_sensitive="${3:-true}"
  local env_var_name="$4"

  local val="${!env_var_name:-}"
  if [ -z "$val" ]; then
    if [ "$is_sensitive" = "true" ]; then
      read -r -s -p "Enter ${label} (leave blank to skip): " val
      echo ""
    else
      read -r -p "Enter ${label} (leave blank to skip): " val
    fi
  fi

  if [ -n "$val" ]; then
    printf '%s' "$val" | gcloud secrets versions add "$secret_name" \
      --project="$PROJECT_ID" \
      --data-file=- >/dev/null
    echo "Updated secret: ${secret_name}"
  else
    echo "Skipped: ${secret_name}"
  fi
}

echo "Updating GCP Secret Manager in project: ${PROJECT_ID} (account: ${CLOUDSDK_CORE_ACCOUNT})"
update_secret_from_prompt "mia-openai-api-key" "OPENAI_API_KEY" true "OPENAI_API_KEY"
update_secret_from_prompt "mia-elevenlabs-api-key" "ELEVENLABS_API_KEY" true "ELEVENLABS_API_KEY"
update_secret_from_prompt "mia-google-client-id" "GOOGLE_CLIENT_ID" false "GOOGLE_CLIENT_ID"
update_secret_from_prompt "mia-google-client-secret" "GOOGLE_CLIENT_SECRET" true "GOOGLE_CLIENT_SECRET"
update_secret_from_prompt "mia-allowed-signup-emails" "ALLOWED_SIGNUP_EMAILS (comma-separated)" false "ALLOWED_SIGNUP_EMAILS"
update_secret_from_prompt "mia-smtp-host" "SMTP_HOST (optional)" false "SMTP_HOST"
update_secret_from_prompt "mia-smtp-user" "SMTP_USER (optional)" false "SMTP_USER"
update_secret_from_prompt "mia-smtp-password" "SMTP_PASSWORD (optional)" true "SMTP_PASSWORD"
update_secret_from_prompt "mia-smtp-from" "SMTP_FROM_EMAIL (optional)" false "SMTP_FROM_EMAIL"

echo ""
echo "Next step: run ./scripts/sync_secrets_and_deploy.sh (add --use-domain once DNS points to ingress IP)."
