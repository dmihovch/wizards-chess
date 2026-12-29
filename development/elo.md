# Personal rating

The human player has one personal rating across games against calibrated engine levels. Each finished game records the chosen difficulty, its versioned rating anchor, the rules and opponent policy versions, and the authoritative result. The opponent uses a fixed anchor for that level and version within a match.

## Calibration

Calibrate the opponent as a whole. Measure the installed engine build, search budget, selectable strength parameters, and the effect of refusals that can lead to a random legal replacement. A changed profile or refusal policy needs fresh calibration. Preserve the original anchor for older saves and result receipts. Keep the rating and difficulty visible as distinct values.

For the first rating prototype, compare the conventional logistic Elo model with test cohorts. Keep starting rating, K factor, display precision, rounding, and provisional policy configurable.

```text
expected = 1 / (1 + 10 ^ ((engine_rating - player_rating) / 400))
score = 1 for a win, 0.5 for a draw, 0 for a loss
new_rating = player_rating + K * (score - expected)
```

In a fixture with a player at 1600, an engine anchor at 1400, and K of 32, the expectation is approximately 0.760. A win adds approximately 7.7 rating points before display rounding. [FIDE rating regulations for comparison](https://handbook.fide.com/chapter/B022024)

## Settlement

- Use the final result from the local match authority. A canceled game, interrupted search, or unavailable engine produces no rating receipt until the game reaches an adjudicated result.
- Settle once per match and human profile. Store the engine anchor, both effective rating inputs, score, model version, and before and after values together. Resume from the saved receipt after restart or replay.
- Keep rating independent of trust and piece statistics. Obliviate skips lifetime roster writes and retains the match, result, and any eligible rating change.
- Store and display completed results by difficulty. Present the result while a rating update or tactical assessment is pending. Earlier development replays retain their historical record and have no automatic rating backfill.
- Calibrate using games with the complete opponent turn policy enabled. Verify that using recordings, cloud voices, local synthesis, captions or mute leaves the same chess outcome and rating receipt for identical committed events.
