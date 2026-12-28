# Product decisions

## Confirmed direction

- Use an angled Raylib 3D board in a native Odin desktop app. Use an authoritative Odin server and shared chess rules. Target Windows and Linux first, then macOS.
- Provide a **My pieces** screen with each piece's trust score, captures made, times captured, good moves, blunders, reasons for changing trust, and learned personality.
- Add native friends and player challenges. Players find each other by username, accept a friendship, then challenge.
- Keep chess analysis, dialogue generation, and speech behind replaceable adapters.
- Keep one persistent roster per player across games and colors.
- Start play with an angled camera. Allow free rotation and zoom, an optional capture close-up, and close inspection of a piece for conversation.
- Allow quick actions, typed conversation and negotiation, and opt-in open mic on either turn during a match. Offer conversation-scoped and match-wide mic modes with a visible listening state and mute. Spoken move orders require on-screen confirmation. Hype and persuasion affect reactions or mood in playtests.
- Rate all played Wizards Chess matches with a valid result, including friend challenges and engine opponents in the same pool. There is one game experience with talking pieces. Their lines express self-preservation and trust in their commander. They do not provide live chess advice.
- Explore how distrustful pieces object, bargain, or refuse. The first override trial preserves the legal move and applies a trust cost for overruling an objection. A hard veto remains open for playtesting and requires an explicit decision before it can affect legal options.
- Seed stronger initial affinity for pawns together, bishops and knights together, and rooks, queens, and kings together. Strong friendships can grow across groups. Committing a bargained move triggers the main trust effects. A later capture supplies a second reaction. Overruling an objection costs trust, and verified success restores some of it. Keep development knobs configurable and player editing limited to name and voice.
- Let each player choose **Obliviate** before a match. It skips that roster’s lifetime piece stats and progression and keeps the match and Elo. The other roster follows its own setting. Owners and accepted friends can view pieces and trust scores.
- Prioritize streaming British English voices with a magical register. Offer Local, Cloud, and Hybrid inference. Include CPU Kokoro as a local TTS candidate. Use an RTX 3070 with 8 GB of VRAM as the first local GPU benchmark. Support owner recordings and authorized shared dialogue relay. Let the player pick an inference profile during setup and change it at any time.
- Organize implementation into parallel workstreams with shared contracts and integration gates.

## Open choices

The prototype column describes reversible experiments or fixture settings. It does not select launch behavior. A gate can close without a decision when the affected feature stays disabled and the gate records the exception.

