package match_contract

import "core:math"
import "../chess"

PERSONAL_RATING_VERSION :: Policy_Version(1)
RATING_SCALE :: 100
INITIAL_RATING :: 1200 * RATING_SCALE
RATING_K_FACTOR :: 32

// Store ratings in hundredths so a receipt can be replayed without accumulating float rounding.
Personal_Rating_Receipt :: struct {
	version: Policy_Version,
	before, after, anchor: i32,
	score: f64,
}

personal_rating_receipt :: proc(before, anchor: i32, outcome: chess.Outcome, human_side: chess.Side) -> Personal_Rating_Receipt {
	score := 0.5
	if outcome == .White_Mates || outcome == .Black_Mates {
		winner := chess.Side.White if outcome == .White_Mates else chess.Side.Black
		score = 1 if winner == human_side else 0
	}
	expected := 1 / (1 + math.pow(f64(10), (f64(anchor) - f64(before)) / (400 * RATING_SCALE)))
	delta := i32(math.round(RATING_K_FACTOR * RATING_SCALE * (score - expected)))
	return {PERSONAL_RATING_VERSION, before, before + delta, anchor, score}
}
