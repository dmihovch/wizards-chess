# Engine opponent

One human plays one engine. The player selects a difficulty before the game. The save records the level, engine preset version and opponent policy version. A resumed match retains that configuration. A new game can use a different preset.

## Engine adapter and difficulty

The built-in engine searches one, two, or three plies at Easy, Medium, or Hard with a 12,000-node cap. The adapter receives the position, committed move history, revision, and preset. A future UCI adapter can supply that history to a local Stockfish worker for calibration. The local match authority checks revision, turn and legality before publishing an order or committing a move.

Prototype progression from beginner to stronger levels with engine options and a bounded search budget. Detect supported options at startup. Stockfish supports a skill setting and an Elo-targeted mode. Treat these as calibration inputs. The in-game level and personal rating use results from the complete opponent behavior, including refusal and random reconsideration. [Stockfish UCI options](https://github.com/official-stockfish/Stockfish/wiki/UCI-Protocol-and-Stockfish-Commands), [Stockfish strength settings](https://official-stockfish.github.io/docs/stockfish-wiki/Stockfish-FAQ.html), [Personal rating](elo.md)

| Outcome | Match behavior |
| --- | --- |
| Valid reply for current revision | Issue the opponent's order and pass the proposed move to the turn policy. |
| Stale reply or match left | Discard the reply. The active position and difficulty determine any subsequent search. |
| Missing engine, crash, timeout, or malformed reply | Show a retry or resume action. Preserve the position and save. An unavailable engine supplies no chess result. |
| Terminal position | Derive the result from the rules. End the turn sequence and settle the result once. |

Use distinct budgets and worker state for opponent search and tactical review. Analysis scores and proposed continuations stay out of live dialogue.

## What the player hears

Build the opposing side's visible personality from piece roles, seeded delivery traits, nearby allies, immediate danger, and recent audible beats in the current match. Each opposing piece has a match-scoped ID through promotion and capture. The human hears the opposing commander's orders, the addressed piece's response, and selected reactions from other pieces. The engine side's social state consists of what is needed to keep those exchanges coherent during that match.

| Beat | Trigger and effect |
| --- | --- |
| Order | The commander calls the piece and destination of the chosen legal candidate. The board stays at the current ply. |
| Acceptance or plea | The addressed piece can comply or express fear before the candidate commits. Other opposing pieces can acknowledge, encourage, complain, or react to the risk. |
| Refusal | The addressed piece declines the order. An ally can respond. Preserve the visible order and refusal without a board change. |
| Insistence | The commander repeats the original instruction. The match authority commits that move if it remains legal. |
| Replacement order | The commander chooses another legal move. Announce the new piece and destination. The original refused order stays in the conversation history if retained. |
| Confirmed move or capture | The board animates from the committed event. Nearby pieces may add a short reaction. A recorded capture and a line about a threatened capture remain distinct. |

The desktop app presents authored captions for the commander's order, piece response, ally reaction and resolution. A piece keeps its original-square identity through movement, castling and promotion. The human player's private conversations and roster evidence stay separate from the opponent context. Voice and language providers phrase and render the visible social intent when integrated.

## Random refusal resolution

For the first playtest, use a match-scoped random source to choose whether the engine commander insists or replaces a refused order. A replacement is chosen randomly from legal moves other than the refused candidate. If there is no alternative, insist. Bound the trial to one reconsideration per turn. An addressed piece can react to the replacement, then the commander resolves the order without another replacement cycle.

Policy version 1 uses a match seed and the current ply. The preliminary response weights are five chances in eight for acceptance, two for a plea and one for refusal. After a refusal, insistence and searching for a replacement are equally likely. Calibrate these weights during playtesting.

The app records the choice before displaying a caption. Reopening a save restarts a pending exchange with its original decision. Skipping dialogue or turning off captions advances to the same recorded move. Voice integration should preserve that sequence through mute and provider failure.

## Acceptance fixtures

- Run a full game at two locked difficulty presets. Every engine move replays legally and the engine never moves during the human turn.
- Use fixed seeds to exercise an obedient piece, a plea followed by compliance, an ally reacting, refusal followed by insistence, and refusal followed by a different legal order.
- Test a position with only one legal move, a forced promotion choice, and an engine reply superseded by exiting or resuming the match.
- Resume during a refusal exchange. Confirm the original order, resolved alternative if any, board revision, and turn agree with the uninterrupted run.
- Compare the committed UCI history with captions and audio enabled, skipped, muted, and unavailable. Voice output changes presentation only.
