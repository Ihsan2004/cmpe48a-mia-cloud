apiVersion: v1
kind: ConfigMap
metadata:
  name: mia-config
  namespace: mia
data:
  PORT: "8080"
  APP_ENV: "production"
  CLOUD_SQL_PRIVATE_IP: "__CLOUD_SQL_PRIVATE_IP__"
  DB_MAX_CONNS: "10"
  DB_MIN_CONNS: "2"
  NLP_SERVICE_URL: "http://mia-search:8000"
  EXTERNAL_BOT_API_URL: "http://__MEETING_BOT_INTERNAL_IP__:3000"
  BRIEF_NOTIFIER_FUNCTION_URL: "__BRIEF_NOTIFIER_URL__"
  FRONTEND_URL: "https://__DOMAIN__"
  GOOGLE_REDIRECT_URI: "https://__DOMAIN__/auth/callback"
  CORS_ORIGINS: "https://__DOMAIN__,http://__INGRESS_STATIC_IP__"
  SLACK_REDIRECT_URI: "https://__DOMAIN__/api/integrations/slack/callback"
  FRONTEND_SLACK_CALLBACK: "https://__DOMAIN__/settings/notifications"
  LEGACY_BOT_COMPLETION_TRIGGER: "true"
  DISABLE_PASSWORD_AUTH: "false"
  DISABLE_PASSWORD_SIGNUP: "true"
  BOT_MAIL_FROM: "brief@cmpe48a.syncrun.net"
  # ElevenLabs Live WebSocket runs inside meeting-bot VM; keep empty on backend
  ELEVENLABS_API_KEY: ""
