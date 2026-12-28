package auth

import (
	"context"
	"net/http"
	"net/http/httptest"
	"net/url"
	"testing"

	"golang.org/x/oauth2"
)

func TestGitHubUsesAuthenticatedAccountID(t *testing.T) {
	provider := NewGitHub("fixture-client", "fixture-secret", "https://chess.example/api/auth/github/callback")
	provider.config.Endpoint = oauth2.Endpoint{
		AuthURL: "https://provider.test/authorize", TokenURL: "https://provider.test/token",
		AuthStyle: oauth2.AuthStyleInParams,
	}
	provider.profileURL = "https://provider.test/user"
	client := &http.Client{Transport: fixtureTransport(func(writer http.ResponseWriter, request *http.Request) {
		switch request.URL.Path {
		case "/token":
			if request.Method != http.MethodPost || request.FormValue("code") != "fixture-code" ||
				request.FormValue("code_verifier") != "fixture-verifier" {
				t.Error("token request omitted the authorization code or PKCE verifier")
			}
			writer.Header().Set("Content-Type", "application/json")
			_, _ = writer.Write([]byte(`{"access_token":"fixture-access","token_type":"Bearer"}`))
		case "/user":
			if request.Header.Get("Authorization") != "Bearer fixture-access" {
				t.Error("profile request omitted the provider access token")
			}
			_, _ = writer.Write([]byte(`{"id":8495,"login":"sample-login","email":"ignored@example.com"}`))
		default:
			t.Errorf("unexpected provider request %s", request.URL.Path)
			writer.WriteHeader(http.StatusNotFound)
		}
	})}
	requestContext := context.WithValue(t.Context(), oauth2.HTTPClient, client)

	authorizationURL, err := url.Parse(provider.AuthorizationURL("fixture-state", "fixture-verifier", ""))
	if err != nil {
		t.Fatal(err)
	}
	if authorizationURL.Query().Get("code_challenge_method") != "S256" || authorizationURL.Query().Has("scope") {
		t.Fatal("GitHub sign-in must use PKCE and request no extra scopes")
	}
	identity, err := provider.Authenticate(requestContext, "fixture-code", "fixture-verifier", "")
	if err != nil {
		t.Fatal(err)
	}
	if identity != (Identity{Subject: "8495", Name: "sample-login"}) {
		t.Fatalf("GitHub profile mapped to %+v", identity)
	}
}

type fixtureTransport http.HandlerFunc

func (transport fixtureTransport) RoundTrip(request *http.Request) (*http.Response, error) {
	if request.Body != nil {
		defer request.Body.Close()
	}
	response := httptest.NewRecorder()
	transport(response, request)
	return response.Result(), nil
}
