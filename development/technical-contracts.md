# Technical contracts

The app uses one desktop process and a local engine worker. The [Gate 0 contracts](gate-0.md) provide reusable Odin types and fixtures. The [v4 archive](../docs/data-migration.md) stores the implemented game state.

## State ownership

| State | Owner |
| --- | --- |
| Position, turn, legal moves, capture, clocks and final result | Local match authority |
| Candidate move | Engine worker, bound to match revision and locked difficulty |
| Opponent order, refusal and resolution | Local opponent turn policy |
| Stable human profile and piece IDs, match IDs and historical records | Local save repository |
| Commander trust, peer allegiance, piece statistics and assessment evidence | Human roster progression |
| Personal rating, anchor and receipt | Local result settlement |
| Dialogue, caption and audio stream state | Dialogue and playback adapters |
| Camera controls, selection, animation and presentation | Raylib client |

A move commit records the new revision, UCI move, resulting position facts, and any capture, castling or promotion event. Both sides go through the same authority. A terminal result is an independent fact of the final position. Engine search and synthesis operate outside the commit.

In the desktop authority, a revision consists of the active match generation, committed ply and draw-claim state. Starting or restoring a match changes the generation. Engine replies and move commands carry their expected revision. An engine command also requires the recorded order's chosen move. Rendered captions derive from the saved order and the committed board history.

## Match and save records

- A match has an opaque ID, human color, starting position, ordered UCI moves, revision, ply, rules version, difficulty preset and version, engine build, calibrated rating anchor, and human roster memory policy.
- Bind human roster piece IDs to match piece IDs before the first move. Opponent pieces use match IDs and character context with the same capture and promotion rules.
- Revision identifies authoritative state. Ply counts committed half-moves. Dialogue, pending orders, and rejected moves do not increase ply.
- Store the match's pending opponent order and any recorded refusal resolution at the appropriate revision. Resume an incomplete turn from persisted events without choosing a different random outcome. Exclude raw microphone input and provider credentials from save files.
- Keep save versions separate from opponent, rating, and progression policy versions. Persist results and any related settlement references transactionally. Deduplicate rating and trust writes by match and event identities.

The desktop archive identifies a match by the local profile ID and its append-only match ordinal. The terminal transaction publishes the authoritative chess outcome and rating receipt in the same archive write. A pending tactical proof runs on a separate bounded worker and updates the existing result. Rating receipts are validated in match order. Lifetime statistics are projected from remembered results once per match. Chess facts link to their recorded ply, and the tactical receipt includes the verified alternative when one is required.

New matches freeze their social policy, commander trust, and directed peer scores. A confirmed bargain or override is bound to the live revision and saved with its committed move. Replay checks the offer, legal candidate and substitute against the prior board, then derives the separate trust and allegiance rows. Profile projection reads only remembered results. Draft speech, raw microphone input, and private conversation text stay outside the archive.

## Shared event examples

A committed move carries the actual source, destination, and optional capture and rook displacement. A move that promotes retains the same match piece ID. The example uses the established Gate 0 field shape.

```json
{
  "type": "moveCommitted",
  "version": 1,
  "eventId": "move_19",
  "matchId": "match_1",
  "revision": 21,
  "ply": 19,
  "uci": "e5d6",
  "san": "exd6",
  "side": "w",
  "moverId": "white_e_pawn",
  "from": "e5",
  "to": "d6",
  "capture": { "pieceId": "black_d_pawn", "square": "d5" },
  "promotion": null,
  "rookMove": null,
  "decision": null
}
```

A result references the final revision and ply, human seat, adjudicated outcome and reason, difficulty and rating policy, and memory choice. It can be displayed before assessment or settlement finishes.

## Turn and dialogue commands

| Event or command | Contract |
| --- | --- |
| Opponent search | Send a read-only position, revision, ordered history and difficulty profile. The reply supplies a candidate move. Validate it before use. |
| Opponent order | Record order ID, piece, proposed legal destination, revision and trigger. Deliver the audible beat independently of the move. |
| Opponent response | Use the linked order ID, speaker, intent and reaction event ID. The opponent context contains only match facts needed for the audible exchange. |
| Refusal resolution | Record the original order and either insistence or a legal replacement, using the first playtest's seeded random policy. The chosen move still goes through normal validation. |
| Voice display | Ordered caption and optional audio tagged by speaker, origin, generation and sequence. Cancel stale move-bound streams on revision change. |
| Human conversation | Authorize a friendly target on either turn. Submit a move only through the normal move command after on-screen confirmation. |
| My Pieces and result review | Read the local profile's roster and evidence. Edit names and voices only. Keep rating receipts and pending assessment visible separately. |

## Acceptance fixtures

Use shared chess fixtures for quiet moves, check and blocked previews, castling, en passant, promotions, capture and terminal results. Add a scripted engine with a stale response, an illegal reply, and a canceled search. Cover normal orders, a plea, insistence, a replacement order, no legal alternative, and resume after a refusal. Verify the same commit history with speech on, mute, skip, and speech provider failure. Cover rating idempotency and the difference between remembered and Obliviate roster writes.
