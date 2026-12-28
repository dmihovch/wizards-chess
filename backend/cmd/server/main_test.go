package main

import (
	"net/url"
	"testing"

	"github.com/dmihovch/wizards-chess/backend/internal/auth"
)

func TestDatabaseSelection(t *testing.T) {
	t.Setenv("WIZARDS_CHESS_DATABASE", "")
	t.Setenv("WIZARDS_CHESS_DEV_DATABASE", "")

	filename, development, err := databaseSettings(localAddress)
	if err != nil || !development || filename != developmentDatabase {
		t.Fatalf("default database = %q, development = %t, error = %v", filename, development, err)
	}
	if _, _, err := databaseSettings("0.0.0.0:8080"); err == nil {
		t.Fatal("development database accepted a public listener")
	}

	t.Setenv("WIZARDS_CHESS_DEV_DATABASE", "test.sqlite")
	filename, development, err = databaseSettings("[::1]:8080")
	if err != nil || !development || filename != "test.sqlite" {
		t.Fatalf("custom development database = %q, development = %t, error = %v", filename, development, err)
	}

	t.Setenv("WIZARDS_CHESS_DATABASE", "production.sqlite")
	if _, _, err := databaseSettings(localAddress); err == nil {
		t.Fatal("conflicting database settings were accepted")
	}
	t.Setenv("WIZARDS_CHESS_DEV_DATABASE", "")
	filename, development, err = databaseSettings(localAddress)
	if err != nil || development || filename != "production.sqlite" {
		t.Fatalf("production database = %q, development = %t, error = %v", filename, development, err)
	}
}

func TestProviderCallbacksUseTheBrowserOrigin(t *testing.T) {
	t.Setenv("WIZARDS_CHESS_GITHUB_CLIENT_ID", "github-fixture")
	t.Setenv("WIZARDS_CHESS_GITHUB_CLIENT_SECRET", "github-fixture-secret")
	t.Setenv("WIZARDS_CHESS_GOOGLE_CLIENT_ID", "google-fixture")
	t.Setenv("WIZARDS_CHESS_GOOGLE_CLIENT_SECRET", "google-fixture-secret")
	t.Setenv("WIZARDS_CHESS_ORIGIN", "https://chess.example/")

	if _, err := configuredProviders(true, true); err == nil {
		t.Fatal("HTTPS selected the development database")
	}
	if _, err := configuredProviders(false, false); err == nil {
		t.Fatal("HTTPS provider accepted non-secure session cookie settings")
	}
	providers, err := configuredProviders(false, true)
	if err != nil {
		t.Fatal(err)
	}
	for _, name := range []string{auth.GitHub, auth.Google} {
		provider, exists := providers[name]
		if !exists {
			t.Fatalf("%s provider was not configured", name)
		}
		redirect, err := url.Parse(provider.AuthorizationURL("fixture-state", "fixture-verifier", "fixture-nonce"))
		if err != nil {
			t.Fatal(err)
		}
		if callback := redirect.Query().Get("redirect_uri"); callback != "https://chess.example/api/auth/"+name+"/callback" {
			t.Fatalf("%s callback = %q", name, callback)
		}
	}
}
