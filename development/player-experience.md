# Player experience

The player commands an army of individual pieces. Conversation gives those pieces a chance to express their loyalties, ambitions, and fear before the player makes a chess decision.

## Screens

| Screen | Player actions | Information and states |
| --- | --- | --- |
| Play | Start a game, select an engine difficulty, or resume a local save. | Color, difficulty, memory setting, and last saved position. |
| Match | Order a friendly piece, talk to the roster, and listen to the opposing army. | Board, turn, check, engine status, recent dialogue, captured material, moves, and result. |
| My Pieces | Browse your persistent roster, sort by trust or statistics, and edit names and voices. | Trust, capture totals, losses, good moves, blunders, relationships, and evidence coverage. |
| Match review | Replay a saved game and inspect its results or trust evidence. | Opponent level, result and rating receipt, move log, and analysis state. |
| Profile and settings | View personal rating and history by difficulty. Set audio, inference, animation, and accessibility preferences. | Local save and provider setup state. |

## Standard chess

### Before the first move

Select an opponent difficulty and an optional **Obliviate** setting. Show the human's color and clock settings if enabled. A locked difficulty stays with the match on resume. Obliviate preserves history and rating and skips lifetime human roster progression.

### During play

1. Select any friendly piece on your turn. Preserve solid outlines for legal moves and dashed outlines for destinations blocked by king safety. Tapping a dashed square leaves the chess position and selection intact.
2. A destination can open a preview for a piece that reacts to its own risk or that of an ally. Show the player-selected origin and destination and identify who is speaking. A reaction tied to a move expires when the revision or candidate changes. Keep recommendations about where to move out of dialogue.
3. Present **Play move** without requiring a provider reply. Show a promotion picker with four roles if the move reaches the last rank. The player can hear an order separately from its execution. A refused order is audible before a board change. Show a committed move after the local match authority accepts the final legal UCI move.
4. Render movement and capture from the confirmed event. Show the next turn and clock at confirmation. Offer **Skip animation** during playback and reduced motion in settings.
5. Allow the player to select another piece, dismiss a preview, mute sound, or open the flat board without submitting a move. Respect the approved clock policy in [D9](decisions.md#open-choices).

A refusal can be expressed before commitment. The first override trial offers **Insist** and applies a trust penalty on commit, with partial recovery if the move is later proven good. A commander can also accept a bargain about whom to risk. The agreed move triggers the main trust effects, and a later capture supplies a second reaction. [Resistance and trust](piece-progression.md#resistance-gradient), [bargains and allegiances](allegiances.md).

### Opposing turns

Show the engine turn and its selected difficulty. The commander calls a piece and destination. The piece can agree, plead, or refuse. Other pieces can respond. If a piece refuses, the first playtest randomly selects whether the commander insists or chooses another legal move. Mark a replacement as a new order and animate the actual committed move.

In a fixture, the opposing commander sends a knight to f6. The knight replies, “I'd rather stay here, if it's all the same.” An ally mutters, “Oh, for pity's sake.” The commander insists or calls a new order. The board changes only when the selected legal move commits. [Opponent turn behavior](engine-opponent.md#what-the-player-hears)

### Inspect and talk

From the angled board, rotate and zoom freely or use **Inspect piece** to get close to a friendly piece. Talk on either turn during the match. Offer quick choices, typed replies, and opt-in open mic. Example conversation actions include **Encourage**, **Ask what's wrong**, **Consider bargain**, and **Insist**. These social interactions can affect working mood or a proposed bargain. The chess clock and turn continue by their match rules while the player talks.

Show the selected speaker, text entry, caption, and mic state. Offer conversation-scoped and match-wide listening with a clearly labeled mute control. Switching speaker or closing a scoped session retires stale audio and captions. A spoken order creates a move draft with origin, destination, and promotion if needed. Show a board confirmation and require the player's confirmation on their own turn. A spoken or typed conversation alone cannot submit a move.

### Voice and inference settings

Let players choose Local, Cloud, or Hybrid at setup and change the profile any time. Show model installation and selection, stage location, microphone processing, availability, estimated usage, and required setup before activating each stage. Default transcription to the player's machine, with a cloud option. Captions remain usable while models load. Identify the speaker and side on each caption. Keep private conversations with friendly pieces out of the opponent's reaction inputs. [AI and voice integrations](ai-and-voice.md)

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
| Engine still searching or unavailable | Show the current status. Allow retry or return to Play with the current position saved. |
| Resume or stale engine reply | Restore the saved position and current turn. Discard obsolete pending replies. |
| Check or illegal move | Show check in the turn status. Disabled squares stay disabled during dialogue and animation. |
| Pending, expired, or unavailable reaction | The legal move remains playable. Clear stale captions and stop stale audio. |
| Motion disabled or model unavailable | Show the latest board and capture record. Keep the board operable. |
| Game over | Show result and reason. Rating and piece analysis can show separate pending states. |
| Opposing order refused | Show the refusal and the commander's insistence or replacement order. Keep the board at the last committed position until the move executes. |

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

Personal rating belongs on the local profile and in match review. The roster menu shows piece trust, statistics, and recent reasons. Players can edit a piece's name and voice. Learned personality remains read-only.

## UX acceptance fixtures

- A player can move and finish the same position in flat and angled views, with audio and motion disabled.
- A pinned piece still exposes its dashed previews. Selecting a dashed square sends no move request.
- Two low-trust pieces can react differently to the same candidate because their visible traits differ. Both controlled trials produce the same legal move and board when the player confirms it.
- An assessed sacrifice and an unassessed capture appear differently in the piece history.
- A player can start at either fixture difficulty, save during an opposing turn, and resume the same board and opponent policy.
- A match result is visible while rating settlement or piece assessment is pending. An Obliviate result still shows a personal rating receipt and explains why the roster gained no lifetime stats.
