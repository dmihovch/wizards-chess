package auth

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"strconv"
	"time"

	"github.com/coreos/go-oidc/v3/oidc"
	"golang.org/x/oauth2"
	"golang.org/x/oauth2/github"
)

const (
	Google = "google"
	GitHub = "github"

	providerTimeout = 5 * time.Second
	maxProfileBytes = 256 * 1024
)

type Identity struct {
	Subject string
	Name    string
}

type Provider struct {
	config     oauth2.Config
	verifier   *oidc.IDTokenVerifier
	profileURL string
}

func NewGoogle(clientID string, secret string, callback string) Provider {
	google := oidc.ProviderConfig{
		IssuerURL:  "https://accounts.google.com",
		AuthURL:    "https://accounts.google.com/o/oauth2/v2/auth",
		TokenURL:   "https://oauth2.googleapis.com/token",
		JWKSURL:    "https://www.googleapis.com/oauth2/v3/certs",
		Algorithms: []string{oidc.RS256},
	}
	ctx := oidc.ClientContext(context.Background(), &http.Client{Timeout: providerTimeout})
	return NewOIDC(google.NewProvider(ctx), clientID, secret, callback)
}

func NewOIDC(provider *oidc.Provider, clientID string, secret string, callback string) Provider {
	return Provider{
		config: oauth2.Config{
			ClientID: clientID, ClientSecret: secret, RedirectURL: callback,
			Endpoint: provider.Endpoint(), Scopes: []string{oidc.ScopeOpenID, "profile"},
		},
		verifier: provider.Verifier(&oidc.Config{ClientID: clientID}),
	}
}

func NewGitHub(clientID string, secret string, callback string) Provider {
	return Provider{
		config:     oauth2.Config{ClientID: clientID, ClientSecret: secret, RedirectURL: callback, Endpoint: github.Endpoint},
		profileURL: "https://api.github.com/user",
	}
}

func (provider Provider) AuthorizationURL(state string, verifier string, nonce string) string {
	options := []oauth2.AuthCodeOption{oauth2.S256ChallengeOption(verifier)}
	if provider.verifier != nil {
		options = append(options, oidc.Nonce(nonce))
	}
	return provider.config.AuthCodeURL(state, options...)
}

func (provider Provider) Authenticate(ctx context.Context, code string, verifier string, nonce string) (Identity, error) {
	ctx, cancel := context.WithTimeout(ctx, providerTimeout)
	defer cancel()
	token, err := provider.config.Exchange(ctx, code, oauth2.VerifierOption(verifier))
	if err != nil {
		return Identity{}, fmt.Errorf("exchange authorization code: %w", err)
	}
	if provider.verifier != nil {
		return provider.oidcIdentity(ctx, token, nonce)
	}
	return provider.githubIdentity(ctx, token)
}

func (provider Provider) oidcIdentity(ctx context.Context, token *oauth2.Token, nonce string) (Identity, error) {
	rawIDToken, exists := token.Extra("id_token").(string)
	if !exists {
		return Identity{}, errors.New("provider returned no ID token")
	}
	idToken, err := provider.verifier.Verify(ctx, rawIDToken)
	if err != nil {
		return Identity{}, err
	}
	if nonce == "" || idToken.Nonce != nonce || idToken.Subject == "" {
		return Identity{}, errors.New("provider returned an invalid nonce or empty subject")
	}
	var claims struct {
		Name              string `json:"name"`
		PreferredUsername string `json:"preferred_username"`
	}
	if err := idToken.Claims(&claims); err != nil {
		return Identity{}, err
	}
	name := claims.Name
	if name == "" {
		name = claims.PreferredUsername
	}
	return Identity{Subject: idToken.Subject, Name: name}, nil
}

func (provider Provider) githubIdentity(ctx context.Context, token *oauth2.Token) (Identity, error) {
	request, err := http.NewRequestWithContext(ctx, http.MethodGet, provider.profileURL, nil)
	if err != nil {
		return Identity{}, err
	}
	request.Header.Set("Accept", "application/vnd.github+json")
	request.Header.Set("User-Agent", "Wizards-Chess")
	token.SetAuthHeader(request)
	response, err := oauth2.NewClient(ctx, nil).Do(request)
	if err != nil {
		return Identity{}, err
	}
	defer response.Body.Close()
	if response.StatusCode != http.StatusOK {
		return Identity{}, fmt.Errorf("GitHub profile request returned status %d", response.StatusCode)
	}
	var profile struct {
		ID    int64  `json:"id"`
		Login string `json:"login"`
	}
	if err := json.NewDecoder(io.LimitReader(response.Body, maxProfileBytes)).Decode(&profile); err != nil {
		return Identity{}, err
	}
	if profile.ID <= 0 {
		return Identity{}, errors.New("GitHub returned an invalid account ID")
	}
	return Identity{Subject: strconv.FormatInt(profile.ID, 10), Name: profile.Login}, nil
}
