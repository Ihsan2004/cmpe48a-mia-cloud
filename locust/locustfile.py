"""Locust load testing scenarios for CMPE 48A MIA Cloud Deployment.

- `MiaPlatformUser`: Exercises GKE Ingress (`mia-frontend` + `mia-backend` + Cloud SQL)
  using a shared JWT obtained once on test start (avoiding login rate limits and
  excluding external paid LLM/STT endpoints).
- `BriefNotifierUser`: Exercises the 2nd Gen Cloud Function (`brief-notifier`) in
  dry-run mode with `X-Internal-Service-Secret`.
"""

import os
import threading
import time
import requests
from locust import HttpUser, between, events, task


class _SharedTokenProvider:
    """Thread-safe single-login JWT cache shared across all MiaPlatformUser instances."""

    def __init__(self):
        self._lock = threading.Lock()
        self._token = ""
        self._fetched_at = 0.0
        self._refresh_interval = 20 * 60  # JWT TTL is 30m; refresh every 20m

    def authenticate(self, base_url: str) -> str:
        email = os.getenv("LOCUST_EMAIL", "locust@cmpe48a.syncrun.net")
        password = os.getenv("LOCUST_PASSWORD", "")
        if not password:
            raise RuntimeError("LOCUST_PASSWORD environment variable must be set")

        resp = requests.post(
            f"{base_url.rstrip('/')}/api/auth/signin",
            json={"email": email, "password": password},
            timeout=15,
        )
        resp.raise_for_status()
        data = resp.json()
        token = data.get("access_token") or data.get("token")
        if not token:
            raise RuntimeError(f"Sign-in response missing access_token: {data}")
        self._token = token
        self._fetched_at = time.time()
        return token

    def get_token(self, base_url: str) -> str:
        now = time.time()
        if not self._token or (now - self._fetched_at) > self._refresh_interval:
            with self._lock:
                if not self._token or (time.time() - self._fetched_at) > self._refresh_interval:
                    return self.authenticate(base_url)
        return self._token


TOKEN_PROVIDER = _SharedTokenProvider()


@events.test_start.add_listener
def on_test_start(environment, **kwargs):
    """Pre-authenticate once before GKE platform benchmarks start."""
    user_classes = [cls.__name__ for cls in getattr(environment, "user_classes", [])]
    if "MiaPlatformUser" in user_classes and environment.host:
        TOKEN_PROVIDER.authenticate(environment.host)


def _float_env(name: str, default: float) -> float:
    try:
        return float(os.getenv(name, str(default)))
    except ValueError:
        return default


class MiaPlatformUser(HttpUser):
    """Simulates authenticated user traffic against GKE Ingress (Nginx + Go Fiber + Cloud SQL)."""

    wait_time = between(_float_env("LOCUST_MIN_WAIT", 0.1), _float_env("LOCUST_MAX_WAIT", 0.4))

    def _auth_headers(self) -> dict:
        token = TOKEN_PROVIDER.get_token(self.host)
        return {"Authorization": f"Bearer {token}"}

    @task(4)
    def list_meetings(self):
        self.client.get("/api/meetings", headers=self._auth_headers(), name="GET /api/meetings")

    @task(3)
    def get_flows_data(self):
        self.client.get("/api/flows/data", headers=self._auth_headers(), name="GET /api/flows/data")

    @task(3)
    def get_upcoming_briefs(self):
        self.client.get(
            "/api/briefs/upcoming", headers=self._auth_headers(), name="GET /api/briefs/upcoming"
        )

    @task(3)
    def get_current_user(self):
        self.client.get("/api/auth/me", headers=self._auth_headers(), name="GET /api/auth/me")

    @task(2)
    def list_chains(self):
        self.client.get("/api/chains", headers=self._auth_headers(), name="GET /api/chains")

    @task(2)
    def get_profile(self):
        self.client.get("/api/profile", headers=self._auth_headers(), name="GET /api/profile")

    @task(2)
    def get_consents_status(self):
        self.client.get(
            "/api/consents/status", headers=self._auth_headers(), name="GET /api/consents/status"
        )

    @task(1)
    def get_usage_quota(self):
        self.client.get("/api/usage/me", headers=self._auth_headers(), name="GET /api/usage/me")

    @task(2)
    def get_frontend_spa(self):
        self.client.get("/", name="GET / (Frontend SPA)")

    @task(1)
    def get_backend_health(self):
        self.client.get("/health", name="GET /health")


class BriefNotifierUser(HttpUser):
    """Simulates serverless brief-delivery notification bursts against Cloud Function 2nd Gen."""

    wait_time = between(0.2, 0.6)

    @task(5)
    def dispatch_dry_run_brief(self):
        secret = os.getenv("INTERNAL_SERVICE_SHARED_SECRET", "")
        self.client.post(
            "/",
            json={
                "channel": "email",
                "recipient": "locust@cmpe48a.syncrun.net",
                "subject": "CMPE 48A Pre-Meeting Brief Benchmark",
                "body": "Automated Locust dry-run serverless notification benchmark.",
            },
            headers={"X-Internal-Service-Secret": secret},
            name="POST / (Cloud Function dry-run)",
        )

    @task(1)
    def health_check(self):
        self.client.get("/health", name="GET /health (Cloud Function)")
