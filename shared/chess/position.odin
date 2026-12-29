package chess

Side :: enum u8 { White, Black }
Kind :: enum u8 { Empty, Pawn, Knight, Bishop, Rook, Queen, King }

Piece :: struct {
	kind: Kind,
	side: Side,
}

Square :: distinct i8
NO_SQUARE :: Square(-1)
Move :: struct {
	from, to: Square,
	promotion: Kind,
}

Castle_Right :: enum u8 { White_Queen, White_King, Black_Queen, Black_King }
Castle_Rights :: bit_set[Castle_Right; u8]

Position :: struct {
	board: [64]Piece,
	turn: Side,
	castling: Castle_Rights,
	en_passant: Square,
	half_moves: int,
}

PROMOTIONS :: [?]Kind{.Queen, .Rook, .Bishop, .Knight}

starting_position :: proc() -> Position {
	position := Position{
		castling = {.White_Queen, .White_King, .Black_Queen, .Black_King},
		en_passant = NO_SQUARE,
	}
	back_rank := [?]Kind{.Rook, .Knight, .Bishop, .Queen, .King, .Bishop, .Knight, .Rook}
	for kind, file in back_rank {
		position.board[file] = {kind, .White}
		position.board[8 + file] = {.Pawn, .White}
		position.board[48 + file] = {.Pawn, .Black}
		position.board[56 + file] = {kind, .Black}
	}
	return position
}

opponent :: proc(side: Side) -> Side {
	return .Black if side == .White else .White
}

square_at :: proc(file, rank: int) -> Square {
	return Square(rank * 8 + file)
}

file_of :: proc(square: Square) -> int { return int(square) % 8 }
rank_of :: proc(square: Square) -> int { return int(square) / 8 }
is_valid_square :: proc(square: Square) -> bool { return 0 <= square && square < 64 }

square_name :: proc(square: Square) -> [2]byte {
	return {'a' + byte(file_of(square)), '1' + byte(rank_of(square))}
}

parse_square :: proc(name: string) -> (Square, bool) {
	if len(name) != 2 || name[0] < 'a' || name[0] > 'h' || name[1] < '1' || name[1] > '8' {
		return NO_SQUARE, false
	}
	return square_at(int(name[0] - 'a'), int(name[1] - '1')), true
}

parse_uci :: proc(uci: string) -> (result: Move, ok: bool) {
	if len(uci) != 4 && len(uci) != 5 do return {}, false
	from := parse_square(uci[:2]) or_return
	to := parse_square(uci[2:4]) or_return
	move := Move{from = from, to = to}
	if len(uci) == 5 {
		switch uci[4] {
		case 'q': move.promotion = .Queen
		case 'r': move.promotion = .Rook
		case 'b': move.promotion = .Bishop
		case 'n': move.promotion = .Knight
		case: return {}, false
		}
	}
	return move, true
}

write_uci :: proc(move: Move, output: ^[5]byte) -> string {
	from, to := square_name(move.from), square_name(move.to)
	output[0], output[1], output[2], output[3] = from[0], from[1], to[0], to[1]
	#partial switch move.promotion {
	case .Queen: output[4] = 'q'
	case .Rook: output[4] = 'r'
	case .Bishop: output[4] = 'b'
	case .Knight: output[4] = 'n'
	case: return string(output[:4])
	}
	return string(output[:])
}

home_rank :: proc(side: Side) -> int { return 0 if side == .White else 7 }
pawn_direction :: proc(side: Side) -> int { return 1 if side == .White else -1 }

castle_right :: proc(side: Side, kingside: bool) -> Castle_Right {
	index := 2 * int(side) + int(kingside)
	return Castle_Right(index)
}

clear_path :: proc(position: ^Position, from, to: Square) -> bool {
	file, rank := file_of(from), rank_of(from)
	delta_file := clamp(file_of(to) - file, -1, 1)
	delta_rank := clamp(rank_of(to) - rank, -1, 1)
	for file, rank = file + delta_file, rank + delta_rank;
	    file != file_of(to) || rank != rank_of(to);
	    file, rank = file + delta_file, rank + delta_rank {
		if position.board[square_at(file, rank)].kind != .Empty do return false
	}
	return true
}

