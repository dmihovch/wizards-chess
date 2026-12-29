package client

import "core:fmt"
import "../shared/chess"
import "../shared/match_contract"

CAPTION_SECONDS :: f32(1.8)

Opponent_Exchange :: struct {
	lines: [5][128]byte,
	count: int,
	elapsed: f32,
}

opponent_captions :: proc(game: ^chess.Game, order: match_contract.Opponent_Order) -> Opponent_Exchange {
	position := &game.position
	origins := match_contract.piece_origins(game.moves[:])
	candidate := order.candidate
	name := opponent_name(origins[candidate.from])
	exchange: Opponent_Exchange
	options := [?]string{"At once.", "Right you are."}
	voice := int(origins[candidate.from]) % len(options)
	write_order_caption(&exchange, position, &origins, candidate, "Commander")
	switch order.response {
	case .Accept:
		add_caption(&exchange, "%s: %s", name, options[voice])
	case .Plead:
		if chess.is_in_check(position, position.turn) {
			add_caption(&exchange, "%s: Mind the king. I'll make what cover I can.", name)
		} else {
			add_caption(&exchange, "%s: Keep an eye on me, would you? Here goes.", name)
		}
	case .Refuse:
		add_caption(&exchange, "%s: Beg pardon, Commander. I'm staying here.", name)
		if ally := closest_ally(position, candidate.from); ally != chess.NO_SQUARE {
			add_caption(&exchange, "%s: We can settle this after the battle.", opponent_name(origins[ally]))
		}
		if order.chosen == candidate {
			write_order_caption(&exchange, position, &origins, candidate, "Commander insists")
		} else {
			write_order_caption(&exchange, position, &origins, order.chosen, "Commander changes orders")
		}
		chosen_origin := origins[order.chosen.from]
		add_caption(&exchange, "%s: %s", opponent_name(chosen_origin), options[int(chosen_origin) % len(options)])
	}
	return exchange
}

@(private)
write_order_caption :: proc(exchange: ^Opponent_Exchange, position: ^chess.Position,
                            origins: ^[64]chess.Square, move: chess.Move, speaker: string) {
	roles := [chess.Kind]string{
		.Empty = "", .Pawn = "pawn", .Knight = "knight", .Bishop = "bishop",
		.Rook = "rook", .Queen = "queen", .King = "king",
	}
	piece := position.board[move.from]
	destination := chess.square_name(move.to)
	if move.promotion != .Empty {
		add_caption(exchange, "%s: %s, %s to %s. Take the rank of %s.",
			speaker, opponent_name(origins[move.from]), roles[piece.kind], string(destination[:]), roles[move.promotion])
	} else {
		add_caption(exchange, "%s: %s, %s to %s.", speaker, opponent_name(origins[move.from]),
			roles[piece.kind], string(destination[:]))
	}
}

@(private)
add_caption :: proc(exchange: ^Opponent_Exchange, format: string, arguments: ..any) {
	line := &exchange.lines[exchange.count]
	fmt.bprintf(line[:len(line)-1], format, ..arguments)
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
