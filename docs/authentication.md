# Authentication

## Libraries

Wizards Chess uses Go's `golang.org/x/oauth2` for authorization code exchange and PKCE with GitHub and Google. Google's adapter uses `go-oidc` to verify ID tokens and check the nonce. GitHub's adapter gets the numeric account ID from the authenticated `/user` endpoint. Both flows store OAuth state in the existing SCS session, renew the app session after sign-in, and discard provider tokens after identity verification. [Go OAuth2](https://pkg.go.dev/golang.org/x/oauth2), [go-oidc](https://pkg.go.dev/github.com/coreos/go-oidc/v3/oidc), [GitHub OAuth flow](https://docs.github.com/en/apps/oauth-apps/building-oauth-apps/authorizing-oauth-apps#web-application-flow), [GitHub authenticated user](https://docs.github.com/en/rest/users/users#get-the-authenticated-user), [Google OpenID Connect](https://developers.google.com/identity/openid-connect/openid-connect)

Goth's Gothic layer bundles provider and session handling. The OAuth2 and OIDC clients integrate with the project's existing SCS SQLite sessions. `mockoidc` supplies seeded users and signed ID tokens for automated callback tests. The GitHub adapter test exercises the token and profile requests with an HTTP fixture. Local browser testing uses a test username and the normal app session flow. [Goth](https://github.com/markbates/goth), [mockoidc](https://github.com/oauth2-proxy/mockoidc)

## Provider setup

1. Choose the browser origin, such as `https://chess.example.com`. For local OAuth integration, choose the origin the browser actually uses, such as `http://localhost:8080` when Go serves the built frontend.
2. Create a GitHub OAuth App with the origin as its homepage URL and register the exact callback below. In Google Cloud, create a Web application OAuth client, configure the consent screen, and register the exact Google callback. Add a Google test user while the consent screen is in testing. [GitHub OAuth App registration](https://docs.github.com/en/apps/oauth-apps/building-oauth-apps/creating-an-oauth-app), [Google OAuth web server setup](https://developers.google.com/identity/protocols/oauth2/web-server)
3. Set the variables in the Go server or hosting environment. Configure either provider or both. Use a dedicated production-mode SQLite file for OAuth, including when testing real providers on localhost.

| Setting | Value |
| --- | --- |
| `WIZARDS_CHESS_ORIGIN` | The browser origin |
| `WIZARDS_CHESS_DATABASE` | A separate production-mode SQLite path |
| `WIZARDS_CHESS_GITHUB_CLIENT_ID`, `WIZARDS_CHESS_GITHUB_CLIENT_SECRET` | GitHub OAuth App credentials |
| `WIZARDS_CHESS_GOOGLE_CLIENT_ID`, `WIZARDS_CHESS_GOOGLE_CLIENT_SECRET` | Google Web application OAuth credentials |
| `WIZARDS_CHESS_SECURE_COOKIES` | `true` for HTTPS |

| Provider | Exact redirect path on the browser origin |
| --- | --- |
| GitHub | `/api/auth/github/callback` |
| Google | `/api/auth/google/callback` |

For example, on `https://chess.example.com`, the Google callback is `https://chess.example.com/api/auth/google/callback`. Keep client secrets in the server environment. Follow the [deployment guide](deployment.md) for the persistent disk configuration.

To try a real provider locally, build the frontend with `npm --prefix frontend run build`, set the provider variables, and run the backend from the repo root.

```sh
WIZARDS_CHESS_ORIGIN=http://localhost:8080 \
WIZARDS_CHESS_DATABASE=../var/wizards-chess.oauth.sqlite \
go -C backend run ./cmd/server
```

Open `http://localhost:8080`. The provider's registered callback must use the same host and port.

## Identity and existing data

A pair of provider name and provider subject identifies a player. The app uses Google’s signed `sub` or GitHub’s numeric user ID. A provider-side username or display label can change while a player's existing games remain associated with the same internal account. A first-time sign-in creates a handle from the profile name, using a suffix if that handle is taken. GitHub and Google identities are separate until an explicitly verified linking flow exists.

The first open marks a database as development or production. Existing local users can enter the same test username to recover their games. The old username/password endpoints are retired. Legacy player and match rows, including the historical password hashes in existing files, are preserved. Any existing production password-only account requires a verified migration to an OAuth identity before its old games can be accessed. Sessions created before the switchover require a new sign-in.

Development sign-in requires both a loopback connection and a loopback request host. It is available only with the development database. Use two browser profiles or a regular and private window for two simultaneous test players.
