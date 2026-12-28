package httpapi

import (
	"errors"
	"net/http"
	"regexp"
	"strings"
	"unicode/utf8"

	"github.com/dmihovch/wizards-chess/backend/internal/storage"
	"golang.org/x/crypto/bcrypt"
)

const (
	minPasswordCharacters = 15
	maxPasswordBytes      = 72
)

var usernamePattern = regexp.MustCompile(`^[a-z0-9_]{3,24}$`)

type credentials struct {
	Username string `json:"username"`
	Password string `json:"password"`
}

type accountResponse struct {
	Username string `json:"username"`
}

func (api *server) account(writer http.ResponseWriter, request *http.Request) {
	writeJSON(writer, http.StatusOK, accountResponse{Username: api.sessions.GetString(request.Context(), accountKey)})
}

func (api *server) register(writer http.ResponseWriter, request *http.Request) {
	var input credentials
	if !decodeJSON(writer, request, &input) {
		return
	}
	username := strings.ToLower(strings.TrimSpace(input.Username))
	if !usernamePattern.MatchString(username) || utf8.RuneCountInString(input.Password) < minPasswordCharacters || len(input.Password) > maxPasswordBytes {
		fail(writer, http.StatusBadRequest, "Use a username of 3–24 letters, digits or underscores and a password with at least 15 characters and at most 72 bytes.")
		return
	}
	if !api.acquirePasswordSlot(writer) {
		return
	}
	defer func() { <-api.passwordSlots }()
	hash, err := bcrypt.GenerateFromPassword([]byte(input.Password), bcrypt.DefaultCost)
	if err != nil {
		internalError(writer, err)
		return
	}
	if err := api.store.CreateUser(request.Context(), username, hash); err != nil {
		if errors.Is(err, storage.ErrConflict) {
			fail(writer, http.StatusConflict, "That username is already in use.")
			return
		}
		internalError(writer, err)
		return
	}
	api.signIn(writer, request, username)
}

func (api *server) login(writer http.ResponseWriter, request *http.Request) {
	var input credentials
	if !decodeJSON(writer, request, &input) {
		return
	}
	username := strings.ToLower(strings.TrimSpace(input.Username))
	if !usernamePattern.MatchString(username) || len(input.Password) > maxPasswordBytes {
		fail(writer, http.StatusUnauthorized, "Invalid username or password.")
		return
	}
	if !api.acquirePasswordSlot(writer) {
		return
	}
	defer func() { <-api.passwordSlots }()
	hash, err := api.store.PasswordHash(request.Context(), username)
	missing := errors.Is(err, storage.ErrNotFound)
	if missing {
		hash = api.dummyHash
	} else if err != nil {
		internalError(writer, err)
		return
	}
	if bcrypt.CompareHashAndPassword(hash, []byte(input.Password)) != nil || missing {
		fail(writer, http.StatusUnauthorized, "Invalid username or password.")
		return
	}
	api.signIn(writer, request, username)
}

func (api *server) acquirePasswordSlot(writer http.ResponseWriter) bool {
	select {
	case api.passwordSlots <- struct{}{}:
		return true
	default:
		fail(writer, http.StatusTooManyRequests, "Too many sign-in requests. Try again shortly.")
		return false
	}
}

func (api *server) signIn(writer http.ResponseWriter, request *http.Request, username string) {
	ctx := request.Context()
	if err := api.sessions.RenewToken(ctx); err != nil {
		internalError(writer, err)
		return
	}
	api.sessions.Put(ctx, accountKey, username)
	writeJSON(writer, http.StatusOK, accountResponse{Username: username})
}

func (api *server) logout(writer http.ResponseWriter, request *http.Request) {
	if err := api.sessions.Destroy(request.Context()); err != nil {
		internalError(writer, err)
		return
	}
	writeJSON(writer, http.StatusOK, accountResponse{})
}
