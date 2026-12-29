# Gate 0 voice contract

This contract records the Gate 0 two-client voice fixtures. The [single-player voice plan](ai-and-voice.md#authority-and-audible-scope) defines which opposing events the human player hears.

The version 1 Odin contract and offline fixtures live in [shared/voice_contract](../shared/voice_contract/). This report records fixture behavior from Git revision `a082e4f`. Provider connections, publication, microphone capture, playback, and recording distribution require later gates.

## Ownership and adapters

| Contract | Owner and consumers |
| --- | --- |
| Line authorization | The server resolves the player seat and piece binding, chooses intent and audience, and issues a line ID, stream generation, and expiry. A formal bargain carries its offer ID. |
| Provider adapter | Dialogue, synthesis, recognition, and analysis implementations provide capabilities and lifecycle procedures. Each provider owns its operation handles. Its caller cancels obsolete requests, closes each operation, and releases the provider handle at shutdown. |
| Caption and audio | The server authorizes each subscription from the line record. A local audio descriptor is eligible for peer relay when the line permits local audio, the sender owns the line, and the descriptor matches the authorized stream and audience. |
| Conversation and draft | The server resolves a request to an authenticated match seat and a friendly piece. The app separately confirms a revision-bound spoken move draft through the existing move command. |
| Recording profile | The owner selects approved profile and pack versions. A cue identifies an approved caption and one or more clips with trim, gain, gap, and crossfade settings. |

The voice boundary treats match, player, match-piece, offer, and line IDs as case-sensitive opaque strings. Match-specific numeric revisions use `u64`. Native integration maps the match authority's typed IDs to these values. A stream key binds match ID, line ID, and generation. Sequence starts at zero for each track, and the caption track and audio track have separate cursors. Per-track byte and frame limits are configuration inputs. The fixture values exercise bounds. Runtime rate limits, codec decoding, and relay consent remain release work.

## Delivery and confirmation fixtures

- Private conversations reach only the owning seat. Formal objections and bargains reach either assigned seat for their live revision. An arbitrary caller and a mismatched audience get no delivery.
- A lock-in announcement identifies the ordered piece and destination. A formal objection can refer to the same order through `related_order_id`. Both are presentation events. A refusal leaves the authoritative board and ply at their prior values until an independent move command commits.
- A peer audio frame requires permission for its line and an authorized Opus descriptor. Its sequence, generation, payload length, and cumulative size must fit the receiving cursor. A frame rejected for an incorrect order, oversize, cancellation, or retired generation preserves the cursor. A final accepted frame closes the track.
- An authenticated seat can talk to its friendly piece during the other seat's turn. A partial transcript cannot submit input or create a move draft. A final transcript must match the active microphone session and generation.
- Draft creation checks the current revision, turn, active game, and shared chess legality. Confirmation checks the caller's ownership and the displayed draft ID, revision, source, destination, and promotion. It yields permission to submit the normal move command. Match authority still checks that command against the latest revision and position.
- The recording fixture declares an `en-GB` voice profile and pack version with a one-clip salute and a two-clip warning. Both cues use the same speech request source shape.

Run the fixture suite from the repository root.

```sh
odin test shared/voice_contract -warnings-as-errors
```

The suite exercises fixture contracts without provider credentials or a microphone. Vendor selection and spending limits remain under D10. D16 covers capture devices, consent flow, and transcript retention. [Open product choices](decisions.md#open-choices)
