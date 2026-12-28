# Architecture

## Runtime layout

| Location | Responsibility |
| --- | --- |
| `backend/cmd/server` | HTTP server, static build, session configuration, SQLite connection, health check |
| `backend/internal/auth` | OAuth code exchange and provider identity verification |
| `backend/internal/httpapi` | Account and match endpoints, authentication, authorization, revision checks, JSON responses |
| `backend/internal/storage` | SQLite schema and queries for accounts, sessions, and matches |
| `backend/internal/game` | Replaying a standard position, validating moves, deriving material and capture records, draw and result state |
| `frontend/src` | Account screens, game lobby, invite and board controls, move history |
| `frontend/vite.config.ts` | Local proxy from browser `/api` requests to Go |
| [`shared/http-api.md`](../shared/http-api.md) | HTTP requests and match snapshots used by both applications |

GitHub and Google establish the player's identity. SCS renews the app session token on sign-in and keeps sessions in SQLite. The browser receives an HTTP-only, SameSite=Lax session cookie with a 14-day server-side lifetime. Development and production use different cookie names and database files. Go’s cross-origin protection checks browser requests that change state. [Authentication](authentication.md), [SCS](https://github.com/alexedwards/scs)

## Storage and future systems

SQLite stores the ordered UCI history and any accepted draw claim. The rules package replays history each time it loads a game, preserving the context needed for repetition. The database increments the revision in the same conditional update that saves the move or claim. A second write against that revision fails. Join uses a separate conditional update and also increments the revision. The browser treats the accepted snapshot as game state.

When engine play or presentation needs committed events, add a versioned move event with match ID, ply, mover ID, captured ID, source, destination, promotion, and castling rook movement. Publish or queue it only after the write succeeds. Start with a bounded worker on the same service for analysis. Use position-only caches for analysis jobs whose engine inputs match, including history when needed. Skip or discard superseded previews by revision and candidate.

When cross-game progression ships, store player and roster profiles, per-piece trust and learned traits, and versioned evidence. Store rating changes by match and rating pool. Apply end-of-game updates with an idempotent key per result and participant. If tactical evidence arrives later, apply it in a separate idempotent assessment update. Use `(match_id, ply)` or a stable evidence ID to de-duplicate replay and retries.
