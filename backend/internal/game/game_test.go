package game

import (
	"errors"
	"testing"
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
	if snapshot.Result != "0-1" || snapshot.Reason != "Checkmate" || len(snapshot.LegalMoves) != 0 {
		t.Fatalf("unexpected checkmate result = %s, %s, %v", snapshot.Result, snapshot.Reason, snapshot.LegalMoves)
	}
	if err := match.Play("a2a3"); !errors.Is(err, ErrGameOver) {
		t.Fatalf("move after checkmate = %v", err)
	}
}
