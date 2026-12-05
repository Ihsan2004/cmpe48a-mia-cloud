package routes

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/gofiber/fiber/v2"
)

func TestDisablePasswordSignupRoutes(t *testing.T) {
	t.Setenv("DISABLE_PASSWORD_AUTH", "false")
	t.Setenv("DISABLE_PASSWORD_SIGNUP", "true")

	app := fiber.New()
	Setup(app, nil, nil, nil, nil, nil, nil, nil)

	for _, path := range []string{"/api/auth/signup", "/api/auth/forgot-password", "/api/auth/reset-password"} {
		req := httptest.NewRequest(http.MethodPost, path, strings.NewReader(`{}`))
		req.Header.Set("Content-Type", "application/json")
		resp, err := app.Test(req)
		if err != nil {
			t.Fatalf("request to %s failed: %v", path, err)
		}
		if resp.StatusCode != http.StatusForbidden {
			t.Fatalf("expected 403 for %s when DISABLE_PASSWORD_SIGNUP=true, got %d", path, resp.StatusCode)
		}
		var body map[string]any
		if err := json.NewDecoder(resp.Body).Decode(&body); err != nil {
			t.Fatalf("decode response for %s: %v", path, err)
		}
		if body["code"] != "PASSWORD_SIGNUP_DISABLED" {
			t.Fatalf("expected PASSWORD_SIGNUP_DISABLED for %s, got %v", path, body["code"])
		}
	}

	// Sign-in must remain reachable (returns 400 validation error on empty JSON, NOT 403)
	req := httptest.NewRequest(http.MethodPost, "/api/auth/signin", strings.NewReader(`{}`))
	req.Header.Set("Content-Type", "application/json")
	resp, err := app.Test(req)
	if err != nil {
		t.Fatalf("signin request failed: %v", err)
	}
	if resp.StatusCode == http.StatusForbidden {
		t.Fatalf("expected /api/auth/signin to stay enabled when DISABLE_PASSWORD_SIGNUP=true, got 403")
	}
}
