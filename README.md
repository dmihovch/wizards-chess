# Wizards Chess

Wizards Chess is a web game about playing standard chess with a set of living pieces. Pieces will argue for moves, volunteer for sacrifices, react to captures, and build trust in a player across games. The presentation will use a 2.5D board with developer-authored assets.

## Repository layout

| Directory | Contents |
| --- | --- |
| [frontend/](frontend/) | Svelte and TypeScript app, Vite config, and npm lockfile |
| [backend/](backend/) | Go module, server, chess rules, and persistence |
| [shared/](shared/) | HTTP contract used by both applications |
| [docs/](docs/) | Game design, architecture, and deployment |

## Run locally

Requires Go 1.26 or newer, Node.js 22.12+ (22.x) or 24+, and npm.

From the repository root, start the Go API.

```sh
go -C backend run ./cmd/server
```

In another terminal, install and start the Svelte client.

```sh
npm --prefix frontend ci
npm --prefix frontend run dev
```

Open <http://127.0.0.1:5173> and create an account. Choose **Create game**, then open the invite link in a private window or another browser and create a second account to join as Black. Select a piece and a highlighted destination on your turn.

SQLite stores accounts, sessions, and games in `var/wizards-chess.sqlite` by default. The board exposes legal moves, promotion choices, algebraic move history, captured pieces, remaining material, and result detection. See [Chess rules and analysis](docs/chess-rules.md) for adjudication coverage.

Go can also serve the production Svelte build on the same address as the API. Run `npm --prefix frontend run build` and open <http://127.0.0.1:8080>. The [deployment guide](docs/deployment.md) covers the Docker service, estimated hosting cost, and the PostgreSQL migration path.

## Checks

```sh
go -C backend test ./...
go -C backend vet ./...
npm --prefix frontend run check
npm --prefix frontend run build
```

## Project guide

| Document | Contents |
| --- | --- |
| [AGENTS.md](AGENTS.md) | Engineering instructions for this repository |
| [Book research](docs/book-research.md) | First-book evidence and how it informs game mechanics |
| [Game design](docs/game-design.md) | Player experience, personalities, trust, Elo, and 2.5D behavior |
| [Architecture](docs/architecture.md) | Package boundaries, state ownership, and persistence |
| [HTTP API](shared/http-api.md) | Requests, authentication, and match snapshots |
| [Chess rules and analysis](docs/chess-rules.md) | Rules baseline, move analysis, and fairness |
| [Dialogue and voice](docs/dialogue-and-voice.md) | Provider options, recording and mixing workflow, and fallbacks |
| [Deployment](docs/deployment.md) | Docker, affordable hosting, and migration to PostgreSQL |
| [Roadmap](docs/roadmap.md) | Implementation order and acceptance criteria |

The repository uses the [GNU Affero General Public License v3](LICENSE).
