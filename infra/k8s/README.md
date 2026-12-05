# Kubernetes Manifests (GKE)

This directory contains the Kubernetes configurations for deploying MIA onto the zonal GKE cluster provisioned by Terraform:

- `namespace.yaml`: `mia` namespace
- `backend-config.yaml`: Cloud Load Balancing `BackendConfig` health checks (`/health:8080`, `/:80`) and 3600s timeout for WebSockets
- `managed-cert.yaml`: Google-managed SSL certificate for `cmpe48a.syncrun.net`
- `configmap.yaml.tpl`: Non-secret runtime configuration (`DB_MAX_CONNS=10`, `DISABLE_PASSWORD_SIGNUP=true`, `LEGACY_BOT_COMPLETION_TRIGGER=true`)
- `secrets.example.yaml`: Reference template for `mia-secrets` (populated live from GCP Secret Manager via `scripts/sync_secrets_and_deploy.sh`)
- `mia-search.yaml.tpl`, `mia-backend.yaml.tpl`, `mia-frontend.yaml.tpl`: Deployments, `ClusterIP` Services, and `HorizontalPodAutoscaler` (`autoscaling/v2`) manifests
- `ingress.yaml`: GCE L7 Ingress binding `cmpe48a-ingress-ip` and `cmpe48a-cert`
- `db-init-job.yaml`: Idempotent schema initialization + Locust benchmark user seeding Job

## Deploy Workflow

```bash
./scripts/build_push_images.sh
./scripts/sync_secrets_and_deploy.sh
```
