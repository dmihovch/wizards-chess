package main

import (
	"errors"
	"fmt"
	"net/netip"
	"net/url"
	"os"

	"github.com/dmihovch/wizards-chess/backend/internal/auth"
)

func configuredProviders(development bool, secureCookies bool) (map[string]auth.Provider, error) {
	providers := make(map[string]auth.Provider)
	if development && secureCookies {
		return nil, errors.New("HTTPS deployment requires WIZARDS_CHESS_DATABASE")
	}

	for _, configuration := range []struct {
		name       string
		envPrefix  string
		initialize func(string, string, string) auth.Provider
	}{
		{auth.GitHub, "WIZARDS_CHESS_GITHUB", auth.NewGitHub},
		{auth.Google, "WIZARDS_CHESS_GOOGLE", auth.NewGoogle},
	} {
		clientID := os.Getenv(configuration.envPrefix + "_CLIENT_ID")
		secret := os.Getenv(configuration.envPrefix + "_CLIENT_SECRET")
		if clientID == "" && secret == "" {
			continue
		}
		if development {
			return nil, errors.New("OAuth providers require a separate WIZARDS_CHESS_DATABASE")
		}
		if clientID == "" || secret == "" {
			return nil, fmt.Errorf("set both OAuth credentials for %s", configuration.name)
		}

		origin, err := url.Parse(os.Getenv("WIZARDS_CHESS_ORIGIN"))
		if err != nil || origin.Hostname() == "" || origin.User != nil || (origin.Path != "" && origin.Path != "/") ||
			origin.ForceQuery || origin.RawQuery != "" || origin.Fragment != "" {
			return nil, errors.New("WIZARDS_CHESS_ORIGIN must be the browser origin with no path, query, or credentials")
		}
		if origin.Scheme == "https" {
			if !secureCookies {
				return nil, errors.New("HTTPS OAuth requires WIZARDS_CHESS_SECURE_COOKIES=true")
			}
		} else if origin.Scheme != "http" || !localOAuthHost(origin.Hostname()) {
			return nil, errors.New("OAuth requires an HTTPS origin or an HTTP loopback origin")
		}
		callback := origin.Scheme + "://" + origin.Host + "/api/auth/" + configuration.name + "/callback"
		providers[configuration.name] = configuration.initialize(clientID, secret, callback)
	}
	return providers, nil
}

func localOAuthHost(host string) bool {
	if host == "localhost" {
		return true
	}
	address, err := netip.ParseAddr(host)
	return err == nil && address.IsLoopback()
}
