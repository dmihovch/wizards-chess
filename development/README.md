# Wizards Chess development plan

The plan covers the standard chess match, piece roster and progression, Elo, friends and challenges, AI adapters, and an angled board with animated moves and captures. The development slice has an Odin desktop client, an angled Raylib board, authoritative match commands, saved games, and local test accounts. The specifications below describe planned work. [Current architecture](../docs/architecture.md)

## Specifications

| Document | Working questions and deliverables |
| --- | --- |
| [Decisions](decisions.md) | Confirmed product direction, open choices, and gates that depend on them |
| [Player experience](player-experience.md) | Match, roster, replay, profile, friends, and challenge flows |
| [Piece identity, trust, and personality](piece-progression.md) | Statistics, evidence attribution, persistence, tuning knobs, and refusal experiments |
| [Piece friendships and bargains](allegiances.md) | Starting groups, evolving ties, and social consequences of a bargain |
| [Elo and competitive play](elo.md) | Shared human and engine pool, rating math, clocks, settlement, and visible history |
| [Friends and challenges](friends-and-challenges.md) | Request and challenge lifecycle, privacy, and atomic match creation |
| [AI and voice integrations](ai-and-voice.md) | Streaming adapter contracts, Local, Cloud and Hybrid profiles, voice assets, and audio audience |
| [Board rendering and animation](board-rendering.md) | Native 3D framing, asset format, picking, and capture choreography |
| [Technical contracts](technical-contracts.md) | State ownership, move and result events, durable work, and API proposals |
| [Implementation plan](implementation-plan.md) | Parallel workstreams, ownership, integration gates, and release checks |
| [Gate 0 evidence](gate-0.md) | Versioned fixtures, baseline checks, and handoff for the independent implementation lanes |

## Product boundaries

- Standard chess legality, timing, and results come from the authoritative Odin server. The board, event stream, dialogue, piece state, and animation consume the committed state.
- All played Wizards Chess matches with a valid result count toward Elo. Piece dialogue portrays self-preservation, trust, and relationships. It does not recommend chess moves. Commander trust, peer trust, personality, mood, and Elo each have their own state and update rules.
- The owner supplies visual assets and any recorded voice packs. Renderer prototypes use primitive geometry, existing glyphs, or owner-provided samples.
- Store configuration and fixtures for undecided behavior. Keep feature rollout behind the corresponding approval in [Decisions](decisions.md).