attacks :: proc(position: ^Position, from, to: Square) -> bool {
	if from == to do return false
	file_delta := file_of(to) - file_of(from)
	rank_delta := rank_of(to) - rank_of(from)
	file_distance, rank_distance := abs(file_delta), abs(rank_delta)
	diagonal := file_distance == rank_distance
	straight := file_distance == 0 || rank_distance == 0
	piece := position.board[from]
	switch piece.kind {
	case .Pawn: return file_distance == 1 && rank_delta == pawn_direction(piece.side)
	case .Knight: return file_distance * rank_distance == 2
	case .Bishop: return diagonal && clear_path(position, from, to)
	case .Rook: return straight && clear_path(position, from, to)
	case .Queen: return (diagonal || straight) && clear_path(position, from, to)
	case .King: return max(file_distance, rank_distance) == 1
	case .Empty: return false
	}
	return false
}

is_attacked :: proc(position: ^Position, square: Square, by: Side) -> bool {
	for piece, index in position.board {
		if piece.kind != .Empty && piece.side == by && attacks(position, Square(index), square) {
			return true
		}
	}
	return false
}

is_in_check :: proc(position: ^Position, side: Side) -> bool {
	for piece, index in position.board {
		if piece == (Piece{.King, side}) do return is_attacked(position, Square(index), opponent(side))
	}
	return true
}

is_pseudo_legal :: proc(position: ^Position, move: Move) -> bool {
	if !is_valid_square(move.from) || !is_valid_square(move.to) || move.from == move.to do return false
	piece, target := position.board[move.from], position.board[move.to]
	if piece.kind == .Empty || piece.side != position.turn do return false
	if target.kind == .King || (target.kind != .Empty && target.side == piece.side) do return false
	promotes := piece.kind == .Pawn && rank_of(move.to) == home_rank(opponent(piece.side))
	if promotes {
		if move.promotion != .Queen && move.promotion != .Rook && move.promotion != .Bishop && move.promotion != .Knight {
			return false
		}
	} else if move.promotion != .Empty {
		return false
	}

	if piece.kind == .Pawn {
		direction := pawn_direction(piece.side)
		if attacks(position, move.from, move.to) {
			if target.kind != .Empty do return true
			behind := square_at(file_of(move.to), rank_of(move.from))
			return move.to == position.en_passant && position.board[behind] == (Piece{.Pawn, opponent(piece.side)})
		}
		if target.kind != .Empty || file_of(move.from) != file_of(move.to) do return false
		distance := (rank_of(move.to) - rank_of(move.from)) * direction
		if distance == 1 do return true
		return distance == 2 && rank_of(move.from) == home_rank(piece.side) + direction &&
		       position.board[square_at(file_of(move.from), rank_of(move.from) + direction)].kind == .Empty
	}

	rank := home_rank(piece.side)
	if piece.kind == .King && move.from == square_at(4, rank) && rank_of(move.to) == rank &&
	   abs(file_of(move.to) - 4) == 2 {
		kingside := file_of(move.to) == 6
		rook := square_at(7 if kingside else 0, rank)
		return castle_right(piece.side, kingside) in position.castling &&
		       position.board[rook] == (Piece{.Rook, piece.side}) && clear_path(position, move.from, rook)
	}
	return attacks(position, move.from, move.to)
}

capture_square :: proc(position: ^Position, move: Move) -> Square {
	piece := position.board[move.from]
	if piece.kind == .Pawn && move.to == position.en_passant && file_of(move.from) != file_of(move.to) &&
	   position.board[move.to].kind == .Empty {
		return square_at(file_of(move.to), rank_of(move.from))
	}
	return move.to
}

remove_rook_right :: proc(position: ^Position, square: Square, side: Side) {
	if square == square_at(0, home_rank(side)) do position.castling -= {castle_right(side, false)}
	if square == square_at(7, home_rank(side)) do position.castling -= {castle_right(side, true)}
}