| Decision | Choices for the owner | Prototype path | Required before |
| --- | --- | --- | --- |
| **D1. Resistance to a legal move** | How strong a refusal can be, how often it appears, and when an override requires confirmation | Try an objection or bargain with an override penalty. Keep the legal move available. Compare with a nonblocking objection. | Gate 3 player-facing resistance |
| **D4. Camera implementation** | Projection, default angle, focus distance, touch gestures, and optional automatic capture framing | Compare orthographic and perspective with orbit/zoom, an optional capture close-up, and a return-to-board shortcut | Gate 3 angled-board rollout |
| **D5. Conversation edges** | Whether to support captured pieces still in the match presentation, and how free text maps to social actions | Either-turn quick, typed, and voice conversation with an on-board friendly piece. Spoken orders go to board confirmation. | Gate 3 dialogue rollout |
| **D6. Invites alongside friends** | Where existing matches and invites belong in the release UI | Native challenges require accepted friendship. Preserve existing match IDs and keep match codes for development. | Gate 2 native challenge rollout |
| **D7. Progression history** | Whether to backfill old games and show analysis coverage for replay. New matches teach the roster unless its player chose Obliviate before play. | Keep historical games viewable and use explicit piece bindings for any future backfill. | Gate 2 persisted progress |
| **D8. Roster visibility details** | Which detailed move assessments, allegiance history, and reason entries friends can see beyond the approved piece and trust overview | Owner and accepted friends can read the piece and trust overview. Owners edit only name and voice. Keep detailed evidence owner-visible until more is approved. | Gate 2 roster editor |
| **D9. Match settings** | Which time controls to offer and how the clock behaves during objections | Use current untimed fixtures and a deterministic test clock for proposed timed matches. Keep the announced setting fixed per match. | Gate 3 timed release |
| **D10. Providers and budget** | First models and providers, spending ceiling, latency targets and additional shared reactions | Compare Local, Cloud and Hybrid against the same streamed captions, owner recordings, and public/private fixtures. | Gate 3 paid providers and shared audio |
| **D11. Art and device targets** | First asset format to author, minimum Windows and Linux hardware, and tolerance for optional capture presentation | Measure the native Raylib scene with supplied GLBs and local inference load | Gate 3 asset release |
| **D12. Trust calibration** | Weight of wins versus individual decisions, recovery from low trust, and visibility of scores and modifiers | Run the same recorded games through multiple versioned rule sets and compare evidence | Gate 3 progression tuning |
| **D13. Bargain weights** | Which friends react toward the commander and betrayer, how much trust shifts at each stage, and how much a successful override restores | Apply the main effect on commitment, a second effect on actual capture, and partial recovery when assessment validates the overridden move. | Gate 3 bargain effects |
| **D14. Evolving allegiance weights** | Whether friendship requires mutual trust, how quickly it changes, and how far group reactions spread | Use stronger initial affinities within groups and allow strong cross-group ties. Compare several growth and reconciliation profiles. | Gate 3 friendship evolution |
| **D15. Engine calibration** | Fixed or evolving bot ratings, difficulty choices, and engine disconnect outcomes | Engine opponents share the human pool. Simulate fixed and evolving ratings under named skill profiles before shipping. | Gate 3 rated engine play |
| **D17. Identity integration** | Managed provider selection, migration collision handling, and recovery for historical unlinked accounts | Provider simulator and stable subject mapping for Google, GitHub and Discord, with a Steam adapter contract | Gate 2 release sign-in and migration |
| **D16. Microphone implementation** | Cloud transcription consent flow, transcript retention, uncertain-word handling, and device support | Offer both requested listening windows. Start with fixtures that show mic state, mute, and on-screen confirmation for move orders. | Gate 3 live microphone rollout |

## Recorded direction

| Topic | Owner direction |
| --- | --- |
| **D2. Rating** | Every played Wizards Chess game with a valid result counts toward Elo. Friend challenges and engine opponents are included in the same pool. The game has one talking-piece experience. |
| **D3. Roster** | A player has one persistent roster across games and colors. |
| **D4. Camera** | Angled default view with free rotate and zoom and optional capture close-up. A player can get close to a piece and talk to it. |
| **D5 and D16. Conversation** | Quick actions, typed and spoken negotiation, and open mic on either turn during the match. Offer both listening windows and confirm spoken moves on screen. Default speech transcription to Local and allow players to choose Cloud. |
| **D6. Friends** | Find by username, accept a friend request, then challenge. |
| **D1. First playtest** | Permit an override of an objection or bargain and test further loss of trust. Keep stronger refusals open for playtesting. |
| **D13 and D14. Social simulation** | Bargain effects begin at committed agreement and react again on capture. Overruling costs trust with partial recovery for a good move. Strong cross-group ties can grow from stronger within-group starting affinities. |
| **Obliviate. Roster memory** | Each player chooses before play. Their roster skips lifetime stats and progression for that game. Match history and Elo are preserved. |
| **Visibility and editing** | Owner and accepted friends see pieces and trust scores. Players can edit their own pieces' names and voices. Personality is learned in play. |
| **Voice priority** | Live streaming British voices first, with support for owner-recorded audio. Local inference relays text and compressed audio for authorized shared lines. |
| **Shared dialogue** | Opponents can hear formal objections, bargains, and the ordered piece and destination when the player locks in a move, even if the piece never executes it. |
| **Native release** | Odin client and authoritative server, Raylib rendering, Windows and Linux first, then macOS. Managed sign-in for Google, GitHub and Discord, with Steam as the primary distribution target. Preserve prior accounts and saved games through migration. |

## Decision record

For an accepted choice, record its ID, date, owner, decision, affected spec, and acceptance fixture here. Update the authoritative spec and any affected contract together. Record changes to already released behavior as a new version with rollout rules for existing games and roster history.
