#!/usr/bin/env bash
set -euo pipefail

export DEBIAN_FRONTEND=noninteractive
export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:/snap/bin"
export HOME="$${HOME:-/root}"

if ! command -v docker >/dev/null 2>&1; then
  apt-get update -y
  apt-get install -y ca-certificates curl gnupg jq
  install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://download.docker.com/linux/ubuntu/gpg | gpg --dearmor -o /etc/apt/keyrings/docker.gpg
  chmod a+r /etc/apt/keyrings/docker.gpg
  echo \
    "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu \
    $(. /etc/os-release && echo "$VERSION_CODENAME") stable" > /etc/apt/sources.list.d/docker.list
  apt-get update -y
  apt-get install -y docker-ce docker-ce-cli containerd.io
  systemctl enable --now docker
fi

if ! command -v gcloud >/dev/null 2>&1; then
  if command -v snap >/dev/null 2>&1; then
    snap install google-cloud-cli --classic
  else
    apt-get update -y && apt-get install -y snapd && snap install google-cloud-cli --classic
  fi
fi

cat <<'REFRESH_EOF' > /usr/local/bin/refresh-mia-bot.sh
#!/usr/bin/env bash
set -euo pipefail

export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:/snap/bin"
export HOME="$${HOME:-/root}"

PROJECT_ID="${project_id}"
REGION="${region}"
AR_IMAGE="${artifact_registry_url}/meeting-bot:${image_tag}"
SQL_IP="${cloud_sql_private_ip}"
DEFAULT_BACKEND_URL="${default_backend_url}"

gcloud auth configure-docker "$REGION-docker.pkg.dev" --quiet

DB_PASS="$(gcloud secrets versions access latest --secret=mia-db-password --project="$PROJECT_ID")"
BOT_API_KEY="$(gcloud secrets versions access latest --secret=mia-bot-api-key --project="$PROJECT_ID")"
ELEVENLABS_KEY="$(gcloud secrets versions access latest --secret=mia-elevenlabs-api-key --project="$PROJECT_ID" 2>/dev/null || echo '')"
if [ "$ELEVENLABS_KEY" = "placeholder" ]; then
  ELEVENLABS_KEY=""
fi

BACKEND_URL="$DEFAULT_BACKEND_URL"
if [ -s /etc/mia-backend-url ]; then
  BACKEND_URL="$(tr -d '[:space:]' < /etc/mia-backend-url)"
fi

cat <<ENVEOF > /etc/mia-bot.env
PORT=3000
NODE_ENV=production
MIA_BACKEND_URL=$BACKEND_URL
MIA_BOT_API_KEY=$BOT_API_KEY
DATABASE_URL=postgresql://mia:$DB_PASS@$SQL_IP:5432/mia?sslmode=disable
DATABASE_SSL=false
ELEVENLABS_API_KEY=$ELEVENLABS_KEY
ELEVENLABS_MODEL_ID=scribe_v2_realtime
STT_ENABLED=true
STT_LANGUAGE=tr
TRANSCRIPT_WRITE_ENABLED=true
VAD_ENABLED=true
MAX_CONCURRENT_MEETINGS=1
ENVEOF
chmod 600 /etc/mia-bot.env

if docker pull "$AR_IMAGE"; then
  docker rm -f mia-meeting-bot >/dev/null 2>&1 || true
  docker run -d \
    --name mia-meeting-bot \
    --restart unless-stopped \
    --shm-size=1g \
    -p 3000:3000 \
    --env-file /etc/mia-bot.env \
    "$AR_IMAGE"
else
  echo "Artifact Registry image $AR_IMAGE not available yet; run /usr/local/bin/refresh-mia-bot.sh after image push." >&2
fi
REFRESH_EOF

chmod +x /usr/local/bin/refresh-mia-bot.sh
/usr/local/bin/refresh-mia-bot.sh
