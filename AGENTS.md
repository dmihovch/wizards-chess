# Repository instructions

## Product boundaries

- Use Go for authoritative chess state and Svelte with strict TypeScript for the browser.
- Preserve standard chess legality and results in every game mode. Dialogue, trust, and animation may respond to chess events. Every committed move passes through the Go rules package.
- Keep Elo, persistent piece trust, and per-game mood as distinct state. Make trust and personality changes traceable to game events.
- Keep chess, dialogue generation, voice playback, and presentation independently usable. Stockfish, dialogue services, and voice services run outside the move commit path.
- The project owner creates and directs the art. Use functional board markup or owner-provided assets and defer visual design and generated artwork.
- Use original in-game characters, dialogue, and capture sequences. Keep book references in the design and research documents.

## Code changes

- Read the relevant specification from [the project guide](README.md#project-guide) before changing a system.
- Follow the coding-standards skill when available. Prioritize correctness, safety, efficiency, and minimality.
- Reuse the chess rules dependency for legal moves and position transitions. Add package boundaries when a feature introduces a distinct responsibility.
- Keep Go code formatted with `gofmt`. Use explicit TypeScript function parameters and return types and keep strict checking enabled.
- Keep handlers responsible for HTTP validation and response mapping. Keep game rules in `backend/internal/game` and browser interaction in `frontend/src`. Keep cross-stack contracts in `shared/`.
- Keep account and match persistence behind the repository interface. Preserve conditional seat claims and revision checks when changing database adapters.
- Keep provider credentials server-side. Use context deadlines and limit the input, output, and concurrency of external requests.
- Write comments for invariants and non-obvious constraints. Update the relevant specification when a change affects a public contract or product rule.
- Run `go -C backend test ./...`, `go -C backend vet ./...`, `npm --prefix frontend run check`, and `npm --prefix frontend run build` after cross-stack changes. Add targeted tests for chess or state-transition regressions when existing coverage misses them.
