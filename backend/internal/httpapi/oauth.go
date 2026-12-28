package httpapi

import (
	"crypto/rand"
	"crypto/subtle"
	"encoding/json"
	"log"
	"net/http"
	"net/url"
	"regexp"
	"strings"
	"time"

	"golang.org/x/oauth2"
)

const (
	oauthFlowKey  = "pendingOAuth"
	oauthLifetime = 10 * time.Minute
	maxGameIDSize = 128
	maxHandleSize = 24
)

var handleSeparators = regexp.MustCompile(`[^a-z0-9_]+`)

type oauthFlow struct {
	Provider string
	State    string
	Verifier string
	Nonce    string
	Game     string
	Deadline time.Time
}

func (api *server) startOAuth(writer http.ResponseWriter, request *http.Request) {
	name := request.PathValue("provider")
	provider, available := api.providers[name]
	if !available {
		http.NotFound(writer, request)
		return
	}
	game := request.URL.Query().Get("game")
	if len(game) > maxGameIDSize {
		fail(writer, http.StatusBadRequest, "Invalid game invite.")
		return
	}
	flow := oauthFlow{
		Provider: name, State: rand.Text(), Verifier: oauth2.GenerateVerifier(), Nonce: rand.Text(),
		Game: game, Deadline: time.Now().Add(oauthLifetime),
	}
	encoded, err := json.Marshal(flow)
	if err != nil {
		internalError(writer, err)
		return
	}
	api.sessions.Put(request.Context(), oauthFlowKey, encoded)
	writer.Header().Set("Cache-Control", "no-store")
	http.Redirect(writer, request, provider.AuthorizationURL(flow.State, flow.Verifier, flow.Nonce), http.StatusSeeOther)
}

func (api *server) finishOAuth(writer http.ResponseWriter, request *http.Request) {
	name := request.PathValue("provider")
	provider, available := api.providers[name]
	if !available {
		http.NotFound(writer, request)
		return
	}
	writer.Header().Set("Cache-Control", "no-store")

	ctx := request.Context()
	query := request.URL.Query()
	var flow oauthFlow
	if err := json.Unmarshal(api.sessions.GetBytes(ctx, oauthFlowKey), &flow); err != nil ||
		flow.Provider != name || time.Now().After(flow.Deadline) || flow.State == "" ||
		subtle.ConstantTimeCompare([]byte(flow.State), []byte(query.Get("state"))) != 1 {
		redirectAfterOAuth(writer, request, "", true)
		return
	}
	api.sessions.Remove(ctx, oauthFlowKey)
	if query.Has("error") || query.Get("code") == "" {
		redirectAfterOAuth(writer, request, flow.Game, true)
		return
	}
	identity, err := provider.Authenticate(ctx, query.Get("code"), flow.Verifier, flow.Nonce)
	if err != nil {
		// Some provider errors include token response details.
		log.Printf("%s sign-in failed during provider verification", name)
		redirectAfterOAuth(writer, request, flow.Game, true)
		return
	}
	username, err := api.store.ExternalUser(ctx, name, identity.Subject, accountHandle(identity.Name))
	if err != nil {
		internalError(writer, err)
		return
	}
	if err := api.setAccount(ctx, username); err != nil {
		internalError(writer, err)
		return
	}
	redirectAfterOAuth(writer, request, flow.Game, false)
}

func accountHandle(name string) string {
	handle := strings.Trim(handleSeparators.ReplaceAllString(strings.ToLower(name), "_"), "_")
	if len(handle) < 3 {
		return "player"
	}
	return handle[:min(maxHandleSize, len(handle))]
}

func redirectAfterOAuth(writer http.ResponseWriter, request *http.Request, game string, failed bool) {
	query := make(url.Values)
	if game != "" {
		query.Set("game", game)
	}
	if failed {
		query.Set("auth_error", "1")
	}
	destination := url.URL{Path: "/", RawQuery: query.Encode()}
	http.Redirect(writer, request, destination.String(), http.StatusSeeOther)
}
