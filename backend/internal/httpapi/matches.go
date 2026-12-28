package httpapi

import (
	"errors"
	"net/http"

	"github.com/dmihovch/wizards-chess/backend/internal/game"
	"github.com/dmihovch/wizards-chess/backend/internal/storage"
)

type matchResponse struct {
	storage.MatchSummary
	game.Snapshot
	Revision int    `json:"revision"`
	Seat     string `json:"seat"`
}

type playRequest struct {
	Revision int    `json:"revision"`
	Move     string `json:"move"`
}

type drawRequest struct {
	Revision int    `json:"revision"`
	Reason   string `json:"reason"`
}

func (api *server) listMatches(writer http.ResponseWriter, request *http.Request, username string) {
	matches, err := api.store.ListMatches(request.Context(), username)
	if err != nil {
		internalError(writer, err)
		return
	}
	writeJSON(writer, http.StatusOK, matches)
}

func (api *server) createMatch(writer http.ResponseWriter, request *http.Request, username string) {
	match, err := api.store.CreateMatch(request.Context(), username)
	if err != nil {
		internalError(writer, err)
		return
	}
	writeJSON(writer, http.StatusCreated, match)
}

func (api *server) readMatch(writer http.ResponseWriter, request *http.Request, username string) {
	match, err := api.store.ReadMatch(request.Context(), request.PathValue("id"))
	if err != nil {
		storeError(writer, err)
		return
	}
	if match.Black != "" && seat(match, username) == "" {
		storeError(writer, storage.ErrNotFound)
		return
	}
	board, err := game.Restore(match.Moves, match.DrawClaim)
	if err != nil {
		internalError(writer, err)
		return
	}
	writeMatch(writer, match, board, username)
}

func (api *server) joinMatch(writer http.ResponseWriter, request *http.Request, username string) {
	match, err := api.store.ReadMatch(request.Context(), request.PathValue("id"))
	if err != nil {
		storeError(writer, err)
		return
	}
	if seat(match, username) != "" {
		api.readMatch(writer, request, username)
		return
	}
	if match.Black != "" {
		storeError(writer, storage.ErrNotFound)
		return
	}
	if err := api.store.JoinMatch(request.Context(), match.ID, username); err != nil {
		storeError(writer, err)
		return
	}
	api.readMatch(writer, request, username)
}

func (api *server) playMove(writer http.ResponseWriter, request *http.Request, username string) {
	var input playRequest
	if !decodeJSON(writer, request, &input) {
		return
	}
	api.updateMatch(writer, request, username, input.Revision, func(match *storage.Match, board *game.Match) error {
		if err := board.Play(input.Move); err != nil {
			return err
		}
		match.Moves = append(match.Moves, input.Move)
		return nil
	})
}

func (api *server) claimDraw(writer http.ResponseWriter, request *http.Request, username string) {
	var input drawRequest
	if !decodeJSON(writer, request, &input) {
		return
	}
	api.updateMatch(writer, request, username, input.Revision, func(match *storage.Match, board *game.Match) error {
		if err := board.ClaimDraw(input.Reason); err != nil {
			return err
		}
		match.DrawClaim = input.Reason
		return nil
	})
}

func (api *server) updateMatch(writer http.ResponseWriter, request *http.Request, username string, revision int, apply func(*storage.Match, *game.Match) error) {
	match, err := api.store.ReadMatch(request.Context(), request.PathValue("id"))
	if err != nil {
		storeError(writer, err)
		return
	}
	playerSeat := seat(match, username)
	if playerSeat == "" {
		storeError(writer, storage.ErrNotFound)
		return
	}
	if match.Black == "" {
		fail(writer, http.StatusConflict, "Wait for your opponent to join.")
		return
	}
	if revision != match.Revision {
		storeError(writer, storage.ErrConflict)
		return
	}
	board, err := game.Restore(match.Moves, match.DrawClaim)
	if err != nil {
		internalError(writer, err)
		return
	}
	if playerSeat != board.Turn() {
		fail(writer, http.StatusForbidden, "It is your opponent’s turn.")
		return
	}
	if err := apply(&match, board); err != nil {
		switch {
		case errors.Is(err, game.ErrGameOver):
			fail(writer, http.StatusConflict, "The game has ended.")
		case errors.Is(err, game.ErrIllegalMove), errors.Is(err, game.ErrDrawClaim):
			fail(writer, http.StatusUnprocessableEntity, err.Error())
		default:
			internalError(writer, err)
		}
		return
	}
	if err := api.store.SaveMatch(request.Context(), match); err != nil {
		storeError(writer, err)
		return
	}
	match.Revision++
	writeMatch(writer, match, board, username)
}

func writeMatch(writer http.ResponseWriter, match storage.Match, board *game.Match, username string) {
	playerSeat := seat(match, username)
	snapshot := board.Snapshot()
	if match.Black == "" || playerSeat != snapshot.Turn {
		snapshot.LegalMoves = []string{}
		snapshot.BlockedMoves = []string{}
		snapshot.DrawClaims = []string{}
	}
	writeJSON(writer, http.StatusOK, matchResponse{
		MatchSummary: match.MatchSummary,
		Snapshot:     snapshot,
		Revision:     match.Revision,
		Seat:         playerSeat,
	})
}

func seat(match storage.Match, username string) string {
	switch username {
	case match.White:
		return "w"
	case match.Black:
		return "b"
	default:
		return ""
	}
}
