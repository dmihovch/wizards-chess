package client

import "core:fmt"
import "core:strings"
import "../shared/chess"
import "../shared/match_contract"

CAPTION_SECONDS :: f32(1.8)
MAX_CAPTION_SECONDS :: f32(3.4)
CAPTION_BYTES_PER_SECOND :: f32(18)

Opponent_Exchange :: struct {
	lines: [5][128]byte,
	durations: [5]f32,
	count: int,
	elapsed: f32,
}

opponent_line_index :: proc(exchange: ^Opponent_Exchange) -> int {
	boundary: f32
	for duration, index in exchange.durations[:exchange.count] {
		boundary += duration
		if exchange.elapsed < boundary do return index
	}
	return exchange.count
}

opponent_exchange_duration :: proc(exchange: ^Opponent_Exchange) -> f32 {
	duration: f32
	for line in exchange.durations[:exchange.count] do duration += line
	return duration
}

opponent_captions :: proc(game: ^chess.Game, order: match_contract.Opponent_Order,
                          history: []match_contract.Opponent_Order, match_seed: u64) -> Opponent_Exchange {
	position := &game.position
	origins := match_contract.piece_origins(game.moves[:])
	candidate := order.candidate
	name := opponent_name(origins[candidate.from])
	exchange: Opponent_Exchange
	voice := temperament(origins[candidate.from], match_seed)
	recent_refusal := len(history) > 1 && history[len(history) - 2].response == .Refuse
	write_order_caption(&exchange, position, &origins, candidate, "Commander")
	switch order.response {
	case .Accept:
		response := assent_line(voice)
		if recent_refusal && voice == .Brisk do response = "This one is mine, Commander."
		add_caption(&exchange, "%s: %s", name, response)
	case .Plead:
		if chess.is_in_check(position, position.turn) {
			add_caption(&exchange, "%s: Mind the king. I'll make what cover I can.", name)
		} else if voice == .Wary {
			add_caption(&exchange, "%s: I shall go. Keep a watch behind me.", name)
		} else if len(game.moves) > 0 && game.moves[len(game.moves) - 1].captured.kind != .Empty {
			add_caption(&exchange, "%s: First my neighbour, now me? Very well.", name)
		} else {
			add_caption(&exchange, "%s: Keep an eye on me, would you? Here goes.", name)
		}
	case .Refuse:
		refusal := "Beg pardon, Commander. I'm staying here."
		if voice == .Brisk do refusal = "I know my duty. That square is too much."
		if voice == .Dry do refusal = "A splendid plan, if I wished to be taken."
		add_caption(&exchange, "%s: %s", name, refusal)
		if ally := closest_ally(position, candidate.from); ally != chess.NO_SQUARE {
			add_caption(&exchange, "%s: We can settle this after the battle.", opponent_name(origins[ally]))
		}
		if order.chosen == candidate {
			write_order_caption(&exchange, position, &origins, candidate, "Commander insists")
		} else {
			write_order_caption(&exchange, position, &origins, order.chosen, "Commander changes orders")
		}
		chosen_origin := origins[order.chosen.from]
		add_caption(&exchange, "%s: %s", opponent_name(chosen_origin), assent_line(temperament(chosen_origin, match_seed)))
	}
	return exchange
}

@(private)
Temperament :: enum u8 { Brisk, Wary, Dry }

@(private)
temperament :: proc(origin: chess.Square, seed: u64) -> Temperament {
	return Temperament((u64(origin) * 11 + seed % 3) % 3)
}

@(private)
assent_line :: proc(voice: Temperament) -> string {
	switch voice {
	case .Brisk: return "At once, Commander."
	case .Wary: return "Right you are. Steady now."
	case .Dry: return "Well then. Kindly mind my place."
	}
	return ""
}

@(private)
write_order_caption :: proc(exchange: ^Opponent_Exchange, position: ^chess.Position,
                            origins: ^[64]chess.Square, move: chess.Move, speaker: string) {
	piece := position.board[move.from]
	destination := chess.square_name(move.to)
	if move.promotion != .Empty {
		add_caption(exchange, "%s: %s, %s to %s. Take the rank of %s.",
			speaker, opponent_name(origins[move.from]), piece_role_name(piece.kind), string(destination[:]), piece_role_name(move.promotion))
	} else {
		add_caption(exchange, "%s: %s, %s to %s.", speaker, opponent_name(origins[move.from]),
			piece_role_name(piece.kind), string(destination[:]))
	}
}

piece_role_name :: proc(kind: chess.Kind) -> string {
	roles := [chess.Kind]string{
		.Empty = "", .Pawn = "pawn", .Knight = "knight", .Bishop = "bishop",
		.Rook = "rook", .Queen = "queen", .King = "king",
	}
	return roles[kind]
}

@(private)
add_caption :: proc(exchange: ^Opponent_Exchange, format: string, arguments: ..any) {
	line := &exchange.lines[exchange.count]
	written := fmt.bprintf(line[:len(line)-1], format, ..arguments)
	// Caption timing is independent of synthesis and audio device availability.
	spoken_text := written
	if _, separator, remainder := strings.partition(written, ": "); separator != "" do spoken_text = remainder
	exchange.durations[exchange.count] = clamp(f32(len(spoken_text)) / CAPTION_BYTES_PER_SECOND, CAPTION_SECONDS, MAX_CAPTION_SECONDS)
	exchange.count += 1
}

@(private)
opponent_name :: proc(origin: chess.Square) -> string {
	names := [2][8]string{
		{"Tarn", "Pip", "Mallow", "Flint", "Wick", "Plover", "Cinder", "Bram"},
		{"Latch", "Vell", "Quill", "Sable", "Alder", "Sedge", "Thimble", "Toll"},
	}
	rank := chess.rank_of(origin)
	row := 1 if rank == 0 || rank == 7 else 0
	return names[row][chess.file_of(origin)]
}

@(private)
closest_ally :: proc(position: ^chess.Position, origin: chess.Square) -> chess.Square {
	closest := chess.NO_SQUARE
	shortest := 0
	for piece, index in position.board {
		square := chess.Square(index)
		if piece.kind == .Empty || piece.side != position.turn || square == origin do continue
		distance := abs(chess.file_of(origin) - chess.file_of(square)) + abs(chess.rank_of(origin) - chess.rank_of(square))
		if closest == chess.NO_SQUARE || distance < shortest {
			closest, shortest = square, distance
		}
	}
	return closest
}
