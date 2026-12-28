package storage

import (
	"errors"
	"path/filepath"
	"slices"
	"testing"
)

func TestMatchWritesRejectStaleRevisionsAndSurviveReopen(t *testing.T) {
	filename := filepath.Join(t.TempDir(), "game.sqlite")
	store, err := Open(filename, "development")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { store.DB.Close() })
	ctx := t.Context()

	for _, username := range []string{"white", "black", "third"} {
		if err := store.EnsureDevelopmentUser(ctx, username); err != nil {
			t.Fatal(err)
		}
	}
	invitation, err := store.CreateMatch(ctx, "white")
	if err != nil {
		t.Fatal(err)
	}
	if err := store.JoinMatch(ctx, invitation.ID, "black"); err != nil {
		t.Fatal(err)
	}
	if err := store.JoinMatch(ctx, invitation.ID, "third"); !errors.Is(err, ErrConflict) {
		t.Fatalf("second join = %v", err)
	}
	match, err := store.ReadMatch(ctx, invitation.ID)
	if err != nil {
		t.Fatal(err)
	}
	match.Moves = []string{"e2e4"}
	if err := store.SaveMatch(ctx, match); err != nil {
		t.Fatal(err)
	}
	match.Moves = []string{"d2d4"}
	if err := store.SaveMatch(ctx, match); !errors.Is(err, ErrConflict) {
		t.Fatalf("stale write = %v", err)
	}

	if err := store.DB.Close(); err != nil {
		t.Fatal(err)
	}
	reopened, err := Open(filename, "development")
	if err != nil {
		t.Fatal(err)
	}
	defer reopened.DB.Close()
	saved, err := reopened.ReadMatch(ctx, match.ID)
	if err != nil {
		t.Fatal(err)
	}
	if saved.White != "white" || saved.Black != "black" || saved.Revision != match.Revision+1 || !slices.Equal(saved.Moves, []string{"e2e4"}) {
		t.Fatalf("saved game after reopening = %+v", saved)
	}
}

func TestDatabaseKeepsItsEnvironment(t *testing.T) {
	filename := filepath.Join(t.TempDir(), "development.sqlite")
	store, err := Open(filename, "development")
	if err != nil {
		t.Fatal(err)
	}
	if err := store.DB.Close(); err != nil {
		t.Fatal(err)
	}
	if production, err := Open(filename, "production"); err == nil {
		production.DB.Close()
		t.Fatal("development database opened in production")
	}
}

func TestExternalIdentityUsesProviderAndSubject(t *testing.T) {
	store, err := Open(filepath.Join(t.TempDir(), "production.sqlite"), "production")
	if err != nil {
		t.Fatal(err)
	}
	defer store.DB.Close()
	ctx := t.Context()
	google, err := store.ExternalUser(ctx, "google", "123", "player")
	if err != nil {
		t.Fatal(err)
	}
	github, err := store.ExternalUser(ctx, "github", "123", "player")
	if err != nil {
		t.Fatal(err)
	}
	if google == github {
		t.Fatal("different providers returned the same account")
	}
	returning, err := store.ExternalUser(ctx, "google", "123", "different_name")
	if err != nil || returning != google {
		t.Fatalf("returning identity = %q, error = %v", returning, err)
	}
}
