# Native development protocol

This historical protocol applies to the retired two-seat development fixture in Git revision `a082e4f`. The current app uses [local saves](../docs/data-migration.md).

The Odin client uses JSON over loopback HTTP. The server binds to `127.0.0.1`. `GET /healthz` returns readiness, and `POST /v1/command` accepts one command with a content length. The shared limits are 8 KiB per command and 256 KiB per response. The transport is for the desktop client and fixture testing.

| Action | Required fields | Result |
| --- | --- | --- |
| `fixture_sign_in` | `username` | Test account session |
| `create` | `session` | New match and white seat |
| `join` | `session`, `match_id` | Existing seat or conditional claim of the open black seat |
| `get` | `session`, `match_id` | Current match for an authorized seat |
| `move` | `session`, `match_id`, `revision`, `move` | Committed UCI move or an error |
| `draw` | `session`, `match_id`, `revision`, `draw` | Accepted claim or an error. Reasons are `threefold` and `fifty_move`. |

A response carries `error`, `session`, and `match`. A match includes its `id`, `white`, `black`, `revision`, ordered `moves`, and committed `draw`. An empty black username represents an open seat. A stale write returns a conflict message and the latest authorized state. The client polls for other-seat updates and reuses a known code to reopen a saved match. Its local history is derived from the server's confirmed log.

The [technical contracts](../development/technical-contracts.md) define the future release projection, stable event identities, durable jobs, and audience-scoped voice messages.
