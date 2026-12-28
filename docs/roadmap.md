# Roadmap

## First repository pass

- GitHub and Google sign-in, local test accounts, and persistent app sessions in SQLite.
- Friend invitations, one White seat and one Black seat, and an untimed saved match between browsers.
- Legal move selection, material, capture history, promotions, results, and supported draw claims.
- Original text and glyph placeholders for the functional board.
- A single-service Docker build and a low-cost hosting configuration.

## Public beta

- Confirm deployment and persistent-volume behavior over HTTPS. Test sign-up, sign-in, and game continuation after a restart using two accounts.
- Add account administration, verified provider linking, edge rate limits, invitation management, and database backup and recovery.
- Add game resignation, draw offers, complete draw adjudication, and a clear path to rematch. Verify concurrency and reconnection.
- Decide the first rated modes and clock settings. Verify legal move generation and adjudication against the agreed rules before enabling ratings.

## Assisted play and personalities

- Integrate a bounded Stockfish worker for an engine opponent, assisted previews, and post-game assessments. Verify turn and assistance policies for each mode.
- Add persistent piece identity, authored profiles, and a deterministic intent selector with captions. Confirm that a pawn keeps its identity at promotion and that engine or provider failures leave chess playable.
- Version and persist trust evidence. Verify that a sound sacrifice can raise trust in a lost game, captured pieces return on the next game’s roster, and replaying a result cannot apply progression twice.
- Add Elo for a defined human rating pool. Verify that match results update each player once and that assistance settings remain fixed for a rated match.

## Voice and presentation

- Add owner-recorded pack playback with consistent captions, volume, mute, and retry behavior. Add a speech adapter and benchmark it against a recorded or caption-only fallback.
- Add asset-driven 2.5D presentation after the project owner supplies assets and direction. Verify ordinary captures, en passant, castling, and promotion with and without animations.
- Add holding and interrupt policies for dialogue and capture presentation. Preserve keyboard play, touch input, and reduced-motion operation.
