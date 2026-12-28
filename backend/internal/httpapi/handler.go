package httpapi

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"log"
	"mime"
	"net/http"

	"github.com/alexedwards/scs/v2"
	"github.com/dmihovch/wizards-chess/backend/internal/auth"
	"github.com/dmihovch/wizards-chess/backend/internal/storage"
)

const (
	maxCommandBytes = 1024
	accountKey      = "username"
)

type Repository interface {
	EnsureDevelopmentUser(context.Context, string) error
	ExternalUser(context.Context, string, string, string) (string, error)
	CreateMatch(context.Context, string) (storage.MatchSummary, error)
	ListMatches(context.Context, string) ([]storage.MatchSummary, error)
	ReadMatch(context.Context, string) (storage.Match, error)
	JoinMatch(context.Context, string, string) error
	SaveMatch(context.Context, storage.Match) error
}

type server struct {
	store       Repository
	sessions    *scs.SessionManager
	providers   map[string]auth.Provider
	development bool
}

type errorResponse struct {
	Error string `json:"error"`
}

func NewHandler(store Repository, sessions *scs.SessionManager, providers map[string]auth.Provider, development bool) http.Handler {
	api := &server{
		store: store, sessions: sessions, providers: providers, development: development,
	}
	mux := http.NewServeMux()
	mux.HandleFunc("GET /api/account", api.account)
	mux.HandleFunc("POST /api/auth/{provider}", api.startOAuth)
	mux.HandleFunc("GET /api/auth/{provider}/callback", api.finishOAuth)
	if development {
		mux.HandleFunc("POST /api/auth/development", api.developmentLogin)
	}
	mux.HandleFunc("POST /api/logout", api.logout)
	mux.HandleFunc("GET /api/matches", api.withAccount(api.listMatches))
	mux.HandleFunc("POST /api/matches", api.withAccount(api.createMatch))
	mux.HandleFunc("GET /api/matches/{id}", api.withAccount(api.readMatch))
	mux.HandleFunc("POST /api/matches/{id}/join", api.withAccount(api.joinMatch))
	mux.HandleFunc("POST /api/matches/{id}/moves", api.withAccount(api.playMove))
	mux.HandleFunc("POST /api/matches/{id}/draw", api.withAccount(api.claimDraw))
	return http.NewCrossOriginProtection().Handler(sessions.LoadAndSave(mux))
}

func (api *server) withAccount(handle func(http.ResponseWriter, *http.Request, string)) http.HandlerFunc {
	return func(writer http.ResponseWriter, request *http.Request) {
		username := api.sessions.GetString(request.Context(), accountKey)
		if username == "" {
			fail(writer, http.StatusUnauthorized, "Sign in to continue.")
			return
		}
		handle(writer, request, username)
	}
}

func decodeJSON(writer http.ResponseWriter, request *http.Request, target any) bool {
	contentType, _, err := mime.ParseMediaType(request.Header.Get("Content-Type"))
	if err != nil || contentType != "application/json" {
		fail(writer, http.StatusUnsupportedMediaType, "Send application/json.")
		return false
	}
	decoder := json.NewDecoder(http.MaxBytesReader(writer, request.Body, maxCommandBytes))
	decoder.DisallowUnknownFields()
	if decoder.Decode(target) != nil || decoder.Decode(new(json.RawMessage)) != io.EOF {
		fail(writer, http.StatusBadRequest, "Send one valid JSON object.")
		return false
	}
	return true
}

func fail(writer http.ResponseWriter, status int, message string) {
	writeJSON(writer, status, errorResponse{Error: message})
}

func internalError(writer http.ResponseWriter, err error) {
	log.Printf("request failed: %v", err)
	fail(writer, http.StatusInternalServerError, "The server could not complete the request.")
}

func writeJSON(writer http.ResponseWriter, status int, body any) {
	writer.Header().Set("Content-Type", "application/json")
	writer.Header().Set("Cache-Control", "no-store")
	writer.WriteHeader(status)
	_ = json.NewEncoder(writer).Encode(body)
}

func storeError(writer http.ResponseWriter, err error) {
	switch {
	case errors.Is(err, storage.ErrNotFound):
		fail(writer, http.StatusNotFound, "Game not found.")
	case errors.Is(err, storage.ErrConflict):
		fail(writer, http.StatusConflict, "The game changed. Refresh and try again.")
	default:
		internalError(writer, err)
	}
}
