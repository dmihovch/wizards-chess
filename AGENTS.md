# Repository instructions

## Product boundaries

- Use Odin for the native desktop client, authoritative online server, and shared game code. Use Raylib for desktop rendering. Target Windows and Linux first, then macOS.
- Preserve standard chess legality and results. Every committed move passes through the shared rules in `shared/chess` on the server. Geometric previews remain available for pieces whose candidate moves would expose the king.
- Keep Elo, lifetime piece trust, directed allegiance, and match mood distinct. Write traceable progression events. Apply per-seat Obliviate to lifetime progression and retain the result and Elo.
- Keep Stockfish, dialogue, synthesis, transcription, and animation outside the move commit path. Use replaceable adapters and application-owned types.
- Keep the project owner's art and audio workflows. Use provided assets or temporary primitives. Use original in-game characters, dialogue, and capture sequences.

## Engineering

- Read the relevant specification from the [project guide](README.md#project-guide). Follow the coding-standards skill when available. Update public contracts and related specs together.
- Keep Raylib and native input in `client/`, authority and database operations in `server/`, and shared chess rules and protocol types in `shared/`.
- Give procedure parameters and return values explicit types. Document invariants. Keep credentials server-side and apply time, input, output, and concurrency bounds to external services.
- Keep data behind repository operations. Preserve conditional seat claims and revision checks. Introduce migration versions before altering schema used by released data.
- Keep fixture authentication loopback-only with a dedicated development database. Production and historical data require their own paths and schema checks. Preserve historical accounts and matches through the [migration runbook](docs/data-migration.md).
- Run the [Odin checks](README.md#checks) for native changes. Add targeted regression tests when chess rules, persistence, or revision behavior changes.
