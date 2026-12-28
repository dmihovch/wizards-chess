package game

import (
	"errors"
	"slices"
	"testing"

	"github.com/corentings/chess/v2"
)

func TestRestoreRecordsEnPassantCapture(t *testing.T) {
	match, err := Restore([]string{"e2e4", "a7a6", "e4e5", "d7d5", "e5d6"}, "")
	if err != nil {
		t.Fatal(err)
	}
	snapshot := match.Snapshot()
	captured := snapshot.Moves[4].Captured
	if captured == nil || *captured != (Piece{Square: "d5", Color: "b", Kind: "p"}) {
		t.Fatalf("en passant capture = %+v", captured)
	}
	if snapshot.Material["b"]["p"] != 7 || snapshot.Material["w"]["p"] != 8 {
		t.Fatalf("material after en passant = %v", snapshot.Material)
	}
}

func TestRestoreRejectsMovesAfterCheckmate(t *testing.T) {
	match, err := Restore([]string{"f2f3", "e7e5", "g2g4", "d8h4"}, "")
	if err != nil {
		t.Fatal(err)
	}
	snapshot := match.Snapshot()
	if snapshot.Result != "0-1" || snapshot.Reason != "Checkmate" || len(snapshot.LegalMoves) != 0 || len(snapshot.BlockedMoves) != 0 {
		t.Fatalf("unexpected checkmate result = %s, %s, %v", snapshot.Result, snapshot.Reason, snapshot.LegalMoves)
	}
	if err := match.Play("a2a3"); !errors.Is(err, ErrGameOver) {
		t.Fatalf("move after checkmate = %v", err)
	}
}

func TestCheckPreviewsMovesThatCannotBePlayed(t *testing.T) {
	match, err := Restore([]string{"e2e4", "d7d5", "f1b5"}, "")
	if err != nil {
		t.Fatal(err)
	}
	snapshot := match.Snapshot()
	if !snapshot.InCheck || !slices.Contains(snapshot.BlockedMoves, "a7a6") ||
		!slices.Contains(snapshot.BlockedMoves, "b8a6") || !slices.Contains(snapshot.LegalMoves, "b8c6") {
		t.Fatalf("unexpected previews in check: blocked %v, legal %v", snapshot.BlockedMoves, snapshot.LegalMoves)
	}
	if err := match.Play("b8a6"); !errors.Is(err, ErrIllegalMove) {
		t.Fatalf("move leaving king in check = %v", err)
	}
	if err := match.Play("b8c6"); err != nil {
		t.Fatalf("blocking the check = %v", err)
	}
}

func TestPreviewsRespectKingSafetyAndCastlingRights(t *testing.T) {
	for _, testCase := range []struct {
		name          string
		fen           string
		move          string
		expectBlocked bool
	}{
		{"pinned knight", "4r1k1/8/8/8/8/8/4N3/4K3 w - - 0 1", "e2d4", true},
		{"castle through check", "4k3/8/8/8/2b5/8/8/R3K2R w KQ - 0 1", "e1g1", true},
		{"castle without rights", "4k3/8/8/8/2b5/8/8/R3K2R w Q - 0 1", "e1g1", false},
		{"castle with occupied path", "4k3/8/8/8/2b5/8/8/R3KN1R w KQ - 0 1", "e1g1", false},
	} {
		t.Run(testCase.name, func(t *testing.T) {
			position, err := chess.FEN(testCase.fen)
			if err != nil {
				t.Fatal(err)
			}
			match := Match{match: chess.NewGame(position)}
			snapshot := match.Snapshot()
			if snapshot.InCheck || slices.Contains(snapshot.LegalMoves, testCase.move) ||
				slices.Contains(snapshot.BlockedMoves, testCase.move) != testCase.expectBlocked {
				t.Fatalf("unexpected previews for %s: blocked %v, legal %v", testCase.move, snapshot.BlockedMoves, snapshot.LegalMoves)
			}
		})
	}
}
