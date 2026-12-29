# Piece friendships, bargains, and betrayal

Members of the human's persistent roster can form friendships, change allegiances, and react to how their commander treats other pieces. Trust in the commander and trust between pieces are separate. A piece can trust its commander more after being spared while losing standing with its friends for asking someone else to take the risk.

## Starting relationships

Seed loose initial affinity within each proposed group.

| Seed group | Members |
| --- | --- |
| Pawns | All eight pawns |
| Bishops and knights | Both bishops and both knights |
| Rooks and royalty | Both rooks, the queen, and the king |

The one persistent roster plays White or Black. Seed relationships once per stable roster piece ID. Color, match restart, and promotion do not reseed an individual's group relationships. Store an explicit override when an approved authored setting changes the initial affinity for new rosters.

Use directed peer trust for the prototype. For example, a rook may trust a queen more than that queen trusts the rook. A friendship is a relationship state derived from the chosen peer-trust threshold or mutuality rule. Start with affinity values rather than permanent factions. Give stronger affinity to starting groups and allow strong cross-group friendships to develop. [D14](decisions.md#open-choices) covers the relative weights, speed of change, and whether friendship requires mutual trust.

| State | Example | Update boundary |
| --- | --- | --- |
| Commander trust | Knight's trust in its player | Ledgered evidence for that player and piece |
| Peer trust | One pawn's confidence in another pawn | Ledgered relationship event scoped to the roster |
| Group affinity | Seed affinity shared by bishops and knights | Seed configuration and optional authored override |
| Match mood | A bishop is angry after a friend's capture | Temporary match state |
| Bargain | Speaker asks the player to put a different piece at risk | Current match, revision, and explicitly chosen response |

## Bargain flow

1. A piece may object when a valid self-preservation signal indicates serious risk. It may ask for a different named piece to bear the risk. The system selects the identity from deterministic rules and the current position. The piece speaks about itself and its relationships. It does not give the player a recommended square, engine ranking, principal variation, or win estimate.
2. The player can ignore the line, **Insist** on the original legal move in the override trial, or choose to consider the bargain. The app must keep the legal move available and the response reversible before commitment.
3. Record who spoke, the threatened piece, the proposed substitute, the match and revision, and how the player answered. Bind social evidence to the committed action through the proposal ID or a verified match event. Clicking a button, requesting a line twice, or looking at a preview creates no persistent trust change.
4. The committed agreed move raises commander trust with the spared speaker and lowers it with the substitute according to the playtest weights. Capturing the substitute later triggers a distinct second reaction if the capture is attributable to that agreement. Friends on either side can react. Tune positive reactions from friends of the spared piece and negative reactions from friends of the substitute separately. See [D13](decisions.md#open-choices).
5. A piece that puts a friend at risk to save itself can lose peer trust with that friend and with other pieces that consider it a betrayal. Record this in the peer ledger even if the speaker's trust in the commander improved. Add repeat evidence and a threshold so a single small disagreement does not automatically disband a group.

**Override trial.** If the player insists on the original move after a serious objection, record a commander-trust penalty with that piece. Keep this separate from the move's tactical score. Later evidence proving the move was good restores part of the override loss. Cap this recovery below the override penalty and record it separately from tactical credit. The app may portray refusal while allowing insist. A hard veto and a move timer that works differently for low-trust pieces remain playtest questions and require a decision about core match rules. The [resistance gradient](piece-progression.md#resistance-gradient) lists the release gates.

## Attribution and event accounting

- A bargain needs an explicit candidate, offer ID, and an identified substitute. Apply the first effect only when the agreed move is committed. Add the second reaction only on an attributable capture of the substitute. Uncommitted, expired, or superseded offers remain narrative events.
- Store both the committed intention and observed outcome. If the substitute escapes, preserve the commitment effect and omit the capture effect. Choose and test the causal window for matching a later capture to the agreement.
- Snapshot direct friends of affected pieces at the agreed scoring step. Mark each effect by recipient and relation to the event. A recipient may be linked to both affected pieces. Combine and cap effects once. Peer trust changes may affect future events. They do not recursively generate new effects for the same cause.
- Tactical evidence and social evidence can disagree. A sound sacrifice can earn tactical respect while a sacrificed piece or its friends resent how the decision was made. Show both evidence rows in review.
- Deduplicate by match, committed event or bargain ID, recipient type and ID, and policy version. Separate commander and peer effects. Keep a timeline of major relationship changes such as friendship formed, trust damaged, or reconciliation.
- Apply both stages to working trust and relationships in the match so the next reaction can change. Settle lifetime effects only for rosters that remember. Obliviate keeps these effects within the current match. Replaying the same ordered events must recover the same working state after a reconnect.

## Tuning surface

All values should be available to developer playtests behind a versioned configuration. The release configuration can lock values, hide them from players, or show them read-only. Players edit the name and voice of their own pieces. Store configuration versions on matches and evidence so adjusting a knob does not silently recalculate past games.

| Area | Suggested knobs to expose in the playtest tool |
| --- | --- |
| Seed groups | Members, within-group affinity, cross-group baseline, initial peer trust |
| Friendship changes | Formation and loss thresholds, mutuality, decay, reconciliation or recovery rate, cross-group weight, minimum evidence before a new tie |
| Bargain behavior | Allow substituting a named piece, severity threshold, frequency, commitment and capture weights, and the causal window for attribution |
| Commander effects | Override penalty, successful-move offset, spared piece gain, substitute loss, spread to each set of friends, per-event and per-game caps |
| Peer effects | Betrayal weight, loyalty reward, observers affected, forgiveness, trust threshold for future voluntary sacrifices |
| Disclosure | Show or hide friendships, values, changes, specific causes, and read-only personality indicators |

Run the same scripted situation with all social weights disabled, with a single close friend, and with several overlapping friends. Compare the expected chess result, trust ledgers, relationship changes, and captions. Measure how easily a player can recover damaged relationships and whether repeated bargain farming creates implausible allegiances. Provide at least one approved playtest profile where a bishop and knight grow apart and two pieces from different starting groups become close friends.

## Desktop playtest policy

Version 1 seeds directed affinity at 66 within a starting group and 48 across groups, with up to three points of variation by slot. A score of 65 or more qualifies as friendship in that direction. The app freezes the starting scores for each new match. The current Play conversation can also change working mood.

A legal move can draw an objection when the moving piece can be captured immediately. The offer can name a substitute with a legal risky move that leaves the speaker safe. The confirmed bargain gives the spared piece two commander-trust points and costs the substitute two. A capture on the opponent's immediate reply supplies a separate two-point cost for the substitute and follow-up reactions from its friends. An override costs three points. A bounded forced-mate proof can restore one point. Review shows piece-to-player trust and piece-to-piece allegiance as distinct evidence.
