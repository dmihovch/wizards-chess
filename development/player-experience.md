# Player experience

The player commands an army of individual pieces. Conversation gives those pieces a chance to express their loyalties, ambitions, and fear before the player makes a chess decision.

## Screens

| Screen | Player actions | Information and states |
| --- | --- | --- |
| Play | Start or resume a game. Challenge a friend, play an engine opponent, or open an invite. | Active matches, whose turn it is, and the match's fixed mode and time control. |
| Match | Select a friendly piece, preview a destination, commit a legal move, review history, offer or claim a draw when supported, and resign when supported. | Board, turn, check state, clock if enabled, captured material, moves, result, and opponent. |
| My pieces | Browse a roster, inspect a piece, sort by trust or statistics, and edit the controls the owner approves. | Per-piece trust, trend, captures made, times captured, good moves, blunders, and available assessment coverage. |
| Match review | Replay the game and open a decisive position or a piece's trust evidence. | Result, SAN move list, rating receipt if eligible, and piece reactions and progression with a pending analysis state. |
| Friends | Find an account, send or respond to requests, challenge a friend, and respond to a challenge. | Pending and accepted friends, incoming and outgoing challenges, and actions permitted by their state. |
| Profile and settings | View ratings and set accessibility, animation, microphone, and inference preferences. | Provisional or established rating and history. Accepted friends can see a piece overview and trust scores. Detailed evidence remains owner-visible under [D8](decisions.md#open-choices). |

Keep match-code entry while the social screen is built. A future native app link should return the player to the intended game or challenge after sign-in. Saved matches remain accessible after migration.

## Standard chess

### Before the first move

Show each player's color, rated status, opponent type, and clock settings. A player can inspect those terms before accepting a challenge. Each player chooses whether their own roster remembers before the match. Choosing Obliviate keeps match history and Elo and skips lifetime piece stats and progression for that roster. Board angle, sound, and animation preferences are local.

### During play

1. Select any friendly piece on your turn. Preserve solid outlines for legal moves and dashed outlines for destinations blocked by king safety. Tapping a dashed square leaves the chess position and selection intact.
2. A destination can open a preview for a piece that reacts to its own risk or that of an ally. Show the player-selected origin and destination and identify who is speaking. A reaction tied to a move expires when the revision or candidate changes. Keep recommendations about where to move out of dialogue.
3. Present **Play move** without requiring a provider reply. Show a promotion picker with four roles if the move reaches the last rank. Both seats can hear formal objections and bargains. A locked-in order names the ordered piece and destination to both seats. A refused order can be heard without changing the board. Show a committed move only after the server accepts the final legal UCI move.
4. Render movement and capture from the confirmed event. Show the next turn and clock at confirmation. Offer **Skip animation** during playback and reduced motion in settings.
5. Allow the player to select another piece, dismiss a preview, mute sound, or open the flat board without submitting a move. Respect the approved clock policy in [D9](decisions.md#open-choices).

A refusal can be expressed before commitment. The first override trial offers **Insist** and applies a trust penalty on commit, with partial recovery if the move is later proven good. A commander can also accept a bargain about whom to risk. The agreed move triggers the main trust effects, and a later capture supplies a second reaction. [Resistance and trust](piece-progression.md#resistance-gradient), [bargains and allegiances](allegiances.md).

### Inspect and talk

From the angled board, rotate and zoom freely or use **Inspect piece** to get close to a friendly piece. Talk on either turn during the match. Offer quick choices, typed replies, and opt-in open mic. Example conversation actions include **Encourage**, **Ask what's wrong**, **Consider bargain**, and **Insist**. These social interactions can affect working mood or a proposed bargain. The chess clock and turn continue by their match rules while the player talks.

Show the selected speaker, text entry, caption, and mic state. Offer conversation-scoped and match-wide listening with a clearly labeled mute control. Switching speaker or closing a scoped session retires stale audio and captions. A spoken order creates a move draft with origin, destination, and promotion if needed. Show a board confirmation and require the player's confirmation on their own turn. A spoken or typed conversation alone cannot submit a move.

### Voice and inference settings

Let players choose Local, Cloud, or Hybrid at setup and change the profile any time. Show model installation and selection, stage location, microphone processing, availability, estimated usage, and required setup before activating each stage. Default transcription to the player's machine, with a cloud option. Captions remain usable while models load. Show whether each generated line is private or shared. Formal objections, bargains, and locked-in orders can send captions and compressed audio to the opponent. Private conversations stay private. [AI and voice integrations](ai-and-voice.md)

### Example playtest exchange

1. On the opponent's turn, the player zooms in on a knight and says, “Stay with me. I’m going to need you.” The knight answers in character. The fixture can adjust its match mood and leaves the current board and clock as they are.
2. On the player's turn, the knight objects to the player's selected move and asks them to risk a pawn instead. The player can reconsider, choose an agreed legal move for the bargain, or insist on the original.
3. Committing the bargain records the trust effects. If the pawn is later captured in the agreed sequence, the pawn's friends can react. If the player insists and later analysis proves them right, the knight can restore part of the trust it lost for being overruled.

### Native layout and accessibility

- Keep the board, both clocks when applicable, and a route to the current action in view or within direct focus navigation. In narrow windows, place move history and dialogue in a collapsible region below the board. A caption may accompany a capture without covering playable squares.
- Preserve a keyboard-operable flat board. A proposed grid interaction uses arrow keys to move focus, Enter or Space to select and commit, and Escape to clear selection or close a preview. Keep the logical focus square independent of camera movement. Announce turn changes, check, selected square, and blocked or legal destination status.
- Provide independent controls for spoken dialogue, capture sounds, captions, flat or angled board, and reduced motion. A busy provider and a disabled animation both leave chess controls usable. [WAI guidance on animation from interactions](https://www.w3.org/WAI/WCAG22/Understanding/animation-from-interactions)
- Distinguish legal and blocked moves with outline shape and accessible labels. Retain readable piece roles and square labels when models overlap or fail to load.

### Error and transition states

| Situation | Player feedback and next action |
| --- | --- |
| Opponent hasn't joined | Waiting for an opponent. Copy the match code or return to Play. |
| Reconnection or stale revision | Refresh the board and clear the pending preview. Restore turn and clock from the latest snapshot. |
| Check or illegal move | Show check in the turn status. Disabled squares stay disabled during dialogue and animation. |
| Pending, expired, or unavailable reaction | The legal move remains playable. Clear stale captions and stop stale audio. |
| Motion disabled or model unavailable | Show the latest board and capture record. Keep the board operable. |
| Game over | Show result and reason. Rating and piece analysis can show separate pending states. |
| Match changed elsewhere | Show the committed board or finished result. Refresh the move list and discard obsolete actions. |

## My pieces

Use a roster grid or compact list with a heading per role. Each player has one roster across colors. Distinguish individual pawns and paired pieces with the owner's name or their original square. A piece card shows trust and a few totals. Detail shows lifetime and recent-game views, with a definition and filter for each statistic.

```text
My pieces
  Filter by role      Sort by trust, captures, or recent activity

  Piece           Trust   Captures   Taken   Good moves   Blunders
  c-file pawn     56      11         8       6            2

Piece detail
  Trust trend         Recent reasons with a match and move link
  Total moves         Assessed moves         Pending / unavailable analysis
  Personality         Learned tendencies     Friendships and allegiances
  Voice               Selected profile        Preview, if available
```

The values above are display fixtures. In piece detail, display the evidence entry behind a change, for example *Good defense at move 19* or *Sacrifice enabled a winning attack*. Keep unassessed moves visible in coverage counts. A zero means no known events of that type within the selected scope. Pending analysis has its own label. Explain a statistical tie or confidence gap with the underlying assessment row if available.

Ratings belong on the player's profile and result receipt. The roster menu displays piece trust and piece statistics. Players can edit a piece’s name and voice. Learned personality remains read-only. An accepted friend can see the piece overview and trust scores. Keep editable controls and detailed evidence owner-visible until D8 is approved.

## Friends and challenges

Show incoming requests with **Accept** and **Decline**. Show sent requests with **Cancel**. Show a friend with **Challenge** and the actions permitted by the relationship. A challenge displays the sender, colors if assigned, time control, rated status, and expiration. Show the chooser their own memory setting before play. Accept, decline, cancel, and expiry each get a state with a reason and permitted next action. A duplicate acceptance opens the already-created game. The implementation state machine is in [Friends and challenges](friends-and-challenges.md).

## UX acceptance fixtures

- A player can move and finish the same position in flat and angled views, with audio and motion disabled.
- A pinned piece still exposes its dashed previews. Selecting a dashed square sends no move request.
- Two low-trust pieces can react differently to the same candidate because their visible traits differ. Both controlled trials produce the same legal move and board when the player confirms it.
- An assessed sacrifice and an unassessed capture appear differently in the piece history.
- One challenge can open a game from two desktop client instances and produces a single match.
- A match result is visible while rating settlement or piece assessment is pending. An Obliviate result still shows Elo and explains why its own roster gained no lifetime stats.
