package voice_contract

import "core:strings"
import "../chess"

MAX_SPOKEN_ORDER_BYTES :: 128

// Both recognizer output and transcript fixtures use this grammar.
SPOKEN_ORDER_GRAMMAR :: cstring(`#JSGF V1.0;
grammar wizards;
public <order> = move [<square>] to <square> [promote to <promotion>];
<square> = <file> <rank>;
<file> = alpha | bravo | charlie | delta | echo | foxtrot | golf | hotel;
<rank> = one | two | three | four | five | six | seven | eight;
<promotion> = queen | rook | bishop | knight;`)

parse_spoken_order :: proc(text: string, selected_source: chess.Square) -> (chess.Move, bool) {
	if len(text) > MAX_SPOKEN_ORDER_BYTES do return {}, false
	lower := strings.to_lower(strings.trim_space(text), context.temp_allocator)
	if strings.has_suffix(lower, ".") do lower = lower[:len(lower) - 1]
	words := strings.fields(lower, context.temp_allocator)
	if len(words) == 0 || words[0] != "move" do return {}, false

	source := selected_source
	index := 1
	if index < len(words) && words[index] != "to" {
		square, width := spoken_square(words[index:])
		if width == 0 do return {}, false
		source = square
		index += width
	}
	if !chess.is_valid_square(source) || index >= len(words) || words[index] != "to" do return {}, false
	index += 1
	target, width := spoken_square(words[index:])
	if width == 0 do return {}, false
	index += width

	move := chess.Move{from = source, to = target}
	if index < len(words) {
		if len(words) - index != 3 || words[index] != "promote" || words[index + 1] != "to" do return {}, false
		switch words[index + 2] {
		case "queen": move.promotion = .Queen
		case "rook": move.promotion = .Rook
		case "bishop": move.promotion = .Bishop
		case "knight": move.promotion = .Knight
		case: return {}, false
		}
	}
	return move, true
}

@(private)
spoken_square :: proc(words: []string) -> (chess.Square, int) {
	if len(words) == 0 do return chess.NO_SQUARE, 0
	if square, parsed := chess.parse_square(words[0]); parsed do return square, 1
	if len(words) < 2 do return chess.NO_SQUARE, 0

	files := [?]string{"alpha", "bravo", "charlie", "delta", "echo", "foxtrot", "golf", "hotel"}
	ranks := [?]string{"one", "two", "three", "four", "five", "six", "seven", "eight"}
	file_index, rank_index := -1, -1
	for file, index in files {
		if words[0] == file || (len(words[0]) == 1 && words[0][0] == 'a' + byte(index)) do file_index = index
	}
	for rank, index in ranks {
		if words[1] == rank || (len(words[1]) == 1 && words[1][0] == '1' + byte(index)) do rank_index = index
	}
	if file_index < 0 || rank_index < 0 do return chess.NO_SQUARE, 0
	return chess.square_at(file_index, rank_index), 2
}
