package httpapi

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"net/url"
	"testing"

	"github.com/coreos/go-oidc/v3/oidc"
	"github.com/dmihovch/wizards-chess/backend/internal/auth"
	"github.com/oauth2-proxy/mockoidc"
)

func TestOIDCLoginUsesMockTestAccountAndRetainsInvite(t *testing.T) {
	mock, err := mockoidc.NewServer(nil)
	if err != nil {
		t.Fatal(err)
	}
	mock.Server = &http.Server{Addr: "issuer.test"}
	mock.QueueUser(&mockoidc.MockUser{Subject: "test-player-one", PreferredUsername: "Sample Player"})

	issuer := http.NewServeMux()
	issuer.HandleFunc(mockoidc.DiscoveryEndpoint, mock.Discovery)
	issuer.HandleFunc(mockoidc.AuthorizationEndpoint, mock.Authorize)
	issuer.HandleFunc(mockoidc.TokenEndpoint, mock.Token)
	issuer.HandleFunc(mockoidc.JWKSEndpoint, mock.JWKS)

	client := &http.Client{
		Transport: providerTestTransport{handler: issuer},
		CheckRedirect: func(*http.Request, []*http.Request) error {
			return http.ErrUseLastResponse
		},
	}
	ctx := oidc.ClientContext(t.Context(), client)
	testProvider, err := oidc.NewProvider(ctx, mock.Issuer())
	if err != nil {
		t.Fatal(err)
	}
	handler, _ := accountTestHandler(t, false, map[string]auth.Provider{
		auth.Google: auth.NewOIDC(testProvider, mock.ClientID, mock.ClientSecret, "http://app.test/api/auth/google/callback"),
	})

	start := httptest.NewRecorder()
	handler.ServeHTTP(start, httptest.NewRequestWithContext(ctx, http.MethodPost, "/api/auth/google?game=invite-id", nil))
	if start.Code != http.StatusSeeOther {
		t.Fatalf("sign-in start returned %d", start.Code)
	}
	authorizationURL, err := start.Result().Location()
	if err != nil {
		t.Fatal(err)
	}
	query := authorizationURL.Query()
	if query.Get("code_challenge_method") != "S256" || query.Get("code_challenge") == "" ||
		query.Get("state") == "" || query.Get("nonce") == "" {
		t.Fatal("missing PKCE, state, or nonce in authorization redirect")
	}

	authorization, err := client.Get(authorizationURL.String())
	if err != nil {
		t.Fatal(err)
	}
	defer authorization.Body.Close()
	callbackURL, err := authorization.Location()
	if err != nil {
		t.Fatal(err)
	}

	callback := func(location *url.URL) *httptest.ResponseRecorder {
		request := httptest.NewRequestWithContext(ctx, http.MethodGet, location.String(), nil)
		for _, cookie := range start.Result().Cookies() {
			request.AddCookie(cookie)
		}
		response := httptest.NewRecorder()
		handler.ServeHTTP(response, request)
		return response
	}
	otherState := *callbackURL
	modified := otherState.Query()
	modified.Set("state", "wrong")
	otherState.RawQuery = modified.Encode()
	if response := callback(&otherState); response.Header().Get("Location") != "/?auth_error=1" {
		t.Fatalf("invalid state returned %s", response.Header().Get("Location"))
	}

	response := callback(callbackURL)
	if response.Code != http.StatusSeeOther || response.Header().Get("Location") != "/?game=invite-id" {
		t.Fatalf("callback returned %d, location %q", response.Code, response.Header().Get("Location"))
	}
	accountRequest := httptest.NewRequest(http.MethodGet, "/api/account", nil)
	for _, cookie := range response.Result().Cookies() {
		accountRequest.AddCookie(cookie)
	}
	accountRecorder := httptest.NewRecorder()
	handler.ServeHTTP(accountRecorder, accountRequest)
	var result accountResponse
	if err := json.NewDecoder(accountRecorder.Body).Decode(&result); err != nil {
		t.Fatal(err)
	}
	if result.Username != "sample_player" || result.Development {
		t.Fatalf("signed-in account = %+v", result)
	}
	if replay := callback(callbackURL); replay.Header().Get("Location") != "/?auth_error=1" {
		t.Fatalf("used callback returned %s", replay.Header().Get("Location"))
	}
}

type providerTestTransport struct {
	handler http.Handler
}

func (transport providerTestTransport) RoundTrip(request *http.Request) (*http.Response, error) {
	if request.Body != nil {
		defer request.Body.Close()
	}
	response := httptest.NewRecorder()
	transport.handler.ServeHTTP(response, request)
	result := response.Result()
	result.Request = request
	return result, nil
}
