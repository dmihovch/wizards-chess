package chess

Outcome :: enum u8 {
	Playing, White_Mates, Black_Mates, Stalemate, Insufficient_Material,
	Threefold_Repetition, Fifty_Move_Rule, Fivefold_Repetition, Seventy_Five_Move_Rule,
}

Receipt :: struct {
	move: Move,
	piece, captured: Piece,
	captured_at: Square,
	rook_move: Maybe(Move),
}

Game :: struct {
	position: Position,
	outcome: Outcome,
	moves: [dynamic]Receipt,
	positions: [dynamic]Position,
}

new_game :: proc() -> Game {
	game := Game{position = starting_position()}
	append(&game.positions, repetition_position(&game.position))
	return game
}

destroy_game :: proc(game: ^Game) {
	delete(game.moves)
	delete(game.positions)
	game^ = {}
}

play :: proc(game: ^Game, move: Move) -> bool {
	if game.outcome != .Playing || !is_legal(&game.position, move) do return false
	captured_at := capture_square(&game.position, move)
	piece := game.position.board[move.from]
	receipt := Receipt{move, piece, game.position.board[captured_at], captured_at, castling_rook_move(piece, move)}
	apply_unchecked(&game.position, move)
	append(&game.moves, receipt)
	append(&game.positions, repetition_position(&game.position))
	game.outcome = position_outcome(game)
	return true
}

position_outcome :: proc(game: ^Game) -> Outcome {
	_, has_move := first_legal_move(&game.position)
	if !has_move {
		if !is_in_check(&game.position, game.position.turn) do return .Stalemate
		return .White_Mates if game.position.turn == .Black else .Black_Mates
	}
	if is_insufficient_material(&game.position) do return .Insufficient_Material
	if game.position.half_moves >= 150 do return .Seventy_Five_Move_Rule
	if repetition_count(game) >= 5 do return .Fivefold_Repetition
	return .Playing
}

claim_draw :: proc(game: ^Game, reason: Outcome) -> bool {
	if !can_claim(game, reason) do return false
	game.outcome = reason
	return true
}

can_claim :: proc(game: ^Game, reason: Outcome) -> bool {
	if game.outcome != .Playing do return false
	#partial switch reason {
	case .Threefold_Repetition: return repetition_count(game) >= 3
	case .Fifty_Move_Rule: return game.position.half_moves >= 100
	case: return false
	}
}

repetition_count :: proc(game: ^Game) -> int {
	current := repetition_position(&game.position)
	count := 0
	for position in game.positions {
		if position == current do count += 1
	}
	return count
}

is_insufficient_material :: proc(position: ^Position) -> bool {
	knights, bishops := 0, 0
	bishop_color := -1
	for piece, index in position.board {
		switch piece.kind {
		case .Pawn, .Rook, .Queen: return false
		case .Knight: knights += 1
		case .Bishop:
			bishops += 1
			color := (file_of(Square(index)) + rank_of(Square(index))) % 2
			if bishop_color != -1 && color != bishop_color do return false
			bishop_color = color
		case .Empty, .King:
		}
	}
	return knights + bishops <= 1 || knights == 0
}
