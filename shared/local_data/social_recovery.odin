package local_data

import "../chess"

@(private)
MAX_RECOVERY_POSITIONS :: 1_024
@(private)
MAX_RECOVERY_HISTORY :: 512

@(private)
apply_override_recovery :: proc(replay: ^Social_Replay, match: ^Match, game: ^chess.Game) {
	final_ply := len(game.moves)
	if final_ply < 3 || !is_mate(game.outcome) || game.moves[final_ply - 1].piece.side != match.human_side do return
	override_ply := final_ply - 3
	for index := len(match.social_decisions) - 1; index >= 0; index -= 1 {
		decision := match.social_decisions[index]
		if decision.offer.ply > override_ply do continue
		if decision.offer.ply == override_ply && decision.kind == .Override &&
		   every_reply_allows_mate(game, override_ply + 1) {
			emit_social_effect(replay, .Override_Recovery, decision.offer.id, final_ply, decision.offer.speaker,
				SOCIAL_WEIGHTS.recovery_trust)
		}
		return
	}
}

// A winning outcome is insufficient proof by itself. Every legal opponent reply must permit mate.
@(private)
every_reply_allows_mate :: proc(game: ^chess.Game, after_ply: int) -> bool {
	if after_ply > MAX_RECOVERY_HISTORY do return false
	root := game.positions[after_ply]
	for index := after_ply - 1; index >= 0; index -= 1 {
		receipt := game.moves[index]
		if receipt.piece.kind == .Pawn || receipt.captured.kind != .Empty do break
		root.half_moves += 1
	}
	reply_game := chess.Game{position = root}
	defer chess.destroy_game(&reply_game)
	append(&reply_game.positions, ..game.positions[:after_ply + 1])
	cursor: chess.Move_Cursor
	positions := MAX_RECOVERY_POSITIONS
	for reply, found := chess.next_legal_move(&root, &cursor); found;
	    reply, found = chess.next_legal_move(&root, &cursor) {
		positions -= 1
		if positions < 0 || !chess.play(&reply_game, reply) || reply_game.outcome != .Playing ||
		   !has_immediate_mate(&reply_game.position, &positions) {
			return false
		}
		pop(&reply_game.moves)
		pop(&reply_game.positions)
		reply_game.position = root
	}
	return true
}

@(private)
has_immediate_mate :: proc(position: ^chess.Position, remaining: ^int) -> bool {
	cursor: chess.Move_Cursor
	for move, found := chess.next_legal_move(position, &cursor); found;
	    move, found = chess.next_legal_move(position, &cursor) {
		remaining^ -= 1
		if remaining^ < 0 do return false
		next, legal := chess.preview_position(position, move)
		if legal && chess.is_in_check(&next, next.turn) {
			_, has_escape := chess.first_legal_move(&next)
			if !has_escape do return true
		}
	}
	return false
}
