package handlers

import (
	"os"
	"strings"
)

// isEmailAllowedForSignup enforces an optional comma-separated email allowlist
// (`ALLOWED_SIGNUP_EMAILS`). When the environment variable is unset or empty,
// all emails are permitted so local development and unit tests behave normally.
func isEmailAllowedForSignup(email string) bool {
	raw := strings.TrimSpace(os.Getenv("ALLOWED_SIGNUP_EMAILS"))
	if raw == "" {
		return true
	}

	normalized := strings.ToLower(strings.TrimSpace(email))
	if normalized == "" {
		return false
	}

	for _, entry := range strings.Split(raw, ",") {
		candidate := strings.ToLower(strings.TrimSpace(entry))
		if candidate != "" && candidate == normalized {
			return true
		}
	}
	return false
}

func isGoogleEmailVerified(verified *bool) bool {
	return verified != nil && *verified
}

func isGoogleTokenInfoEmailVerified(verified string) bool {
	return strings.EqualFold(strings.TrimSpace(verified), "true")
}
