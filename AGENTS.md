# Repository instructions

## Product boundaries

- Build a native Odin and Raylib desktop chess game for one human against a selectable engine difficulty. Target Windows and Linux first, then macOS.
- Route both sides' committed moves through the local match authority and `shared/chess`. Preserve standard legality, outcomes, and geometric previews for moves blocked by king safety.
- Keep the human's personal rating, lifetime piece trust, directed allegiance, and match mood distinct. Record progression evidence and apply the human's Obliviate choice independently of results and rating.
- Give the opposing side audible orders and reactions using match-scoped context. Let its commander insist or choose another legal move after refusal. The first playtest uses random selection. Keep spoken lines and audio playback outside move authority.
- Use replaceable adapters for engine search, tactical assessment, dialogue, synthesis, and transcription. Use provided art and recordings or temporary primitives. Use original in-game characters, lines, and capture sequences.

## Engineering

- Read the relevant specification in the [project guide](README.md#project-guide). Follow the coding-standards skill when available. Update public contracts and related specs together.
- Keep Raylib and native input in `client/`. Keep reusable chess rules and match contracts in `shared/`. The desktop app owns the move log and current position. Keep save, export, and import in the local profile boundary.
- Give procedure parameters and return values explicit types. Document invariants. Keep optional provider credentials separate from saves and apply time, input, output, and concurrency bounds to providers.
- Keep local saves behind repository operations. Version save data. Validate revision, turn, and legality for both human and engine commands. Preserve existing data files and reproducible historical fixtures.
- Run the [Odin checks](README.md#checks) for native changes. Add targeted regression tests when chess rules, persistence, or revision behavior changes.
