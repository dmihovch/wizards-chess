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

### Desktop prototype

The personal rating starts at 1200 with K of 32. Version 1 uses provisional anchors of 650 on Easy, 1200 on Medium, and 1500 on Hard. Rating receipts store hundredths of a point, the fixed anchor, and the score used in the calculation.

Each adjacent pair played 24 games across 12 seeded four-ply openings with colors swapped. Openings sampled uniformly from legal moves with Odin's default generator initialized with seeds 1 through 12. Both sides used the built-in node cap and opponent policy version 1. The turn policy used `4099 * opening_seed + 8191 * side` as its match seed, with White as 0 and Black as 1. Medium scored 23 wins and one draw against Easy. Hard scored 19 wins, two losses, and three draws against Medium.

The prototype adds half a point and one game to each sample before converting the score to an Elo difference. The rounded differences set the anchor spacing around Medium. An absolute rating scale requires games against a reference pool.

Reproduce the 96-game comparison with `odin run tools/calibrate -o:speed`. Across the 48 policy-enabled games, 383 of 2,927 orders drew a refusal and 164 were replaced. With refusal policy disabled, Medium scored 20 wins and four draws against Easy. Hard scored 18 wins, one loss, and five draws against Medium.

## Settlement

- Use the final result from the local match authority. A canceled game, interrupted search, or unavailable engine produces no rating receipt until the game reaches an adjudicated result.
- Settle once per match and human profile. Store the engine anchor, both effective rating inputs, score, model version, and before and after values together. Resume from the saved receipt after restart or replay.
- Keep rating independent of trust and piece statistics. Obliviate skips lifetime roster writes and retains the match, result, and any eligible rating change.
- Store and display completed results by difficulty. Present the result while a rating update or tactical assessment is pending. Earlier development replays retain their historical record and have no automatic rating backfill.
- Calibrate using games with the complete opponent turn policy enabled. Verify that using recordings, cloud voices, local synthesis, captions or mute leaves the same chess outcome and rating receipt for identical committed events.
