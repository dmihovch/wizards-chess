# Roadmap

The [implementation plan](../development/implementation-plan.md) assigns workstreams, dependencies, gate exit criteria, and acceptance fixtures.

## Native foundation

- Odin server, native Raylib client, shared chess rules, and a dedicated SQLite development database.
- Two separate fixture sign-ins, a match code, one account per seat, and saved untimed matches.
- Angled board, supplied GLB models with functional fallbacks, orbit, zoom, legal and blocked destinations, capture movement, promotion, and supported draw claims.

## Online foundation and migration

- Release identity integration for Google, GitHub, and Discord with a Steam adapter contract.
- Migrate existing accounts and saved games. Verify access and replay, container or service packaging, TLS, and backup restoration.
- Implement username lookup, friend requests, challenges, rematches, reconnect, resignation, draw offers, and rated timing.

## Progression and dialogue

- Add Stockfish evaluation and an engine opponent in the shared rating pool. Record Elo through a duplicate-safe result ledger.
- Add persistent piece identities, events for trust and directed allegiance, configurable objections and bargains, and per-roster Obliviate.
- Build My Pieces and match review. Expose evidence and coverage subject to owner and friend permissions.
- Stream original British dialogue and voice in Local, Cloud, and Hybrid. Support owner recordings, both open mic scopes, confirmation for spoken orders, and authorized caption and audio relay.

## Presentation and distribution

- Support inspection, optional capture close-ups, authored capture animations, flat controls, and reduced motion.
- Package and release first on Windows and Linux, with Steam as the primary distribution target. Add macOS after platform and signing checks.
