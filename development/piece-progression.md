# Piece identity, trust, and personality

A piece's **trust** measures its relationship with the person commanding it. **Personality** describes its baseline and learned behavioral tendencies. **Mood** responds to the current game. **Elo** belongs to the player and counts eligible match results. Keep separate records and explanations for each.

## Identity and history

- Give each persistent piece a roster piece ID and original role. Create a match placement with its own ID, active role, side, and current square. Bind placements to a roster and profile version at setup. Each player has one persistent roster across colors. Map its original role and file slots to the chosen side at game start.
- Track each pawn and paired piece individually. Promotion preserves the placement ID and roster piece ID and changes the active role for the remainder of the match. The next match starts each roster piece in its original role.
- A capture ends a placement's board participation. Capture removal, capture dialogue, and a renderer's temporary visible victim refer to the same placement ID. A later match creates a new placement for the same roster piece.
- Active matches retain their profile settings from match start. Start working trust from a snapshot of persistent trust. Committed bargains, overrides, and captures can change working trust and mood for later dialogue in the same game. Lifetime trust and learned traits appear in the roster after settlement.
- Historical games without roster IDs retain their stored chess history. [D7](decisions.md#open-choices) covers a separate historical replay import.

## Player-facing statistics

| Statistic | Event source | Counting and attribution |
| --- | --- | --- |
| Games played | Match start and eligible completed result | Count once per piece on an eligible roster. Label the selected scope, such as all live eligible games or a time range. |
| Moves played | Committed move | Credit the moving piece. Castling records a rook displacement and one king move, preserving both piece paths. |
| Captures made | Committed move with a captured placement | Credit the moving piece once. A promotion capture credits the original piece identity and displays the role change. |
| Times captured | The same capture event | Credit the removal to the captured placement once. En passant uses the actual victim square. |
| Good moves and blunders | Completed, versioned assessment of a committed move | Credit the player decision to the moving piece. Record a separate affected-piece record when evidence identifies a different endangered piece. |
| Avoidable losses | Assessment with verified affected piece and causal position | Credit the affected piece and link the exposing decision. Withhold this label when the cause or alternatives are uncertain. |
| Sound sacrifices | Verified sacrifice evidence linked to committed play | Credit the sacrificed piece and link the player's decision. Record capture and sacrifice as different facts. |
| Assessed moves and coverage | Analysis job status | Show assessed, queued, unavailable, or inconclusive. Unknown or delayed analysis leaves factual counters available. |

A capture shows that a piece was taken. Whether the capture was a mistake requires separate evidence. A blunder by the player moving a queen can expose a rook. The queen's move-quality record and the rook's avoidable-loss record share the exposing move but remain distinct. Keep grouped evidence for the same tactical sequence so the trust policy can cap repeated penalties.

## Evidence and attribution

Record the match, ply or contributing plies, affected piece IDs, moving side, evidence category, engine version, evaluation profile, confidence category, and a human-readable reason generated from recorded facts. Store sufficient context to replay the move and the legal counterfactual. Use deterministic rules to assign categories. An LLM can phrase a reaction to the facts.

| Evidence | Qualifying conditions | Direction candidates |
| --- | --- | --- |
| Good use of a piece | Engine compares the move with available legal options at comparable search depth or quality. Its value exceeds the agreed threshold or is one of the agreed strong moves. | Positive for the mover |
| Sound sacrifice | A legal decision exposes identified material and the evidence supports compensation, such as forced mate or a stable favorable continuation. If the loss is expected rather than actual, label it as risk until supported by play or a verified line. | Positive for the sacrificed piece and optionally the mover |
| Avoidable exposure or loss | A committed move exposes a stable piece identity, and a comparable viable move would have avoided it. Tie the consequence to the actual capture or a verified tactical threat within the configured horizon. | Negative for affected piece, with a distinct mover-blunder record |
| Forced defense or unavoidable loss | The available alternatives share the loss or lead to a worse position within the configured comparison budget. | Neutral in the first calibration fixture |
| Match result and broad decision quality | Match is eligible and the rule version enables a small roster-wide signal. | Optional capped background signal |
| Missing or ambiguous evaluation | No comparable scores, bounded or interrupted search, tied options, or missing causal evidence | Unknown. No tactical trust update. |

A comparable assessment evaluates the best legal move and the played move from the same root using the same evaluation perspective and a comparable budget. Incorporate forced mates and endgame tablebase results as distinct evidence. Only classify high-confidence avoidable losses and sacrifices in the first replays. Show unknown rather than turning a model's speculative description into gameplay statistics. [AI analysis contract](../docs/chess-rules.md#stockfish-proposal)

## Trust calculation and settlement

The original concept proposed scores displayed from 0 to 100, a neutral score of 50, and at most 5 points of change per eligible game per piece. Use these for a labeled simulation profile until [D12](decisions.md#open-choices) is settled. The simulation can compare different thresholds without changing the event stream.

```text
delta = clamp(sum(weighted, deduplicated evidence) + eligible shared signal,
              negative per-game cap, positive per-game cap)
after = clamp(before + delta, score minimum, score maximum)
```

The calibration profile owns weights, thresholds, caps, maximum causal horizon, assessment confidence rules, and whether to decay or recover trust across games. Do not make a new score decisive after a single event until playtests show its effect. A versioned ledger entry stores evidence IDs, applied weights, before and after scores, change reason, and rule version. Prevent duplicate settlement by match, player, piece, assessment revision, and rule version. An analysis retry returning the same evidence must be a no-op. If late evidence changes a previously settled game, record a versioned correction delta or recalculate under an approved replay policy.

Use separate factual and scored layers. Apply per-match factual counters on committed changes and roll up eligible completed games once. Apply tactical trust only when evidence is ready. Show a piece's trust evidence and match link on the roster. Record result eligibility at match start, then derive completion eligibility from adjudicated result. Personal rating settles independently of roster progression. Before rollout, playtest caps and rematches so repeated short games or arranged trades cannot inflate progression without the expected effort.

### Desktop prototype

The roster has 16 role and file slots shared across both colors. The review projects moves, captures, and times captured from the committed move log. Each event keeps its match and ply as a review link. Capture counts carry no trust weight.

The first tactical policy records a human-delivered checkmate as a good move. It records a blunder when the previous human move allowed the actual checkmate and the bounded evaluator supplies a verified legal alternative that prevents mate on the next ply. Other moves remain unassessed. The rules proof and counterfactual stay with the result. Trust starts at 50, gains two points for the verified good move, and loses three for the verified blunder.

## Obliviate and roster visibility

The human can choose **Obliviate** before the match. Their pieces can still converse, bargain, and react in the working match state. Afterward their roster skips all lifetime piece statistics, commander trust changes, learned personality, and peer allegiance changes from that match. The match history and any eligible personal rating update are saved. Freeze the choice before play and enforce it in every progression consumer, including late move assessments.

The human player views their local roster and individual trust scores in My Pieces. Players edit a piece's name and voice. They observe personality changes earned through play. Opposing pieces use match-scoped identities and audible reactions. The human's roster owns the lifetime ledger.

## Personality and mood controls

These are developer tuning controls. Use bounded values and readable labels for playtest configuration.

| Candidate trait | Observable effect in playtests |
| --- | --- |
| Courage | Volunteers for a verified sacrifice more often and frames immediate danger with less hesitation. |
| Caution | Objects more frequently when a validated risk affects itself or a nearby ally. |
| Ambition | Celebrates captures and asks the commander to send it in. |
| Loyalty | Affects willingness to continue after disagreement and whether it prioritizes shared tactical goals. |
| Talkativeness | Affects unsolicited comment frequency within the match-wide cooldown. |

Keep authored controls distinct from learned tendencies. Captures can give a piece temporary confidence or pride. Being threatened can produce temporary stress. Repeated successful or unsuccessful events can slowly shift bounded tendencies between matches after testing. A low-trust courageous piece can volunteer while doubting the player's judgment. A high-trust cautious piece can warn about a real danger without refusing the command.

Player-facing traits are learned and read-only. The owner can tune, lock, or hide parameters between playtests. Use deterministic seeds or stable event keys for intent choices that should replay consistently. Voice, mute, caption, and motion settings never modify the actual score or evaluation.

## Bargains, friendships, and betrayal

Keep the relationship between commander and piece independent of relationships among pieces. [Piece friendships and bargains](allegiances.md) defines initial role groups, how allegiance evolves, and how an override or accepting a self-preservation bargain can change trust with both participants and their friends. Each social effect keeps its own cause even if tactical analysis of the same move produces a different assessment.

## Resistance gradient

The book's descriptions support pieces that argue with unfamiliar players and challenge their orders. Current project rules require standard chess legality and results. Use the reference as a behavioral prompt for original characters. [Book research](../docs/book-research.md), [official wizard chess fact file](https://www.harrypotter.com/fact-file/objects/wizard-chess-set)

| Prototype level | Observable behavior | When it can appear |
| --- | --- | --- |
| Agree, celebrate, or volunteer | Brief line while the move remains available. A voluntary sacrifice requires support from known risk and the piece’s willingness. | Public committed events or reactions to the player’s own preview. |
| Warn or bargain | Speak about its own or an ally’s danger. It can ask the commander to risk another named piece. Avoid recommending squares or engine lines. | A reliable self-preservation signal and an eligible social context. |
| Reluctance and insist | Portray refusal and give the player an **Insist** action to submit the original legal move. Record an override penalty when that move is committed in the test profile. | First override prototype under [D1](decisions.md#open-choices). Works with captions or silence. |
| Hard veto experiment | Removes or delays an otherwise legal option. This would change competitive decision making and could leave a player with zero selectable moves. | Requires a separate approved variant and an update to product boundaries. Keep it out of standard and rated games. An isolated UX mock can test the reaction. |

Use score bands and separate confidence inputs so low trust alone does not trigger an objection every turn. Proposed trigger inputs are trust band, severity of the danger, certainty, courage or caution, peer loyalties, and how recently the piece spoke. Provide a cooldown and maximum prompts per position. Failed previews, missing analysis, reconnects, and time pressure all need an immediate legal submission path under any staged confirmation design approved for standard play.

## Calibration scenarios

- Compare a player who wins after sacrificing a piece correctly with a player who wins despite exposing it unnecessarily. The result can be the same while evidence and trust diverge.
- Compare a sound sacrifice in a lost game with an unavoidable loss and an avoidable loss. Show distinct evidence and no double-counting.
- Compare an ambitious piece after two captures with an otherwise identical piece that spent the game defending. Hold authored traits and trust constant in the first capture-mood test.
- Run the same move/evidence fixtures twice, including after interruption, timeout, late analysis, and replay. Historical versions and captured totals must remain reconstructible.
- Test whether objections are understandable, play can continue, and a low-trust player can rebuild confidence without score farming. Record user reactions to frequency and severity before approving the gradient.
