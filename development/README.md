# Wizards Chess development plan

The release target is single-player chess against a selectable engine difficulty. The human builds a persistent roster and personal rating. The player hears the opposing commander's orders and the pieces' reactions from the board. Games and progress save locally. Export and import transfer the profile between devices.

| Document | Scope |
| --- | --- |
| [Decisions](decisions.md) | Single-player direction and choices for playtesting |
| [Implementation plan](implementation-plan.md) | Workstreams and gates from the current build to desktop release |
| [Engine opponent](engine-opponent.md) | Difficulty, local search, audible behavior, and random refusal resolution |
| [Player experience](player-experience.md) | Play, match, My Pieces, settings, and review |
| [Personal rating](elo.md) | Calibrated levels, settlement, and result history |
| [Piece identity, trust, and personality](piece-progression.md) | Human roster identity, statistics, evidence, persistence, and refusal |
| [Piece friendships and bargains](allegiances.md) | Affiliations and social consequences within the human roster |
| [AI and voice integrations](ai-and-voice.md) | Streaming adapters, inference profiles, and local audio |
| [Board rendering and animation](board-rendering.md) | Raylib views, interaction, visual assets, and playback |
| [Technical contracts](technical-contracts.md) | State ownership, engine turns, move and result events, and saves |
| [Gate 0 evidence](gate-0.md) | Prior two-seat development baseline and reusable fixtures |
