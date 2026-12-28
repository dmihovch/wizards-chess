# HTTP API

| Request | Response |
| --- | --- |
| `GET /api/account` | Current username or an empty username for a signed-out visitor |
| `POST /api/register`, `POST /api/login` | Accept `username` and `password`, establish a session, and return the username |
| `POST /api/logout` | End the session |
| `GET /api/matches` | Up to 50 recent games for the signed-in player |
| `POST /api/matches` | Create a game and seat its creator as White |
| `GET /api/matches/{id}` | Match snapshot for a participant or an invited account when a seat is open |
| `POST /api/matches/{id}/join` | Claim an open Black seat and return a snapshot |
| `POST /api/matches/{id}/moves` | Accept integer `revision` and UCI `move`, then return the new snapshot |
| `POST /api/matches/{id}/draw` | Accept integer `revision` and a listed draw `reason`, then return the final snapshot |

An open game ID acts as an invite. A signed-in recipient can claim the open seat once. After it fills, only seated accounts can read the game. The active player receives the legal moves and available claims. The client polls every two seconds when it is visible and awaiting a join or opponent move. It can refresh on demand.

A snapshot includes FEN, turn, result, reason, check state, current piece list and per-color material counts, plus SAN and UCI history with captures. Move and draw submissions require a seated account whose turn matches the replayed position. A stale revision receives HTTP 409. An illegal move or unavailable draw claim receives HTTP 422.
