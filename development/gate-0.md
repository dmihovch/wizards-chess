# Gate 0 contract review

This report records the two-client prototype accepted before the single-player pivot. Consult the [active plan](implementation-plan.md) for the new Gate 1 dependencies.

The checks below apply to the Gate 0 revision `a082e4f`. That prototype used the [historical loopback protocol](../shared/native-protocol.md). The current desktop runtime and save format are described in the [active plan](implementation-plan.md).

## Integrated contracts

| Contract | Workstream branch | Executable fixtures |
| --- | --- | --- |
| [Match, roster and settlement v1](gate-0-match.md) | `gate0/match-contract` | Committed facts, replay gaps and duplicates, piece identity across colors, mixed memory policies, and rating and progression evidence. |
| [Identity and migration v1](gate-0-identity.md) | `gate0/identity-contract` | Callback and account binding, environment isolation, migration collision detection, and replay of historical matches and draw claims. |
| [AI and voice v1](gate-0-voice.md) | `gate0/voice-contract` | Audience authorization, stream limits and cancellation, off-turn talk, spoken confirmation, refusal after a public order, and recording cues. |

## Gate 1 dependencies

| Lane | Input and owner |
| --- | --- |
| Match authority | Match contract v1. Match authority owns commits, revision, ply, terminal result, initial seat bindings, and clock references. |
| Accounts, persistence and transport | Identity contract v1 and historical proof mapping. Accounts owns authenticated player IDs. Match storage retains seat ownership and move order. |
| Elo and engine opponent | Match result and stable player IDs. The rating lane owns result settlement, pool state and calibration. |
| Trust and allegiance | Committed board facts, seat memory policy, piece binding, and the referenced order or offer. Progression owns evidence and lifetime writes. |
| Friends and challenges | Stable player IDs and fixed match settings. Friendship and challenge status belong to social storage. Match authority owns the resulting match. |
| AI and voice | Voice contract v1 and current match context. The server authorizes the audience, speaker and intent. Adapters supply drafts and media payloads. |
| Board and assets | Committed event IDs, UCI history, piece IDs, capture square and rook relocation. Raylib owns local camera, interaction and playback. |
| Player UX | Player, roster, result and speech projections. My Pieces uses stable roster identities and the owner or accepted-friend access policy. |

Wire identifiers are opaque strings. Match-side identifiers carry ownership and relationship facts through the corresponding contract. The server verifies authority and visibility independently of these values.

## Baseline evidence

The merged code passed 32 offline tests and the native transport fixture from a clean checkout. The Linux client and server builds passed. Windows amd64 target checks passed for the client, server, and contract packages.

| Check | Coverage |
| --- | --- |
| Shared chess rules | Perft through depth three. In a nonterminal check, a blocked move stays available for preview and is rejected on submission. A legal check evasion succeeds. Tests also cover special moves, terminal outcomes and repetition. |
| Match authority and SQLite | Different test sessions claim separate seats. Stale, illegal and wrong-turn writes are rejected. Reopening an on-disk database preserves seats and UCI history, then a fresh session for the same player continues the match. |
| Native client transport | Two native curl request workers sign in with independent sessions, claim seats and verify rejection of a wrong-turn move. The second client observes the authorized commit. |
| Loopback process smoke | The real server preserved a check position across process restart and accepted a subsequent evasion. The server rejected a populated historical-schema fixture without changing its file. |
| Linux graphics | The Raylib window initialized and loaded all 12 supplied low-poly GLB models. |
| Windows | The client and server pass Odin's Windows target check. Windows linking, packaging and runtime verification are release checks. |

Run the offline suites from the repository root.

```sh
odin test shared/chess -warnings-as-errors
odin test server -warnings-as-errors
odin test shared/match_contract -warnings-as-errors
odin test shared/identity_contract -warnings-as-errors
odin test shared/voice_contract -warnings-as-errors
```

Run the native transport test against an already running development server and disposable database. Use the port of that server.

```sh
odin test client -warnings-as-errors -define:WIZARDS_FIXTURE_SERVER_PORT=18080
```

## Release choices carried forward

The [decision record](decisions.md) contains the owner's gameplay, platform, account, and voice decisions. D6–D8 and D17 cover release invite placement, historical backfill, additional friend visibility, and managed identity and recovery. Resolve them before their Gate 2 features roll out. The other open choices cover timed play, refusal constraints, calibration, the final asset and device baseline, provider quotas, and transcription retention for Gate 3. Fixtures use the documented development defaults. Release features are gated by their respective decisions.

The rated release still needs intended-move draw claims, draw by agreement, resignation, clock adjudication, and dead-position handling beyond the material checks. The development game remains untimed. [Chess rules](../docs/chess-rules.md#rules-baseline)
