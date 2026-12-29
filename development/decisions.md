# Product decisions

## Single-player direction

- Play standard chess against an engine with selectable difficulty. Use Odin and Raylib for the native desktop app. Target Windows and Linux first, then macOS.
- Keep all game state local. Players can start and resume from the installed app. A portable archive transfers saved data between machines.
- Keep one personal rating against calibrated engine levels. Capture the match's level and policy version at setup. Preserve finalized results and rating when the player chooses **Obliviate**.
- Give the human one persistent roster across games and colors. **My Pieces** shows each piece's trust, captures made, times captured, good moves, blunders, and supporting evidence. Players edit names and voices. Personality, trust, and allegiance develop through play.
- Keep **Obliviate** as a pre-match choice for the human roster. It skips lifetime piece statistics and progression for that game.
- Give the opposing army audible orders, assent, pleading, refusal, and reactions from other pieces. The opposing commander may insist or choose another legal move after refusal. Random decisions are suitable for the first playtest.
- Keep the angled camera, orbit and zoom, optional capture close-ups, close inspection, and owner-provided assets.
- Give the human ways to encourage and negotiate with friendly pieces by quick action, text, or opt-in microphone on either turn. Support both listening scopes with mute and visible mic state. Spoken move orders require screen confirmation. Default microphone processing to local with an explicit cloud option.
- Keep human trust and allegiance distinct from match mood and rating. An agreed bargain creates a trust effect on commit and a second reaction on attributable capture. Overruling a friendly piece costs trust in the first trial, with partial recovery for a verified good move.
- Keep seeded peer affinities for pawns, bishops with knights, and rooks with royalty. Cross-group friendships can develop in the human roster.
- Keep British English voice direction, live streaming and owner-recorded clips. Offer Local, Cloud and Hybrid profiles, including a CPU speech candidate. Use the RTX 3070 with 8 GB of VRAM for the first local GPU benchmark. Players can switch profiles after the chosen stage's setup is complete.

## Open choices

| Decision | Owner choice | Prototype treatment | Gate |
| --- | --- | --- | --- |
| **D1. Human resistance** | How frequently human pieces object or refuse, and whether a stronger refusal mode belongs in playtests | Offer **Insist** and test a trust cost without blocking a legal move. | Gate 3 |
| **D4. Camera** | Default angle, inspection distance, and automatic capture framing | Compare projections using the same Raylib scenes. | Gate 3 |
| **D5. Conversation edges** | Conversation with a captured friendly piece and classification of free text | Start with on-board friendly pieces and explicit confirmation for orders. | Gate 3 |
| **D7. Historical saves** | Whether to import earlier development games into a separate replay view | Preserve the source files. Keep any replay import independent of rating and roster backfill. | Gate 2 |
| **D9. Clocks** | Time controls and behavior during an objection, save or interruption | Start with an untimed game. Test timing with a deterministic clock. | Gate 3 |
| **D10. Dialogue providers** | First local models and cloud services, latency budgets, and the spending ceiling | Fixture captions and recordings run before paid providers. | Gate 3 |
| **D11. Devices and art** | Minimum hardware and owner-approved final art and capture presentation | Use supplied GLBs and measure on both launch platforms. | Gate 3 |
| **D12–D14. Human roster tuning** | Evidence weights, bargain attribution window, override recovery, and strength and spread of affiliations | Replay fixed events across tunable policies. | Gate 3 |
| **D15. Difficulty and rating calibration** | Preset names and parameters, effective rating anchors, refusal frequency and random branch weights | Use a fixed difficulty per game, deterministic fixture seeds, and one random reconsideration after a refusal. | Gates 2–3 |
| **D16. Microphone** | Device support, cloud consent and transcript retention | Use bounded fixture utterances and default to local processing. | Gate 3 |

The [Gate 0 record](gate-0.md) documents the earlier two-seat prototype. The active [implementation plan](implementation-plan.md) targets the single-player game. Existing Git history, local data, and author assets remain available for validation and optional migration.
