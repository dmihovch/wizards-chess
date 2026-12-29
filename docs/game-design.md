# Game design

## Match flow

1. Start or resume a single-player chess game. Choose an engine difficulty and whether the human roster remembers the game.
2. Select a friendly piece and inspect available destinations. Show solid green markers for legal moves and dashed orange markers for moves blocked by king safety. Talk to your pieces on either turn through quick actions, text, or the microphone.
3. Commit a legal move on your turn. The first resistance playtest allows **Insist** after a friendly objection and records the trust effect at commitment. [Resistance and trust](../development/piece-progression.md#resistance-gradient)
4. Hear the opponent commander call a piece and destination. The piece can obey, plead, or refuse, and other pieces can respond. After a refusal, the commander may randomly insist or order a different legal move in the first playtest. Animate the move and any capture after the local match authority commits it. [Engine opponent](../development/engine-opponent.md)
5. Show the outcome, difficulty, personal rating change, and concrete events that affected the human roster.

## Piece identity and personality

The human has one roster across colors. Its 16 pieces have stable IDs, including distinct IDs for each pawn. A match instance links each piece to a current square and role. Promotion changes the active role and retains identity, experience, and voice. A captured piece leaves the board for the current match and returns in its original role for the next game.

| State | Examples | Lifetime |
| --- | --- | --- |
| Authored profile | Name, phrasing, courage, ambition, anxiety, opportunism, voice | Roster or match profile |
| Learned tendencies | Changes to the human roster's confidence and risk tolerance from repeated evidence | Across human roster games |
| Match state | Recent moves and captures, danger, pride, stress, last spoken turn | One match |
| Relationship | Commander trust, peer trust, and recorded game evidence | Across human roster games |

Players edit their own pieces' names and voices. The opponent's pieces have match identities and visible reactions. Their side uses authored traits and match-local context for audible continuity. The lifetime roster ledger belongs to the human.

A brave knight might volunteer for a trade. A frightened bishop might plead to stay covered. A rook might ask the commander to risk somebody else. The human roster can learn from these instances through its [bargain and allegiance rules](../development/allegiances.md). The opposing side can express similar traits through audible reactions to orders and captures.

## Trust and personal rating

Trust measures whether a piece expects the human to use it well. Tune it through evidence from justified sacrifices, repeated avoidable losses, the outcome, and decisions that changed a piece's risk. Analysis supports tactical assessments with comparable evidence. An unknown assessment has no tactical trust effect.

Obliviate skips lifetime appraisal, personality, statistics, and relationship changes for the human roster. The match and eligible personal rating still settle. [Piece progression](../development/piece-progression.md), [Rating and settlement](../development/elo.md)

## Board and presentation

Treat chess as an 8×8 logical grid. The angled Raylib board supports orbit and zoom. Optional capture close-ups and inspection use position state and owner-provided assets. Keyboard controls, captions, and reduced motion keep the board playable. [Rendering plan](../development/board-rendering.md)

Render committed moves with origin, destination, capture square, promotion, and any rook movement. En passant uses the actual captured pawn's square. A declined order supplies dialogue and no capture animation. Skip or resume settles the renderer to the latest committed position.