@(private)
castling_rook_move :: proc(piece: Piece, move: Move) -> Maybe(Move) {
	if piece.kind != .King || abs(file_of(move.from) - file_of(move.to)) != 2 do return nil
	kingside := file_of(move.to) == 6
	rank := rank_of(move.from)
	return Move{square_at(7 if kingside else 0, rank), square_at(5 if kingside else 3, rank), .Empty}
}

@(private)
apply_unchecked :: proc(position: ^Position, move: Move) {
	piece := position.board[move.from]
	captured_at := capture_square(position, move)
	target := position.board[captured_at]
	if target.kind == .Rook do remove_rook_right(position, captured_at, target.side)
	if piece.kind == .Rook do remove_rook_right(position, move.from, piece.side)
	if piece.kind == .King {
		position.castling -= {castle_right(piece.side, false), castle_right(piece.side, true)}
		if rook, castled := castling_rook_move(piece, move).?; castled {
			position.board[rook.to] = position.board[rook.from]
			position.board[rook.from] = {}
		}
	}
	position.en_passant = NO_SQUARE
	if piece.kind == .Pawn && abs(rank_of(move.to) - rank_of(move.from)) == 2 {
		position.en_passant = square_at(file_of(move.from), (rank_of(move.from) + rank_of(move.to)) / 2)
	}
	position.half_moves += 1
	if piece.kind == .Pawn || target.kind != .Empty do position.half_moves = 0
	position.board[captured_at] = {}
	position.board[move.from] = {}
	if move.promotion != .Empty do piece.kind = move.promotion
	position.board[move.to] = piece
	position.turn = opponent(position.turn)
}

is_legal :: proc(position: ^Position, move: Move) -> bool {
	if !is_pseudo_legal(position, move) do return false
	side := position.turn
	king := position.board[move.from]
	next := position^
	if king.kind == .King && abs(file_of(move.to) - file_of(move.from)) == 2 {
		if is_in_check(position, side) do return false
		transit := square_at((file_of(move.from) + file_of(move.to)) / 2, rank_of(move.from))
		next.board[move.from] = {}
		next.board[transit] = king
		if is_attacked(&next, transit, opponent(side)) do return false
		next = position^
	}
	apply_unchecked(&next, move)
	return !is_in_check(&next, side)
}

preview_position :: proc(position: ^Position, move: Move) -> (Position, bool) {
	if !is_legal(position, move) do return {}, false
	next := position^
	apply_unchecked(&next, move)
	return next, true
}

Move_Cursor :: struct {
	pair, promotion: int,
}

// Start with a zero cursor and keep the position fixed until the cursor is exhausted.
next_legal_move :: proc(position: ^Position, cursor: ^Move_Cursor) -> (Move, bool) {
	promotions := PROMOTIONS
	for cursor.pair < 64 * 64 {
		from := Square(cursor.pair / 64)
		to := Square(cursor.pair % 64)
		piece := position.board[from]
		if piece.kind == .Empty || piece.side != position.turn {
			cursor.pair = (int(from) + 1) * 64
			continue
		}
		move := Move{from = from, to = to}
		promotes := piece.kind == .Pawn && rank_of(to) == home_rank(opponent(piece.side))
		if promotes {
			move.promotion = promotions[cursor.promotion]
			cursor.promotion += 1
			if cursor.promotion == len(PROMOTIONS) {
				cursor.promotion = 0
				cursor.pair += 1
			}
		} else {
			cursor.pair += 1
		}
		if is_legal(position, move) do return move, true
	}
	return {}, false
}

first_legal_move :: proc(position: ^Position) -> (Move, bool) {
	cursor: Move_Cursor
	return next_legal_move(position, &cursor)
}

@(private)
repetition_position :: proc(position: ^Position) -> Position {
	normalized := position^
	normalized.half_moves = 0
	if position.en_passant == NO_SQUARE do return normalized
	for piece, index in position.board {
		if piece == (Piece{.Pawn, position.turn}) && is_legal(position, {Square(index), position.en_passant, .Empty}) {
			return normalized
		}
	}
	normalized.en_passant = NO_SQUARE
	return normalized
}
