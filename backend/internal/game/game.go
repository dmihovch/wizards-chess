package game

import (
	"errors"
	"slices"

	"github.com/corentings/chess/v2"
)

var (
	ErrGameOver    = errors.New("the game has ended")
	ErrIllegalMove = errors.New("that move is illegal")
	ErrDrawClaim   = errors.New("that draw is unavailable")
)

type Piece struct {
	Square string `json:"square"`
	Color  string `json:"color"`
	Kind   string `json:"kind"`
}

type Move struct {
	UCI      string `json:"uci"`
	SAN      string `json:"san"`
	Captured *Piece `json:"captured,omitempty"`
}

type Snapshot struct {
	FEN          string                    `json:"fen"`
	Turn         string                    `json:"turn"`
	Result       string                    `json:"result"`
	Reason       string                    `json:"reason"`
	InCheck      bool                      `json:"inCheck"`
	Pieces       []Piece                   `json:"pieces"`
	Material     map[string]map[string]int `json:"material"`
	LegalMoves   []string                  `json:"legalMoves"`
	BlockedMoves []string                  `json:"blockedMoves"`
	DrawClaims   []string                  `json:"drawClaims"`
	Moves        []Move                    `json:"moves"`
}

type Match struct {
	match   *chess.Game
	moves   []Move
	inCheck bool
}

func Restore(moves []string, drawClaim string) (*Match, error) {
	match := &Match{match: chess.NewGame()}
	for _, move := range moves {
		if err := match.Play(move); err != nil {
			return nil, err
		}
	}
	if drawClaim != "" {
		if err := match.ClaimDraw(drawClaim); err != nil {
			return nil, err
		}
	}
	return match, nil
}

func (board *Match) Turn() string {
	return board.match.Position().Turn().String()
}

func (board *Match) Play(uci string) error {
	if board.match.Outcome() != chess.NoOutcome {
		return ErrGameOver
	}
	for _, legalMove := range board.match.ValidMoves() {
		if legalMove.String() != uci {
			continue
		}

		position := board.match.Position()
		entry := Move{
			UCI:      uci,
			SAN:      (chess.AlgebraicNotation{}).Encode(position, &legalMove),
			Captured: capturedPiece(position, &legalMove),
		}
		if err := board.match.Move(&legalMove, nil); err != nil {
			return err
		}
		board.moves = append(board.moves, entry)
		board.inCheck = legalMove.HasTag(chess.Check)
		return nil
	}
	return ErrIllegalMove
}

func (board *Match) ClaimDraw(reason string) error {
	if board.match.Outcome() != chess.NoOutcome {
		return ErrGameOver
	}
	for _, method := range board.match.EligibleDraws() {
		if method != chess.DrawOffer && method.String() == reason {
			if err := board.match.Draw(method); err != nil {
				return err
			}
			return nil
		}
	}
	return ErrDrawClaim
}

func (board *Match) Snapshot() Snapshot {
	position := board.match.Position()
	snapshot := Snapshot{
		FEN:          board.match.FEN(),
		Turn:         position.Turn().String(),
		Result:       board.match.Outcome().String(),
		Reason:       board.match.Method().String(),
		InCheck:      board.inCheck,
		Pieces:       make([]Piece, 0, 32),
		Material:     map[string]map[string]int{"w": {}, "b": {}},
		LegalMoves:   []string{},
		BlockedMoves: []string{},
		DrawClaims:   []string{},
		Moves:        make([]Move, len(board.moves)),
	}

	for square := chess.A1; square <= chess.H8; square++ {
		piece := position.Board().Piece(square)
		if piece != chess.NoPiece {
			entry := Piece{Square: square.String(), Color: piece.Color().String(), Kind: piece.Type().String()}
			snapshot.Pieces = append(snapshot.Pieces, entry)
			snapshot.Material[entry.Color][entry.Kind]++
		}
	}
	for index, move := range board.moves {
		snapshot.Moves[index] = move
		if move.Captured != nil {
			captured := *move.Captured
			snapshot.Moves[index].Captured = &captured
		}
	}
	if board.match.Outcome() == chess.NoOutcome {
		for _, legalMove := range board.match.ValidMoves() {
			snapshot.LegalMoves = append(snapshot.LegalMoves, legalMove.String())
		}
		for _, blockedMove := range board.match.UnsafeMoves() {
			snapshot.BlockedMoves = append(snapshot.BlockedMoves, blockedMove.String())
		}
		snapshot.BlockedMoves = append(snapshot.BlockedMoves, blockedCastles(position, snapshot.LegalMoves)...)
		for _, method := range board.match.EligibleDraws() {
			if method != chess.DrawOffer {
				snapshot.DrawClaims = append(snapshot.DrawClaims, method.String())
			}
		}
	}
	return snapshot
}

func blockedCastles(position *chess.Position, legalMoves []string) []string {
	// UnsafeMoves excludes castling. A castle with retained rights and a clear path can still be previewed.
	color := position.Turn()
	rank := chess.Rank1
	if color == chess.Black {
		rank = chess.Rank8
	}
	king := chess.NewSquare(chess.FileE, rank)
	board := position.Board()
	if board.Piece(king) != chess.NewPiece(chess.King, color) {
		return nil
	}

	var blocked []string
	for _, castle := range [...]struct {
		side        chess.Side
		rook        chess.File
		destination chess.File
		path        []chess.File
	}{
		{chess.KingSide, chess.FileH, chess.FileG, []chess.File{chess.FileF, chess.FileG}},
		{chess.QueenSide, chess.FileA, chess.FileC, []chess.File{chess.FileB, chess.FileC, chess.FileD}},
	} {
		if !position.CastleRights().CanCastle(color, castle.side) ||
			board.Piece(chess.NewSquare(castle.rook, rank)) != chess.NewPiece(chess.Rook, color) {
			continue
		}
		uci := king.String() + chess.NewSquare(castle.destination, rank).String()
		if slices.Contains(legalMoves, uci) {
			continue
		}
		if !slices.ContainsFunc(castle.path, func(file chess.File) bool {
			return board.Piece(chess.NewSquare(file, rank)) != chess.NoPiece
		}) {
			blocked = append(blocked, uci)
		}
	}
	return blocked
}

func capturedPiece(position *chess.Position, move *chess.Move) *Piece {
	square := move.S2()
	if move.HasTag(chess.EnPassant) {
		square = chess.NewSquare(square.File(), move.S1().Rank())
	}
	piece := position.Board().Piece(square)
	if piece == chess.NoPiece {
		return nil
	}
	return &Piece{Square: square.String(), Color: piece.Color().String(), Kind: piece.Type().String()}
}
