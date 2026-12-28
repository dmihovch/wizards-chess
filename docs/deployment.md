# Deployment

The first deployment uses one Go process, one built Svelte client served on the same origin, and a single SQLite file on persistent storage. Standard games and accounts use zero paid AI services. Use the existing [Dockerfile](../Dockerfile) to build the service and [Render Blueprint](../render.yaml) to provision it.

## Hosting cost

Render’s paid entry-level service is listed at $7 per month with 512 MB RAM. A 1 GB persistent disk adds $0.25 per month, for a baseline of $7.25 per month before any bandwidth overages, domain fees, taxes, external backups, Stockfish capacity increases, or AI traffic. Render terminates HTTPS at the public endpoint. Pricing checked December 28, 2026. [Render pricing](https://render.com/pricing), [Render persistent disk behavior](https://render.com/docs/disks)

The container can also run on a small VPS behind an HTTPS reverse proxy. Use a persistent directory writable by container user 65532, bind the Go port to the proxy’s private interface, and serve the browser and API from the same host. [DigitalOcean Droplet pricing](https://www.digitalocean.com/pricing/droplets)

## Service configuration

Source checkout paths are relative to the Go process working directory, `backend/` when started with `go -C backend run ./cmd/server`.

| Variable | Source checkout default | Hosted value |
| --- | --- | --- |
| `WIZARDS_CHESS_LISTEN` | `127.0.0.1:8080` | `0.0.0.0:10000` in the container |
| `WIZARDS_CHESS_DATABASE` | Unset. Setting it selects the production database. | `/data/wizards-chess.sqlite` on a persistent disk |
| `WIZARDS_CHESS_DEV_DATABASE` | `../var/wizards-chess.sqlite` | Unset |
| `WIZARDS_CHESS_ORIGIN` | The browser origin for OAuth callbacks | The public HTTPS origin |
| `WIZARDS_CHESS_WEB` | `../frontend/dist` | `/app/web` in the container |
| `WIZARDS_CHESS_SECURE_COOKIES` | `false` for local HTTP | `true` behind HTTPS |

Use separate SQLite files for development and production. Set at most one database environment variable. The first open records the file's mode. A server configured for the other mode rejects that file. HTTPS mode requires a production database. Configure at least one OAuth provider using the [authentication setup](authentication.md) to make sign-in available.

Set the service health check to `/healthz`. Keep account and match requests on the same origin and preserve the browser’s Host header on the last proxy hop. A deployment restart should preserve a signed-in session and an unfinished match. Create a SQLite-consistent backup with the SQLite online backup API or CLI `.backup`, copy it to separate durable storage, and test opening it on a second instance. Monitor login failures and SQLite request latency before raising service size.

## PostgreSQL migration

Keep the Svelte API and Go chess package as-is. Implement the HTTP layer’s repository interface with a PostgreSQL adapter and switch SCS to its PostgreSQL store. Use versioned migrations and retain account names, provider and subject mappings, match IDs, revisions, move lists, draw claims, and creation times. Keep the conditional update on match revision and the conditional claim on the open Black seat.

During a planned cutover, stop writes and export from a consistent SQLite backup. Import accounts and matches, compare row counts, and replay a sample of active and finished games. Invalidate old sessions at cutover and require players to sign in again. Run the match concurrency and account integration checks against PostgreSQL before moving traffic.
