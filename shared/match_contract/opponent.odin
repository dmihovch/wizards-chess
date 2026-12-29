package match_contract

import "core:math/rand"
import "../chess"

OPPONENT_POLICY_VERSION :: Policy_Version(1)

Opponent_Response :: enum u8 { Accept, Plead, Refuse }

// Ply identifies the position before the order. Equal moves after a refusal mean insistence.
Opponent_Order :: struct {
	ply: int,
	candidate, chosen: chess.Move,
	response: Opponent_Response,
}

resolve_opponent_order :: proc(position: ^chess.Position, candidate: chess.Move, seed: u64, ply: int) -> Opponent_Order {
	// Each ply has an independent trial. Searching again or replaying captions consumes no match randomness.
	random_state := rand.create_u64(seed + u64(ply))
	random := rand.default_random_generator(&random_state)
	order := Opponent_Order{ply = ply, candidate = candidate, chosen = candidate}
	switch rand.int_max(8, random) {
	case 0:
		order.response = .Refuse
		if rand.int_max(2, random) == 0 {
			cursor: chess.Move_Cursor
			alternatives := 0
			for move, found := chess.next_legal_move(position, &cursor); found;
			    move, found = chess.next_legal_move(position, &cursor) {
				if move == candidate do continue
				// Reservoir sampling keeps every legal alternative equally likely.
				alternatives += 1
				if rand.int_max(alternatives, random) == 0 do order.chosen = move
			}
		}
	case 1, 2:
		order.response = .Plead
	}
	return order
}

is_valid_opponent_order :: proc(position: ^chess.Position, order: Opponent_Order) -> bool {
	if !chess.is_legal(position, order.candidate) do return false
	switch order.response {
	case .Accept, .Plead: return order.chosen == order.candidate
	case .Refuse: return order.chosen == order.candidate || chess.is_legal(position, order.chosen)
	}
	return false
}

// The original square is a stable piece identity within a game started from the standard position.
piece_origins :: proc(moves: []chess.Receipt) -> [64]chess.Square {
	origins := starting_piece_origins()
	for receipt in moves do update_piece_origins(&origins, receipt)
	return origins
}

starting_piece_origins :: proc() -> [64]chess.Square {
	start := chess.starting_position()
	origins: [64]chess.Square
	for piece, index in start.board {
		origins[index] = chess.Square(index) if piece.kind != .Empty else chess.NO_SQUARE
	}
	return origins
}

update_piece_origins :: proc(origins: ^[64]chess.Square, receipt: chess.Receipt) {
	move := receipt.move
	mover := origins[move.from]
	origins[receipt.captured_at] = chess.NO_SQUARE
	origins[move.from] = chess.NO_SQUARE
	origins[move.to] = mover
	if rook, castled := receipt.rook_move.?; castled {
		origins[rook.to] = origins[rook.from]
		origins[rook.from] = chess.NO_SQUARE
	}
}
