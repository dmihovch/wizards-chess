package chess

ENGINE_MATE_SCORE :: 100_000
ENGINE_NODE_BUDGET :: 12_000
ENGINE_MAX_DEPTH :: 3

engine_move :: proc(position: ^Position, depth: int) -> (Move, bool) {
	best, valid := first_legal_move(position)
	if !valid do return {}, false
	remaining := ENGINE_NODE_BUDGET
	for plies in 1..=clamp(depth, 1, ENGINE_MAX_DEPTH) {
		_, candidate, completed := engine_search(position, plies, 0, -ENGINE_MATE_SCORE, ENGINE_MATE_SCORE, &remaining)
		if !completed do break
		best = candidate
	}
	return best, true
}

// A legal alternative is safe here if no reply can deliver immediate checkmate.
avoids_mate_in_one :: proc(position: ^Position, alternative: Move) -> bool {
	if !is_legal(position, alternative) do return false
	next := position^
	apply_unchecked(&next, alternative)
	cursor: Move_Cursor
	for reply, found := next_legal_move(&next, &cursor); found; reply, found = next_legal_move(&next, &cursor) {
		after_reply := next
		apply_unchecked(&after_reply, reply)
		if is_in_check(&after_reply, after_reply.turn) {
			if _, has_escape := first_legal_move(&after_reply); !has_escape do return false
		}
	}
	return true
}

@(private)
engine_search :: proc(position: ^Position, depth, ply, alpha, beta: int, remaining: ^int) -> (int, Move, bool) {
	if remaining^ <= 0 do return 0, {}, false
	remaining^ -= 1

	cursor: Move_Cursor
	move, available := next_legal_move(position, &cursor)
	if !available {
		score := -ENGINE_MATE_SCORE + ply if is_in_check(position, position.turn) else 0
		return score, {}, true
	}
	if ply > 0 && (position.half_moves >= 150 || is_insufficient_material(position)) do return 0, {}, true
	if depth == 0 do return engine_evaluate(position), {}, true

	best_score := -ENGINE_MATE_SCORE
	best := move
	lower := alpha
	for available {
		next := position^
		apply_unchecked(&next, move)
		score, _, completed := engine_search(&next, depth - 1, ply + 1, -beta, -lower, remaining)
		if !completed do return 0, {}, false
		score = -score
		if score > best_score {
			best_score, best = score, move
		}
		lower = max(lower, score)
		if lower >= beta do break
		move, available = next_legal_move(position, &cursor)
	}
	return best_score, best, true
}

@(private)
engine_evaluate :: proc(position: ^Position) -> int {
	values := [Kind]int{.Empty = 0, .King = 0, .Pawn = 100, .Knight = 320, .Bishop = 330, .Rook = 500, .Queen = 900}
	score := 0
	for piece, index in position.board {
		if piece.kind == .Empty do continue
		value := values[piece.kind]
		if piece.kind == .Pawn {
			advance := abs(rank_of(Square(index)) - home_rank(piece.side))
			value += 4 * advance
		}
		if piece.kind == .Knight || piece.kind == .Bishop {
			square := Square(index)
			value += 14 - abs(2 * file_of(square) - 7) - abs(2 * rank_of(square) - 7)
		}
		score += value if piece.side == position.turn else -value
	}
	return score
}
