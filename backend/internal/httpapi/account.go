package httpapi

import (
	"context"
	"net"
	"net/http"
	"net/netip"
	"regexp"
	"slices"
	"strings"
)

var usernamePattern = regexp.MustCompile(`^[a-z0-9_]{3,24}$`)

type accountResponse struct {
	Username    string   `json:"username"`
	Providers   []string `json:"providers"`
	Development bool     `json:"development"`
}

func (api *server) account(writer http.ResponseWriter, request *http.Request) {
	providers := make([]string, 0, len(api.providers))
	for name := range api.providers {
		providers = append(providers, name)
	}
	slices.Sort(providers)
	writeJSON(writer, http.StatusOK, accountResponse{
		Username:    api.sessions.GetString(request.Context(), accountKey),
		Providers:   providers,
		Development: api.development && localDevelopmentRequest(request),
	})
}

func (api *server) developmentLogin(writer http.ResponseWriter, request *http.Request) {
	if !localDevelopmentRequest(request) {
		http.NotFound(writer, request)
		return
	}
	var input struct {
		Username string `json:"username"`
	}
	if !decodeJSON(writer, request, &input) {
		return
	}
	username := strings.ToLower(strings.TrimSpace(input.Username))
	if !usernamePattern.MatchString(username) {
		fail(writer, http.StatusBadRequest, "Use a username of 3–24 letters, digits or underscores.")
		return
	}
	if err := api.store.EnsureDevelopmentUser(request.Context(), username); err != nil {
		internalError(writer, err)
		return
	}
	if err := api.setAccount(request.Context(), username); err != nil {
		internalError(writer, err)
		return
	}
	api.account(writer, request)
}

func (api *server) setAccount(ctx context.Context, username string) error {
	if err := api.sessions.RenewToken(ctx); err != nil {
		return err
	}
	api.sessions.Put(ctx, accountKey, username)
	return nil
}

func (api *server) logout(writer http.ResponseWriter, request *http.Request) {
	if err := api.sessions.Destroy(request.Context()); err != nil {
		internalError(writer, err)
		return
	}
	api.account(writer, request)
}

func localDevelopmentRequest(request *http.Request) bool {
	remote, _, err := net.SplitHostPort(request.RemoteAddr)
	if err != nil {
		return false
	}
	address, err := netip.ParseAddr(remote)
	if err != nil || !address.Unmap().IsLoopback() {
		return false
	}
	host, _, err := net.SplitHostPort(request.Host)
	if err != nil {
		host = strings.Trim(request.Host, "[]")
	}
	if strings.EqualFold(host, "localhost") {
		return true
	}
	address, err = netip.ParseAddr(host)
	return err == nil && address.IsLoopback()
}
