# Gate 0 match contract

This contract records the Gate 0 prototype. The [active single-player contract](technical-contracts.md) defines local matches and opponent orders.

[Odin match contract](../shared/match_contract/contract.odin) defines version 1 authority types. The [historical development protocol](../shared/native-protocol.md) carried the Gate 0 match commands. The single-player app commits against local chess state.

## Authority and identifiers

| Type | Scope and source |
| --- | --- |
| Player ID | Stable opaque string assigned by account storage. Display handles and provider subjects have their own fields. |
| Match ID | Stable opaque string assigned at match creation. |
| Roster piece ID | Stable opaque string normally assigned once per owner and original role and file. Ownership and identity survive color changes. |
| Match piece ID | Opaque string scoped to a match and bound at setup to one roster piece, starting square, side, and profile version. Promotion changes its active role. Capture ends its board participation. |
| Event ID | Opaque string assigned by the server. A committed move also has a unique natural key of match ID and ply. |
| Offer ID | Opaque string scoped to a match. The server binds it to one candidate revision and the agreed legal move. |

Compare identifiers exactly. The seat map is keyed by color and holds each player's ID, participant kind, and memory choice. A completed setup freezes both seat choices before the first move. A seat with Obliviate stays eligible for the same Elo result and receives match-local consequences. The progression worker only writes lifetime changes for a seat that chose Remember.

A position starts at ply 0. Each committed half-move increments ply once. A seat claim, accepted draw, or another authoritative update can advance revision without advancing ply. A terminal move and its result can share the final revision and ply. Separate event IDs distinguish those two facts. A refused move, expired offer, or losing concurrent submission cannot advance ply.

## Event mapping

The Odin types in this package are in-memory forms for version 1. The wire events use flat camelCase fields. The [technical contract JSON example](technical-contracts.md#shared-event-examples) illustrates the move event shape.

| Odin value | Version 1 wire representation |
| --- | --- |
| Event tag and header | A string `type` of `moveCommitted` or `matchFinished`, integer `version` of 1, and top-level `eventId`, `matchId`, `revision`, and `ply`. Identifiers are JSON strings. Revision and ply are unsigned integers. |
| Move | `uci` is canonical lowercase UCI with four characters, or five when it ends with promotion `q`, `r`, `b`, or `n`. `from` and `to` encode square names in the range `a1` to `h8`. `side` is `w` or `b`. `moverId` is the original match piece ID. |
| Capture, castle, or promotion | `capture` carries `pieceId` and the actual victim `square`. `rookMove` carries `pieceId`, `from`, and `to`. `promotion` uses `queen`, `rook`, `bishop`, or `knight`. Each inapplicable field is null. `san` is a string or null. |
| Committed decision | `decision` carries `offerId`, `kind` of `bargain` or `override`, `candidateRevision`, `speakerId`, and `substituteId`. `substituteId` is null for an override. An ordinary move has null `decision`. |
| Result | `result` is `white_win`, `black_win`, `draw`, or `no_result`. `reason` is a lower snake case name from `Finish_Reason`, such as `checkmate`, `threefold_repetition`, or `canceled`. `rulesVersion` records the frozen rules version. |
| Finalized setup | `seats` contains `w` and `b` entries with `playerId`, `participant` of `human` or `engine`, and `memory` of `remember` or `obliviate`. An unselected memory policy is pregame state. The `rating` object carries `poolId`, `version`, and `finalizationOrder` for an eligible result. An ineligible result has null `rating`. |
| Clock | `timeControl` is null for untimed play or carries integer `initialMs` and `incrementMs`. An optional `clock` in a snapshot carries `remainingMs` keyed by seat, a `running` color or null, and `serverSampleUnixMs`. |

The [move fixtures](../shared/match_contract/move_fixtures_test.odin) replay legal inputs through `shared/chess`. Each fixture derives capture and rook facts from the chess receipt and board transition. The board adapter and authoritative event writer consume those facts after a committed move.

Move-feed cursors ignore repeats and stale revisions. A jump in ply requires a fresh snapshot. A jump in revision with the next ply can reflect earlier non-move state. Clients using the move-only feed read clocks, result status, and roster bindings from the latest authoritative snapshot.

## Settlement dependencies

- **Elo and engine opponent.** Consume the authoritative final result, two player IDs, frozen rule and rating versions, and the pool's positive finalization order. The receipt key is pool ID and match ID. The worker applies both players' changes atomically under that key. Ratings and K factors come from the rating lane. The fixture validates result and reason compatibility and accepts human and engine seats in the same pool. Match adjudication remains a server responsibility.
- **Trust and allegiance.** Bargain commitment, later substitute capture, override commitment, and override recovery each have their own causal effect key. A commander recipient is a player and roster piece. A peer recipient is an ordered pair of roster pieces. Lifetime settlement checks the seat memory before applying effects.
- **Assessments.** An assessment references the committed move, moving piece, optional affected piece, evaluator version, profile version, and confidence. An unassessed captured piece has a factual capture record and unknown tactical classification. The trade, sacrifice, and avoidable-loss cases provide fixture labels for downstream deterministic test data.
- **Board, voice, and player UX.** The display uses current match piece IDs and keeps the roster IDs for historical stats. A spoken draft, objection, bargain, or locked order is separate from committed chess. Gate 1 must connect preview invalidation and playback to the latest authority revision.

[Settlement fixtures](../shared/match_contract/settlement_fixtures_test.odin) cover duplicate and stale delivery, a replay gap, stable roster identity across colors, per-seat Obliviate, terminal rating, and causal evidence keys.

The clock variants offered in release, historical progression backfill, the trial's bargain attribution window and weights, and engine rating calibration remain open under [D7, D9, D12–D15](decisions.md#open-choices).
