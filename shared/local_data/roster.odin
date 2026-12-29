package local_data

import "core:strings"
import "core:unicode/utf8"
import "../chess"
import "../match_contract"

ROSTER_SIZE :: 16
INITIAL_TRUST :: 50
MAX_PIECE_NAME_BYTES :: 28

Evidence_Link :: struct {
	match_index, ply: int,
}

Piece_Progress :: struct {
	games, moves, captures, losses, good_moves, blunders: int,
	trust: Maybe(int),
	capture_link, loss_link, tactic_link: Evidence_Link,
	social_link: Evidence_Link,
}

@(private)
Social_Summary :: struct {
	trust: [ROSTER_SIZE]i8,
	allegiance: [ROSTER_SIZE][ROSTER_SIZE]i8,
	latest_ply: [ROSTER_SIZE]int,
}

piece_trust :: proc(piece: Piece_Progress) -> int {
	value, known := piece.trust.?
	return value if known else INITIAL_TRUST
}

roster_slot :: proc(origin: chess.Square) -> int {
	rank := chess.rank_of(origin)
	return chess.file_of(origin) + (8 if rank == 1 || rank == 6 else 0)
}

valid_piece_name :: proc(name: string) -> bool {
	if len(name) > MAX_PIECE_NAME_BYTES || !utf8.valid_string(name) do return false
	for character in name {
		if character < 32 || character == 127 do return false
	}
	return strings.trim_space(name) == name
}

// Project only a newly published result, or one validated result at a time in archive order.
project_settlement :: proc(profile: ^Profile, match_index: int, game: ^chess.Game) {
	match := &profile.matches[match_index]
	result, settled := match.settlement.?
	if !settled do return
	profile.rating = result.rating.after
	setup, eligible := match.progression.?
	if !eligible || setup.memory != .Remember do return
	for &piece in profile.roster do piece.games += 1
	origins := match_contract.starting_piece_origins()
	for receipt, index in game.moves {
		link := Evidence_Link{match_index, index + 1}
		if receipt.piece.side == match.human_side {
			piece := &profile.roster[roster_slot(origins[receipt.move.from])]
			piece.moves += 1
			if receipt.captured.kind != .Empty {
				piece.captures += 1
				piece.capture_link = link
			}
		} else if receipt.captured.kind != .Empty {
			piece := &profile.roster[roster_slot(origins[receipt.captured_at])]
			piece.losses += 1
			piece.loss_link = link
		}
		match_contract.update_piece_origins(&origins, receipt)
	}
	if start, enabled := match.social_start.?; enabled && len(match.social_decisions) > 0 {
		if match.social_summary == nil do match.social_summary = new(Social_Summary)
		summary := match.social_summary
		replay, _ := replay_social(match, game, start, nil, false)
		summary.latest_ply = replay.latest_ply
		for observer in 0..<ROSTER_SIZE {
			summary.trust[observer] = i8(replay.state.trust[observer] - int(start.trust[observer]))
			for subject in 0..<ROSTER_SIZE {
				summary.allegiance[observer][subject] =
					i8(replay.state.allegiance[observer][subject] - int(start.allegiance[observer][subject]))
			}
		}
	}
}

// Apply each match's trust evidence together, even when an assessment finishes after a newer game.
refresh_roster_tactics :: proc(profile: ^Profile) {
	profile.allegiance = {}
	for &piece in profile.roster {
		piece.good_moves, piece.blunders, piece.trust, piece.tactic_link = 0, 0, nil, {}
		piece.social_link = {}
	}
	for match, index in profile.matches {
		result, settled := match.settlement.?
		if !settled do continue
		deltas: [ROSTER_SIZE]int
		if summary := match.social_summary; summary != nil {
			for trust, observer in summary.trust {
				deltas[observer] = int(trust)
				if ply := summary.latest_ply[observer]; ply > 0 do profile.roster[observer].social_link = {index, ply}
				for change, subject in summary.allegiance[observer] {
					if change == 0 do continue
					before := peer_allegiance(profile, observer, subject)
					profile.allegiance[observer][subject] = u8(clamp(before + int(change), 0, 100))
				}
			}
		}
		if tactic, assessed := result.tactic.?; assessed {
			piece := &profile.roster[tactic.roster_index]
			if tactic.kind == .Good_Move {
				piece.good_moves += 1
				deltas[tactic.roster_index] += 2
			} else {
				piece.blunders += 1
				deltas[tactic.roster_index] -= 3
			}
			piece.tactic_link = {index, tactic.ply}
		}
		for delta, piece_index in deltas {
			if delta == 0 do continue
			piece := &profile.roster[piece_index]
			piece.trust = clamp(piece_trust(piece^) + clamp(delta, -SOCIAL_MATCH_CAP, SOCIAL_MATCH_CAP), 0, 100)
		}
	}
}
