# Architecture

## Runtime packages

| Location | Responsibility |
| --- | --- |
| `client/` | Raylib window, camera, picking, presentation, temporary UI state, and libcurl requests off the render thread |
| `server/` | Loopback development listener, test sessions, command authorization, turn and revision checks, match repository |
| `server/sqlite/` | Narrow bindings for the SQLite C API |
| `shared/chess/` | Position representation, pseudo-legal previews, legal moves, receipts, and result calculation |
| `shared/protocol/` | Bounded development command and response types |

The server accepts a command from one seat, reconstructs the authoritative position from its ordered UCI move log, validates chess and revision, and conditionally commits an updated log or draw. The client retains the current projection for immediate input and presentation. It replays confirmed history and begins motion after receiving the commit. The two clients run independently. The development listener binds to loopback and serves a JSON protocol for the native app. [Implemented command format](../shared/native-protocol.md)

## Production separation

Keep the authoritative server headless. Put release transport, authentication, match, rating, progression, social, and provider work behind their respective boundaries. Use a transaction for the position update and durable event. A worker can read that event after commit. Analysis, speech and animations may arrive independently. Store stable player and piece IDs and version the payload and policy used by each result. [Technical contracts](../development/technical-contracts.md)

Start with a single Linux server and a persistent SQLite volume. Isolate repository operations so a PostgreSQL adapter can preserve transaction, compare-and-set, and job semantics. Use serialized writes at the development boundary. Load-test production concurrency before deployment.

The desktop runs the selected local inference adapters. Cloud calls and private engine analysis use server-owned configuration. The server authorizes access to a conversation, caption, or encoded audio event. The [AI specification](../development/ai-and-voice.md) defines Local, Cloud and Hybrid behavior and trust boundaries.

Native application identity maps a verified provider subject to a stable game account. Steam authentication can use the same linking interface. [Authentication](authentication.md), [Data migration](data-migration.md)
