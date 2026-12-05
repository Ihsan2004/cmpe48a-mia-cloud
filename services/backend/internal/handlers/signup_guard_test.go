package handlers

import "testing"

func TestIsEmailAllowedForSignup(t *testing.T) {
	t.Run("empty allowlist permits any email for local dev", func(t *testing.T) {
		t.Setenv("ALLOWED_SIGNUP_EMAILS", "")
		if !isEmailAllowedForSignup("anyone@example.com") {
			t.Fatal("expected empty allowlist to permit signup")
		}
	})

	t.Run("whitespace allowlist permits any email", func(t *testing.T) {
		t.Setenv("ALLOWED_SIGNUP_EMAILS", "   ")
		if !isEmailAllowedForSignup("anyone@example.com") {
			t.Fatal("expected whitespace-only allowlist to permit signup")
		}
	})

	t.Run("configured allowlist matches case-insensitively with whitespace", func(t *testing.T) {
		t.Setenv("ALLOWED_SIGNUP_EMAILS", " Alice@Example.com , faikihsan17@gmail.com ")
		if !isEmailAllowedForSignup("FAIKIHSAN17@GMAIL.COM") {
			t.Fatal("expected allowlisted email to be accepted regardless of case")
		}
		if !isEmailAllowedForSignup("  alice@example.com  ") {
			t.Fatal("expected allowlisted email with whitespace to be accepted")
		}
		if isEmailAllowedForSignup("attacker@evil.com") {
			t.Fatal("expected non-allowlisted email to be rejected")
		}
		if isEmailAllowedForSignup("") {
			t.Fatal("expected empty email to be rejected when allowlist is active")
		}
	})
}

func TestGoogleVerifiedHelpers(t *testing.T) {
	trueVal := true
	falseVal := false

	if isGoogleEmailVerified(nil) {
		t.Fatal("expected nil verified pointer to be rejected")
	}
	if isGoogleEmailVerified(&falseVal) {
		t.Fatal("expected false verified pointer to be rejected")
	}
	if !isGoogleEmailVerified(&trueVal) {
		t.Fatal("expected true verified pointer to be accepted")
	}

	if !isGoogleTokenInfoEmailVerified("true") || !isGoogleTokenInfoEmailVerified(" TRUE ") {
		t.Fatal("expected string true to be accepted")
	}
	if isGoogleTokenInfoEmailVerified("false") || isGoogleTokenInfoEmailVerified("") {
		t.Fatal("expected false/empty string to be rejected")
	}
}
