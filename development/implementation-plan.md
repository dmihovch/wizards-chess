# Implementation plan

The release target is one native desktop app for a human playing a local chess engine. The [Gate 0 report](gate-0.md) records the two-seat prototype and tested contracts. Reuse its shared chess rules, Raylib board, move and result fixtures, stable piece identifiers, and local audio abstractions. The app starts one-window matches with a built-in engine, local saves, and archive transfer.

```mermaid
flowchart LR
  G0["Gate 0 · Shared contracts"] --> G1["Gate 1 · Play against the engine"]
  G1 --> G2["Gate 2 · Save, rate, and review"]
  G2 --> G3["Gate 3 · Living roster playtest"]
  G3 --> G4["Gate 4 · Desktop release"]
```

## Gate 1. Play against the engine

Workstreams can run in isolated worktrees. The integration lead owns revision, event, engine profile, and save contracts. Test the existing built-in engine and integrate scripted opponent captions before closing the gate. Use UCI as an adapter option when comparing engines.

| Lane | Owns | Gate 1 handoff |
| --- | --- | --- |
| Local match authority | In-process match commands, shared rules, result and commit events | One human seat and one engine seat. Validate both through the same revision and legal-move path. Keep blocked preview markers and committed capture and promotion events. |
| Engine and difficulty | Opponent port, bounded worker, difficulty presets and stale reply checks | At least two selectable strengths. Reuse the current position and committed move history. Retry or pause when the engine is unavailable without recording a result. |
| Opponent reactions | Public order and response rules, authored dialogue, random resolution | Hear an order, assent, plea or refusal, and relevant responses from other pieces. A seeded fixture demonstrates insistence and a random alternative legal move. The app animates only the resulting commit. |
| Desktop flow | New game, difficulty, engine turn states, board and caption controls | The local Play screen starts a human-versus-engine match and shows both sides' actions in one window. |
| Persistence and progression fixtures | Local save format, roster binding, adjudication and settlement inputs | Reuse Gate 0 fixtures for replay, revision checks, piece identity and Obliviate. Publish profile, match and engine preset version fields for Gate 2. |

**Exit criteria.** The app can start and finish a game against the engine at a selectable difficulty in one app window with a bounded engine worker. The human can hear or read opponent reactions with fixture dialogue. Two scripted refusals exercise both outcomes. Turning off audio preserves the same legal moves and commits. Automated fixtures run without engine downloads or online providers.

The desktop build has authored captions and **Skip dialogue**. Offline checks cover full games at Easy and Hard, both refusal outcomes, stale and illegal replies, and equivalent commits after restarting, skipping, or hiding the captions. A Linux window test reopened a saved refusal and committed the recorded replacement. The Windows amd64 target check passed. Speech playback and a native Windows run remain to be verified.

## Gate 2. Save, rate, and review

- Save the current board, UCI log, player color, difficulty and policy versions, rating anchor, and any resolved opponent order awaiting commit. Restore the same state after closing and restarting.
- Establish a local human profile and persistent roster with stable pieces across both colors. Add **My Pieces** with trust, captures, times captured, good moves, blunders, and evidence links.
- Settle an eligible personal rating once against the calibrated level. Store results, rating receipts, and match review under the local profile. Test one completed game that updates lifetime piece progress and one Obliviate game that updates the result and rating alone.
- Verify that saved matches reopen across upgrades and that interrupted settlement adds neither a duplicate result nor duplicate roster evidence.
- Preserve previous development data. Keep historical replay import optional and independent of the new match and progression flow. Use portable profile archives for transfer between devices.

**Exit criteria.** The player can close the app mid-game, reopen the same game, complete it, and inspect the result, rating and roster. Resume during an opponent refusal sequence preserves the recorded decision and correct board revision.

Archive version 3 stores rated match setup, results, and tactical evidence. My Pieces projects lifetime statistics and opens the replay at the related move. Match review shows the outcome, memory choice, and rating receipt. Offline fixtures cover both memory choices, a failed terminal save, a pending assessment reopened and retried, and a version 2 refusal reopened through a version 3 archive. The Linux window checks cover save resume and rendering both new views. The Windows amd64 target check passed. The provisional rating anchors use a 48-game self-play sample for relative spacing.

## Gate 3. Living roster playtest

| Slice | Playtest evidence |
| --- | --- |
| Human roster | Human pieces develop different concerns and loyalties. A committed bargain and an attributable capture update trust in separate steps. An override lowers trust and good evidence can recover part of it. |
| Opponent dialogue | Opposing pieces remain recognizable within a match. Orders, assent, pleas, refusal, insistence and replacements sound like an opposing army. Keep exchanges bounded around actual board events. |
| Voice and input | Compare Local, Cloud and Hybrid inference with British voices, recordings, captions, both mic scopes and on-screen confirmation for spoken moves. Verify a cloud outage leaves local chess usable. |
| Difficulty and rating | Calibrate the engine and random refusal policy together. Verify stable difficulty after restart and rating changes against the recorded anchor. Decide the controls for any timed play. |
| Camera and assets | Verify orbit, zoom, inspection, optional capture close-ups, flat controls, reduced motion, and correct special-move presentation on both launch platforms. |

**Exit criteria.** The owner approves a playtest profile for human trust, opponent reaction frequency, the starter difficulty set, and voice delivery. Repeat the same recorded events with captions, mute, recordings, local voices, and a provider outage.

The desktop playtest includes revocable human orders and bargains, separate social evidence in Match review, British offline synthesis, bundled recorded cues, speech and capture-sound controls, and spoken order drafts with explicit board confirmation. Local microphone capture uses the optional Linux recognizer. Local, Cloud, and Hybrid expose stage routing and authored caption fallback. The [playtest guide](gate-3-playtest.docx) covers the owner review. Live hosted providers, microphone device testing, the target hardware comparison, and a native Windows run remain open.

## Gate 4. Desktop release

- Build and launch on Windows and Linux. Verify engine discovery, platform packaging, model and save paths, and any engine distribution obligations. Steam is the primary distribution target. macOS follows after platform validation.
- Run a full match and reopen a local save without account credentials or an active connection. Check upgrades and recovery from a failed save or engine search.
- Verify any optional cloud voice or transcription service has an explicit setup path, bounded calls, and a local fallback.
- Validate authored assets and recording rights, microphone behavior, accessibility controls, and undisturbed chess when presentation is skipped.

## Integration checks

- Run Odin builds and fixtures on the merged branch. Distinguish Windows target checks from Windows runtime tests.
- Verify legality, terminal outcomes, special moves, migration and save compatibility, and rejection of stale engine replies before adding features that depend on them.
- Use scripted fixture engines and captions for assertions about exact move history. Use real engine playtests to measure effective strength and playing experience.
