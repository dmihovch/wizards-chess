package voice_contract

import "core:testing"
import "../chess"

@(test)
parses_the_whole_spoken_order_with_explicit_promotion :: proc(test: ^testing.T) {
	entry, _ := chess.parse_uci("e2e4")
	orders := [?]string{"move echo two to echo four", "Move E2 to E4.", "move e two to e four"}
	for phrase in orders {
		move, parsed := parse_spoken_order(phrase, chess.NO_SQUARE)
		testing.expect(test, parsed)
		testing.expect_value(test, move, entry)
	}
	move, parsed := parse_spoken_order("move to echo four", entry.from)
	testing.expect(test, parsed)
	testing.expect_value(test, move, entry)

	promotion, _ := chess.parse_uci("h7h8n")
	move, parsed = parse_spoken_order("move hotel seven to hotel eight promote to knight", chess.NO_SQUARE)
	testing.expect(test, parsed)
	testing.expect_value(test, move, promotion)
	invalid := [?]string{"don't move e2 to e4", "move e2 to e4 or e3", "move to e4", "move e2 to echo nine",
		"move e2 to e4 promote to king", "move e2 to e4 now"}
	for phrase in invalid {
		_, parsed = parse_spoken_order(phrase, chess.NO_SQUARE)
		testing.expect(test, !parsed)
	}
}
