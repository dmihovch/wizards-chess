# Implementation plan

The current integration baseline is the Odin/Raylib development slice. Implement each lane in an isolated worktree against agreed fixtures. The integration lead owns shared contracts, migration order, and gate evidence. Each lane hands off its dependencies, interface version, test results, and rollback impact.

```mermaid
flowchart LR
  G0["Gate 0 · Contract review"] --> G1["Gate 1 · Independent components"]
  G1 --> G2["Gate 2 · Persistent online play"]
  G2 --> G3["Gate 3 · Living roster playtest"]
  G3 --> G4["Gate 4 · Release readiness"]
  G4 --> G5["Later · macOS"]
```

## Gate 0. Contract review

The integration lead owns this gate.

The [Gate 0 evidence and handoff](gate-0.md) records the v1 contract fixtures, lane ownership, baseline checks, and decisions carried forward.

- Review [recorded decisions](decisions.md) with the project owner. Publish fixture versions, lane boundaries, data ownership, and the question set carried forward.
- Freeze player and piece identity, UCI, match revision, ply, committed event and result IDs, clock policy, and per-seat memory. Use the [technical contracts](technical-contracts.md) and [native protocol](../shared/native-protocol.md) as inputs.
- Agree on a Google, GitHub, Discord, and future Steam identity interface. Freeze the historical migration mapping before adding release storage fields. Retain fixture isolation. [Authentication](../docs/authentication.md), [Data migration](../docs/data-migration.md)
- Freeze shape and ownership of dialogue intent, private and shared audience, stream lifecycle, audio sequence, and recording cue manifests. Fixtures include a canceled stream, off-turn talk, a spoken move draft, a private and shared pair of lines, and an order announcement followed by refusal.
- Record native run evidence for move legality, check previews, two authorized seats, persisted history, reconnect, and supplied model loading. Record unsupported rules before opening the rated gate.

The gate closes when each lane has fixtures for its dependencies and the owner has reviewed open release decisions.

## Gate 1. Independent components

Start lanes in parallel. Coordinate changes to shared packages with the integration lead. Candidate paths below define ownership and can be revised at Gate 0.

| Lane | Owns | Gate 1 handoff |
| --- | --- | --- |
| Match authority | `shared/chess`, match service, event schema | Committed move/result fixtures, clock and replay rules, conditional writes, rule gap tests, and per-seat memory policy. |
| Accounts, persistence and release transport | Server identity adapter, session store, schema versions, TLS integration | Auth simulator, provider callback fixtures, environment guards, historical import planner, route and authorization matrix. |
| Elo and engine opponent | Rating calculator, durable settlement, bot orchestration | Shared-pool ledger with retry tests, provisional and established math, disclosed bot skill/profile, legal engine command fixture. |
| Trust and allegiance | Piece binding, stats, learned traits, configurable policy reducers | Deterministic reducers for Obliviate, bargains, an overridden objection, partial recovery, and cross-group ties. |
| Friends and challenges | Social repository and service, Friends screen inputs | Username search, reciprocal requests, atomic acceptance, challenge permissions. Use a fake match-creation boundary. |
| AI and voice | Provider adapters and native audio, caption and relay contracts | Fixture providers, streaming budget harness, local and cloud candidates, location selection, audience fixtures, and owner recording pack. |
| Board and assets | Raylib picking, playback, camera and asset manifest | Native camera spike, piece inspection, special moves, fallback and opt-out, supplied asset sample. |
| Player UX | Native Play, My Pieces, settings, challenge and review screens | Flow prototypes with shared fixture data, keyboard control, mic state, profile selection, and private/shared caption labels. |

The gate closes when each lane passes its fixtures without provider credentials, microphone permissions, production data, or an external engine. Integrators can load a clean fixture DB and replay the output.

## Gate 2. Persistent online play

- Integrate release identity, stable player IDs, environment isolation, historical account and match import, and authorization of private matches.
- Connect native friendship and challenge screens to their server commands. Accepting one challenge twice returns one match ID. Preserve access to imported match IDs.
- Add the committed result transaction and event ledger. Settle Elo and expose both positions and result history through the same authority. Persist a roster per player across colors and bind its pieces to the new match.
- Connect My Pieces overview and evidence reads. Enforce accepted-friend visibility. Apply independent memory choice at setup and test a remembered roster and an Obliviate roster in the same result.
- Test user identity linking, fresh development and restored database copies, lost responses, conflicting revisions, stale clients, and restart. Run the original schema reconciliation against a copy.

The gate closes when two authenticated desktop clients can accept a friend challenge, finish a legal game, reconnect, see the result and their permitted roster state, and recover after server restart. Duplicate events affect ratings and statistics once.

## Gate 3. Living roster playtest

| Slice | Acceptance | Dependencies |
| --- | --- | --- |
| Scene and input | Both seats can play, inspect, rotate, zoom, reset and skip optional close-ups. Castling, en passant, promotion, reduced motion and flat controls preserve the correct board. | D4, D11, native devices and approved models |
| Progression | A bargain applies main effects on commitment and reacts again on an attributable capture. An override costs trust and a verified good move restores part. Meaningful ties form across seeded groups. | D1, D5, D12–D14, replayable policies |
| AI and voice | Live British voices stream through Local, Cloud and Hybrid. Local CPU TTS works with a cloud LLM, an authorized shared local line reaches the opponent, and an owner recording uses the same playback interface. | D10, cloud budgets, audio abuse tests and RTX 3070/8 GB benchmark |
| Open microphone | Both listening scopes show mic state and mute. Typed, quick and spoken conversation works on either turn. A spoken move queues a draft for on-screen confirmation on the current turn. | D16, native device/permissions tests |
| Competitive chess | Same-pool human and engine results settle once. Internal move evaluation cannot leak tactical recommendations in live dialogue. Rated rules, clocks and engine failures follow an approved policy. | D9, D15 and adjudication fixtures |

Joint session covers off-turn hype, a self-preservation objection, a committed substitute bargain, a later capture, an override, an Obliviate seat, a provider outage, and engine play. Repeat Windows and Linux with the same scripted conditions. Confirm chess remains playable with capture effects and audio disabled.

The gate closes when the owner approves the tested behavior and the versioned settings. Record measurements and disabled experiments.

## Gate 4. Release readiness

- Build and launch on Windows and Linux. Verify Steam packaging and install paths, sign-in handoff, and native asset and microphone availability.
- Test Google, GitHub and Discord with registered release credentials. Verify fresh and migrated accounts and verify Steam ticket linking if the Steam build enables it.
- Test HTTPS ingress, database backup and restore, migration rollback, request caps, worker recovery, and user and model load at the approved operating budget.
- Resolve book-inspired presentation, art, recording, model licenses, private audio retention, peer voice abuse, and reporting before distributing the affected feature.
- Release by cohort or flags. Preserve immutable match and settlement data through presentation or provider rollbacks.

## Integration checks

- Build and test with the [README commands](../README.md#checks) from a fresh checkout. Record compilations and actual runtime checks separately for each platform.
- Run two native instances with separate sessions, a new database, an older copied database where migration applies, and a run without credentials.
- Merge server support before the dependent UI. Use an additive projection or versioned release protocol when earlier clients may still connect. Close gates against the acceptance list and record approved exceptions with the feature disabled.
