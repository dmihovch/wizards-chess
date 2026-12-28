package httpapi

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"strings"
	"testing"

	"github.com/alexedwards/scs/v2"
	"github.com/dmihovch/wizards-chess/backend/internal/auth"
	"github.com/dmihovch/wizards-chess/backend/internal/storage"
)

func TestDevelopmentLoginIsLocalAndKeepsExistingGames(t *testing.T) {
	handler, store := accountTestHandler(t, true, nil)
	if err := store.EnsureDevelopmentUser(t.Context(), "local_player"); err != nil {
		t.Fatal(err)
	}
	match, err := store.CreateMatch(t.Context(), "local_player")
	if err != nil {
		t.Fatal(err)
	}
	for _, testCase := range []struct {
		host   string
		remote string
		status int
	}{
		{host: "127.0.0.1:5173", remote: "127.0.0.1:8080", status: http.StatusOK},
		{host: "public.example", remote: "127.0.0.1:8080", status: http.StatusNotFound},
		{host: "127.0.0.1:5173", remote: "192.0.2.4:8080", status: http.StatusNotFound},
	} {
		request := httptest.NewRequest(http.MethodPost, "/api/auth/development", strings.NewReader(`{"username":"local_player"}`))
		request.Host = testCase.host
		request.RemoteAddr = testCase.remote
		request.Header.Set("Content-Type", "application/json")
		response := httptest.NewRecorder()
		handler.ServeHTTP(response, request)
		if response.Code != testCase.status {
			t.Fatalf("%s from %s returned %d", testCase.host, testCase.remote, response.Code)
		}
		if response.Code != http.StatusOK {
			continue
		}
		gameRequest := httptest.NewRequest(http.MethodGet, "/api/matches", nil)
		for _, cookie := range response.Result().Cookies() {
			gameRequest.AddCookie(cookie)
		}
		gamesResponse := httptest.NewRecorder()
		handler.ServeHTTP(gamesResponse, gameRequest)
		var matches []storage.MatchSummary
		if err := json.NewDecoder(gamesResponse.Body).Decode(&matches); err != nil {
			t.Fatal(err)
		}
		if len(matches) != 1 || matches[0].ID != match.ID {
			t.Fatalf("games after local sign-in = %+v", matches)
		}
	}
}

func TestProductionExcludesDevelopmentAndPasswordSignIn(t *testing.T) {
	handler, _ := accountTestHandler(t, false, nil)
	for _, endpoint := range []string{"/api/auth/development", "/api/login", "/api/register"} {
		response := httptest.NewRecorder()
		handler.ServeHTTP(response, httptest.NewRequest(http.MethodPost, endpoint, nil))
		if response.Code != http.StatusNotFound {
			t.Fatalf("%s returned %d", endpoint, response.Code)
		}
	}
}

func accountTestHandler(t *testing.T, development bool, providers map[string]auth.Provider) (http.Handler, *storage.SQLite) {
	t.Helper()
	mode := "production"
	if development {
		mode = "development"
	}
	store, err := storage.Open(filepath.Join(t.TempDir(), "accounts.sqlite"), mode)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { store.DB.Close() })
	return NewHandler(store, scs.New(), providers, development), store
}
