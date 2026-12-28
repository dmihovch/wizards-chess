# Elo and competitive play

Elo uses eligible wins, draws, and losses within a named pool. Its input includes the players, result, rules version, and each player's current rating in that pool. Piece trust, captures, move grades, dialogue, and provider availability supply no Elo inputs.

## Which games count

All played Wizards Chess games with an adjudicated result count toward Elo, including friend challenges, matches launched by any retained invite flow, and games against engine opponents in the same rating pool. Obliviate does not change rating. The release has one game experience with talking pieces. Their dialogue is a self-preservation and relationship mechanic available to both players.

Existing games keep their history. Retroactive rating requires a separate choice because earlier matches did not record the new match policy, clocks, or rule version. A canceled or expired challenge without a played match supplies no result. Local development runs the rating flow in its own database without modifying online ratings. [D15](decisions.md#open-choices) covers how to calibrate engine ratings within the same pool.

Freeze the rating pool ID, time settings, pairing provenance, and rules version at match creation. Use the same pool for both human and engine opponents. A future public queue is independent of the friend-challenge feature and would use the same game experience and rating rules.

## Rating formula and calibration

For the initial Elo prototype, test the conventional logistic model below. Keep initial rating, K factor, provisional-game policy, display precision, and rounding in versioned configuration. Confirm these with simulated cohorts before publishing a ladder.

```text
expected(A) = 1 / (1 + 10 ^ ((rating(B) - rating(A)) / 400))
score(A) = 1 for win, 0.5 for draw, 0 for loss
ratingAfter(A) = ratingBefore(A) + K(A) * (score(A) - expected(A))
```

For a fixture with 1600 against 1400 and K of 32 for both sides, the expected score of the higher-rated player is about 0.760. A win adds about 7.7 to the 1600 player's rating and subtracts about 7.7 from the 1400 player's rating, before display rounding. Equal-rated players draw with zero change under this fixture. This is an in-app rating scheme. FIDE's published regulations use an expected-score table and their own rating periods and K rules. [FIDE rating regulations](https://handbook.fide.com/chapter/B022024)

Mark provisional ratings explicitly. Show the pool, number of rated games, and whether the displayed value is provisional. Keep full configured precision in the ledger so rounded profile displays cannot cause cumulative drift. A new player or newly qualified pool receives a rating only according to the approved provisional policy.

## Engine opponents in the same pool

Give each engine opponent a stable in-app identity. Record the engine build and announced difficulty before play. Freeze the selected strength through the game. Compare fixed, calibrated engine ratings with engine ratings updated from eligible encounters. Use the shared Elo formula for the human player in both trials, and test whether repeated selection of a difficulty distorts the ladder. Choose a rating anchor and an engine disconnect outcome before release.

## Eligibility and fair play

- Settle only a final authoritative result. Checkmate, approved draws, resignation, and valid time forfeits produce rated results. Define when a pregame cancellation or technical disconnect is a no-result state and how the server reaches an adjudicated result after play begins.
- Live games allow self-preservation, bargaining, and reactions about a piece and its allies. The chess engine may inform private risk categories for that behavior. Do not expose recommended moves, engine rankings, numerical evaluations, or future lines to either player. Enforce visibility on Odin match endpoints, workers, stored results, and the event stream. Reveal tactical assessments after the result in the match and piece review.
- Gate rated matches on audited chess rules and any clocks the release supports. Define color assignment, any increments, start conditions, server time and deadline semantics, simultaneous timeout and move handling, and reconnection policy. Add fixtures for checkmate, stale moves, clock expiry, draw claims, and repeated positions. Track remaining rules gaps in [Chess rules and analysis](../docs/chess-rules.md#rules-baseline).
- Prevent self-matches and duplicate settlement. Since friend games count, test repeated pairings and resignations for rating and trust farming. Record suspicious patterns for review. Get approval before adding automatic exceptions to the all-games-rated rule. Administrative voids require an auditable correction policy rather than silent edits to history.

## Settlement and storage

Write a versioned result receipt from the match finalization transaction. A rating worker consumes eligible receipts in stable finalization order for each pool. Acquire both player rating rows in stable player-ID order in a multi-writer database. SQLite can serialize the entire two-player rating transaction. Compute both changes from the same pre-update pair and publish both entries and both summary changes atomically. Use `(poolId, matchId, playerId)` or a corresponding single receipt key to make retries idempotent.

For first cutover, prepare tests for two games involving the same player completing concurrently. Use the finalization order after restart and retain the ratings used in each result. A stale worker or duplicated delivery cannot quietly overwrite a newer rating. If a rated result is invalidated later, keep the original receipt and make any adjustment a versioned audited write with an approved replay or correction policy.

| Data | Fields |
| --- | --- |
| Pool configuration | Stable ID, initial rating, K policy, provisional policy, effective version |
| Rating summary | Player ID, pool ID, precise current rating, games rated, provisional status, version |
| Player result receipt | Match ID, player and opponent IDs, pool version, both input ratings, expected and actual score, K, before and after, finalized order |
| Ineligible receipt | Match ID, eligibility reason, policy version for affected result displays |

The result screen shows **Rating pending** or a receipt such as **+8 Elo** for a new completed game. Historical matches can show **No rating recorded**. Keep the outcome visible while rating or progression work is pending.
