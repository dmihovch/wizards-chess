# Technical contracts

These shapes are contract proposals for [Gate 0](implementation-plan.md#gate-0-contract-review). The current routes and response fields remain documented in the [native protocol](../shared/native-protocol.md). Freeze names and fixtures together before production consumers depend on them.

## State ownership

| State | Authoritative owner | Readers |
| --- | --- | --- |
| Position, legal moves, captures, result, clocks, move order | Odin match service | Board, history, engine jobs, social match links |
| Players, human friends and challenges | Account and social storage | Match creation, lobby, player profile |
| Stable piece identities, roster settings, commander trust, peer trust, bargains, move assessments | Progression service and match reaction policy | My pieces, match-start roster binding, post-game review |
| Result eligibility, rating history, current Elo | Rating service | Lobby, challenges, profiles, result screen |
| Tactical evaluations | Engine adapter and analysis storage | Internal self-preservation facts and post-game progression |
| Line and audio delivery | Dialogue and voice services | Authorized match UI, captions, sound |
| Camera, playback, local selection | Native client | Presentation only |

The development store persists ordered UCI moves and accepted draw claims. The shared rules derive the board and outcome. Keep the existing conditional write on match revision. Extend it with an immutable committed move record written as part of the same transaction as the position or move log. Workers can see a committed event only after this transaction succeeds. A declined preview, stale submission, rejected move, or blocked destination cannot increment ply or write a capture.

## Stable identifiers and versions

- Use an opaque player ID for new social and progression records. Map existing account handles and auth identities to it without changing ownership. Keep handles as display and lookup fields.
- Use stable `rosterPieceId` across games and `matchPieceId` within a match. Bind each match piece to an owner, side, initial square, role, and versioned roster profile at setup.
- Store each seat's memory policy as `remember` or `obliviate`. Lock it before the first move. Progression jobs test that seat's policy before writing any lifetime stats or relationships. Rating settlement reads the result regardless of either memory choice.
- Use `matchId` and `revision` for commands and snapshots. A seat claim or other non-move update can advance revision. Use `ply` for half-move ordering and event replay. Position zero has ply 0.
- Capture rule-set versions at the point where they matter. Match format and disclosed timing settings belong to match creation. Analysis and progression records carry evaluator and ruleset provenance. A replay resolves immutable event facts from the match history.
- Allocate opaque `eventId` values with unique natural keys for retries, for example `(matchId, ply)` for committed moves. IDs are identifiers only. The server authorizes identity and visibility independently.

## Shared event examples

A committed move may carry the following data. A client receives the actual result and authoritative position through the snapshot or subscribed state.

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
  "capture": {"pieceId": "black_d_pawn", "square": "d5"},
  "promotion": null,
  "rookMove": null
}
```

Castling includes `rookMove` with `pieceId`, `from`, and `to`. Promotion includes the new role and keeps `moverId`. Quiet moves use a null capture. Terminal outcomes use a separate `matchFinished` event with result, reason, final revision, final ply, and fixed rating and memory policy references. Keep outcome independent of rating settlement and pending analysis.

An accepted move can reference a valid bargain or override ID previously bound to that game revision and candidate. The relationship service emits separate versioned effects for a bargain's commitment and later attributable capture, and for an override's commitment penalty and verified partial recovery. Include the cause event ID, stage, recipient ID and type, and reason. The active match can project working trust from these events. Only remembering rosters roll them into lifetime state.

| Proposed read or command | Contract notes |
| --- | --- |
| Match snapshot | Project pieces, legal and blocked previews, history, and result. Include a match roster map and the latest event cursor. |
| Ordered events after a cursor | Return stable order, a bounded page, and a cursor. On a gap or expired history, require a fresh snapshot. Existing polling can use this read. Evaluate asynchronous delivery for voice and ordered events independently of the move transport. |
| Piece reaction preview | Caller sends match ID, revision, legal UCI candidate, and request ID. Authorize by seat and turn. Return a reaction, bargain proposal, pending status, or unavailable status. Keep analysis private from live players. |
| Order locked | Server event tied to seat, candidate revision, and idempotency key. It can be shared before a legal move commits and does not advance ply. The shared announcement carries the ordered piece and destination. |
| Bargain or override | Bind a server-issued offer ID to the current position, chosen response, speaker, substitute, and any later verified fulfillment. Return a new reaction state without advancing ply. |
| Caption and speech relay | Server-issued event ID, speaker, audience, caption, sequence and explicit media type. The relay verifies the sender and every subscriber. A selected local profile may supply bounded compressed audio for a shared line. Private mic input and transcripts have an owner-only route. |
| Piece conversation and spoken order | Authorize a piece conversation on either turn. Speech input has a scoped mic session and creates a transcript. A move draft includes current revision and candidate. Screen confirmation submits through the existing move command. |
| Roster list and piece detail | Overview is readable by the owner and currently accepted friends. Verify friendship on each protected read. Keep detailed evidence private under the current policy. Only owners can change names and voices. Settings updates carry the current settings version. |
| Match review and rating receipt | A rated result and tactical review can finish independently. Each response reports its own status and provenance. |
| Friends and challenges | Use the operations in [Friends and challenges](friends-and-challenges.md). Accepting a challenge returns the same match on retry. |

## Voice fixture envelopes

| Event | Proposed fields |
| --- | --- |
| Dialogue authorization | Match and line ID, generation, speaker piece ID, owner seat, optional revision and offer ID, approved intent, audience, expiry |
| Caption segment | Line ID, generation, sequence, approved UTF-8 text, whether this is the final segment |
| Audio stream descriptor | Line ID, generation, renderer origin, audience, codec and channel count, optional recording version |
| Audio chunk | Line ID, generation, sequence, presentation time, end marker, bounded encoded payload |
| Conversation input | Match ID, supplied target, optional current revision, idempotency key, typed text or authenticated final transcript ID |

The server issues authorization before any shared line. The relay looks up the authorized audience for every publication and subscription. A client-supplied audience field has no authority. Consent and mute decisions affect playback or eligible submissions. Lane fixtures include interrupted audio, late chunks from a previous generation, and a private line sharing the same match and revision as a public line, and an announced order that ends in refusal with no committed move.

## Transactions and retries

1. **Commit a move or finish a match.** Check seat, current revision, turn, full legality, and clock if applicable. Write decisive facts and pending work together. Keep engine calls, dialogue generation, speech generation, and animation outside the transaction.
2. **Read pending work.** In the initial single-process deployment, use a bounded worker and durable rows covering job identity, state, attempt count, lease expiry, and next attempt time. A restart can pick up expired leases. Preserve stable ordering where a consumer needs it. Later transport or database changes preserve these semantics.
3. **Settle a rating or progression change.** Update the ledger and its materialized summary in the same transaction. Guard by a unique event key so retries cannot apply Elo or trust twice. Reserve provider budget before each billable attempt. A crash after an external response can repeat the call, so retain and count an uncertain attempt in the budget.
4. **Catch up the native client.** Accept newer snapshots by revision, discard stale async responses, deduplicate events by ID, and snap to the latest board after a replay gap. Match clocks and current turn follow the latest authoritative state while presentation catches up.

## Contract fixtures

Gate 0 should land fixtures in `shared/` for a quiet move, legal check evasion and blocked preview, standard capture, en passant, both castle directions, all promotion roles, a promotion capture, match end, reconnect with a gap, duplicate delivery, and same-revision conflicting commands. Include an ordinary trade, verified sacrifice, avoidable loss, and unknown assessment. Write the expected board, piece IDs, result, and permitted recipients for each fixture. Include separate cases for an off-turn conversation, a spoken move draft with confirmation, and different memory policies on the same match.
