# HTTP API

| Request | Response |
| --- | --- |
| `GET /api/account` | Current username or an empty username, enabled OAuth providers, and local test sign-in availability |
| `POST /api/auth/{provider}` | Start OAuth with an enabled `github` or `google` provider and return a 303 redirect. Accept an optional `game` query parameter. |
| `GET /api/auth/{provider}/callback` | Verify the provider response, establish an app session, and redirect to the lobby or original invite |
| `POST /api/auth/development` | Accept `username` and return the account response in the loopback development environment |
| `POST /api/logout` | End the session and return the signed-out account response |
| `GET /api/matches` | Up to 50 recent games for the signed-in player |
| `POST /api/matches` | Create a game and seat its creator as White |
| `GET /api/matches/{id}` | Match snapshot for a participant or an invited account when a seat is open |
| `POST /api/matches/{id}/join` | Claim an open Black seat and return a snapshot |
| `POST /api/matches/{id}/moves` | Accept integer `revision` and UCI `move`, then return the new snapshot |
| `POST /api/matches/{id}/draw` | Accept integer `revision` and a listed draw `reason`, then return the final snapshot |

Account responses include `username`, `providers` (an array of enabled provider names), and `development` (a boolean). OAuth callbacks for failed or canceled sign-ins redirect with `auth_error=1`.

An open game ID acts as an invite. A signed-in recipient can claim the open seat once. After it fills, only seated accounts can read the game. The active player receives `legalMoves`, `blockedMoves`, and `drawClaims`. The `blockedMoves` array contains UCI previews for moves ruled out by king safety and is for display only. These arrays are empty for the waiting player or when the match is over. The client polls every two seconds when it is visible and awaiting a join or opponent move. It can refresh on demand.

A snapshot includes FEN, turn, result, reason, check state, current piece list and per-color material counts, plus SAN and UCI history with captures. Move and draw submissions require a seated account whose turn matches the replayed position. A stale revision receives HTTP 409. An illegal move or unavailable draw claim receives HTTP 422.
