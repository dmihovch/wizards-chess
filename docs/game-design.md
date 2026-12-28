# Game design

## Match flow

1. Start a standard chess game with a named roster for each side. The first playable mode is untimed online play between two accounts using a match code. The [development plan](../development/README.md) covers rated human and engine games.
2. Select any friendly piece to inspect its destinations. The board marks playable moves with solid green markers and moves blocked by king safety with dashed orange markers. On either turn, inspect a piece and talk by quick action, text, or microphone. Pieces express their concerns and loyalties. A candidate preview can draw an objection or bargain.
3. Commit a legal move on your turn. The first resistance playtest lets the player insist after an objection and change trust. See the [resistance gradient](../development/piece-progression.md#resistance-gradient) for stronger experiments.
4. Animate the committed move. A capture may trigger one short exchange between the attacker and defender. Show the new game state, turn, history, and material from the accepted server response.
5. At game end, explain the outcome and surface a few concrete events that changed how the roster trusts the player. Display any Elo change independently.

## Piece identity and personality

Each player keeps one roster across colors. Assign a stable ID to each of its 16 original pieces, including eight distinct pawn identities. A match instance links its piece ID to its current role and square. A promotion changes role and preserves identity, experience, and voice profile. A capture ends participation in the current match. The roster piece returns in its original role for the next game.

| State | Examples | Lifetime |
| --- | --- | --- |
| Authored profile | Name, phrasing, courage, ambition, anxiety, opportunism, voice profile | Roster and customization |
| Learned tendencies | Bounded changes to confidence, risk tolerance, or tendency to object whenever evidence repeats | Across games |
| Match state | Captures made, recent danger, pride, stress, last spoken turn | One match |
| Relationship | Trust score and recent evidence per player, roster, and piece | Across games |

Use seeded profile defaults. Players edit names and voices. Personality evolves through play and remains read-only. Apply those edits to the next match so the current replay retains its versioned profile.

Use bounded numeric traits and editable thresholds. Persistent learned tendencies change on repeated observations. Match confidence rises after captures and decays across quiet moves. A brave knight with high trust might volunteer to trade for a decisive attack. A scared bishop might plead to stay covered. An opportunistic rook might ask the commander to send another piece instead. The bargain carries the social effects in the [allegiance plan](../development/allegiances.md). An arrogant piece can take credit for a capture while the tactical transcript preserves the facts.

Start with one response per preview and a shared cooldown for unsolicited speech. Choose the speaker and dialogue intent in deterministic game code, then ask the model to phrase the line. Store just enough recent dialogue history to avoid repeats. Offer captions, mute, skip, dialogue frequency, and a reduced-motion setting.

## Trust and Elo

Persistent trust answers whether a particular piece expects a particular player to use it well. Start with a neutral score. A proposed first tuning pass uses a 0–100 scale centered at 50 and a maximum change of five points per completed eligible game per piece. Store the score with versioned evidence for the change.

- Using a piece in a verified favorable trade or a sound sacrifice contributes positive evidence even when it was captured and the match was lost.
- Repeated severe, avoidable losses of that piece contribute negative evidence when the analysis compares the committed move against available legal alternatives and identifies the consequence.
- Pieces also get a smaller shared signal from the completed game's result and the player's observed decision quality. This lets uninvolved pieces learn over time while the pieces involved in key moves react more strongly.
- The engine must supply comparable, sufficiently complete analysis for tactical evidence. Missing analysis and ambiguous evaluations produce no tactical change.
- All played games teach their pieces unless a player chooses Obliviate for their roster before play. Apply changes once per completed game and cap repeated evidence from the same tactical sequence.

For example, a knight that accepts a verified sacrifice can end the match at a higher trust tier and volunteer sooner the next time. A different knight can distrust the same player after several avoidable losses. Trust affects tone, the frequency of objections, and willingness to volunteer. It grants no move, time, or material advantage.

Elo measures completed Wizards Chess games against human and engine opponents in the same pool. Each eligible result updates ratings once. A player who chooses Obliviate retains the result and Elo and skips lifetime piece progress and stats for that roster. [Rating and settlement](../development/elo.md)

## 2.5D interaction

Treat the 8×8 position as a flat coordinate grid. The native Raylib board starts at an angle and supports free rotation and zoom. The [rendering plan](../development/board-rendering.md) covers optional capture close-ups and close inspection. Keep picking, legal highlights, and the accessible board keyed to logical squares. Support keyboard selection, touch, captions, and an immediate board update when animation is skipped or reduced motion is enabled.

Consume committed move events with source and destination squares, captured piece and square, promotion, and any rook movement for castling. The renderer can stage approach, contact, and settlement. En passant animates the victim on its actual square. A move settles to the server snapshot if animation runs late, loses an asset, or is skipped. The project owner defines all models, sprites, visual styling, and choreography.
