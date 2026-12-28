package storage

import (
	"errors"
	"path/filepath"
	"slices"
	"testing"
)

func TestMatchWritesRejectStaleRevisionsAndSurviveReopen(t *testing.T) {
	filename := filepath.Join(t.TempDir(), "game.sqlite")
	store, err := Open(filename)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { store.DB.Close() })
	ctx := t.Context()

	for _, username := range []string{"white", "black", "third"} {
		if err := store.CreateUser(ctx, username, []byte("test hash")); err != nil {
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
	reopened, err := Open(filename)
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
