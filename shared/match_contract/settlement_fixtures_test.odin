package match_contract

import "core:testing"
import "../chess"

@(test)
reconnect_uses_ply_for_gap_and_revision_for_stale_updates :: proc(test: ^testing.T) {
	cursor := Move_Cursor{"fixture_match", 8, 6, "move_6"}
	duplicate := Event_Header{"fixture_match", "move_6", VERSION, 8, 6}
	testing.expect_value(test, classify_replayed_move(cursor, duplicate), Replay_Disposition.Ignore)

	stale := Event_Header{"fixture_match", "conflicting_move", VERSION, 8, 7}
	testing.expect_value(test, classify_replayed_move(cursor, stale), Replay_Disposition.Ignore)

	move_after_metadata_change := Event_Header{"fixture_match", "move_7", VERSION, 10, 7}
	testing.expect_value(test, classify_replayed_move(cursor, move_after_metadata_change), Replay_Disposition.Apply)

	gap := Event_Header{"fixture_match", "move_8", VERSION, 11, 8}
	testing.expect_value(test, classify_replayed_move(cursor, gap), Replay_Disposition.Refresh)
	snapshot := Move_Cursor{"fixture_match", 11, 8, "move_8"}
	testing.expect_value(test, classify_replayed_move(snapshot, gap), Replay_Disposition.Ignore)
}

@(test)
finished_match_rates_both_memory_policies_through_one_settlement_key :: proc(test: ^testing.T) {
	fixture := starting_fixture()
	defer chess.destroy_game(&fixture.game)
	last_move := fixture_moves(test, &fixture, {"f2f3", "e7e5", "g2g4", "d8h4"})
	testing.expect_value(test, fixture.game.outcome, chess.Outcome.Black_Mates)

	finished := Match_Finished{
		header = {last_move.header.match_id, "result", VERSION, fixture.revision, last_move.header.ply},
		setup = {
			id = last_move.header.match_id,
			seats = {
				.White = {"human", .Human, .Remember},
				.Black = {"engine", .Engine, .Obliviate},
			},
			rules_version = 1,
			rating = Rating_Policy{"wizards", 2},
		},
		result = .Black_Win,
		reason = .Checkmate,
		finalization_order = u64(4),
	}
	testing.expect_value(test, finished.header.ply, last_move.header.ply)
	testing.expect_value(test, finished.header.revision, last_move.header.revision)
	testing.expect(test, finished.setup.time_control == nil)
	testing.expect(test, settles_lifetime(finished.setup, .White))
	testing.expect(test, !settles_lifetime(finished.setup, .Black))

	first, eligible := rating_input(finished)
	testing.expect(test, eligible)
	testing.expect_value(test, first.key, Rating_Settlement_Key{"wizards", "fixture_match"})
	testing.expect_value(test, first.players[.Black], Player_ID("engine"))
	testing.expect_value(test, first.result, Final_Result.Black_Win)
	testing.expect_value(test, first.finalization_order, u64(4))

	finished.setup.seats[.White].memory = .Obliviate
	finished.setup.seats[.Black].memory = .Remember
	repeated, still_eligible := rating_input(finished)
	testing.expect(test, still_eligible)
	testing.expect_value(test, first, repeated)

	finished.result = .Draw
	_, inconsistent_eligible := rating_input(finished)
	testing.expect(test, !inconsistent_eligible)

	finished.result = .No_Result
	finished.reason = .Canceled
	_, canceled_eligible := rating_input(finished)
	testing.expect(test, !canceled_eligible)
}

@(test)
bargain_override_and_peer_effects_have_distinct_causal_keys :: proc(test: ^testing.T) {
	committed := Committed_Decision{"bargain", .Bargain, 5, "queen", Match_Piece_ID("rook")}
	at_commit := Progression_Effect{
		key = {
			match_id = "fixture_match",
			cause_id = "move_sparing_queen",
			offer_id = committed.offer_id,
			policy_version = 1,
			stage = .Bargain_Committed,
			recipient = Commander_Recipient{"player", "rook"},
		},
		side = .White,
		reason = "Substitute accepted",
	}

	at_capture := at_commit
	at_capture.key.cause_id = "move_capturing_rook"
	at_capture.key.stage = .Substitute_Captured
	at_capture.reason = "Substitute captured"

	peer_effect := at_commit
	peer_effect.key.recipient = Peer_Recipient{"rook", "queen"}
	testing.expect(test, at_capture.key != at_commit.key)
	testing.expect(test, peer_effect.key != at_commit.key)

	penalty := at_commit
	penalty.key.offer_id = "override"
	penalty.key.cause_id = "move_overruling_objection"
	penalty.key.stage = .Override_Committed

	recovery := penalty
	recovery.key.cause_id = "analysis_supporting_move"
	recovery.key.stage = .Override_Recovery
	testing.expect(test, penalty.key != recovery.key)
	testing.expect_value(test, recovery.key.offer_id, penalty.key.offer_id)
}

@(test)
assessment_distinguishes_actual_capture_from_tactical_judgment :: proc(test: ^testing.T) {
	assessment := Assessment_Evidence{
		match_id = "fixture_match",
		cause_id = "move_capturing_rook",
		ply = 18,
		mover_id = "queen",
		affected_id = Match_Piece_ID("rook"),
		profile_version = 1,
	}
	testing.expect_value(test, assessment.kind, Assessment_Kind.Unknown)
	testing.expect_value(test, assessment.confidence, Assessment_Confidence.Unassessed)

	kinds := [?]Assessment_Kind{.Ordinary_Trade, .Sound_Sacrifice, .Avoidable_Loss}
	for kind in kinds {
		evidence := assessment
		evidence.kind = kind
		evidence.confidence = .Sufficient
		evidence.engine_version = "fixture_evaluator"
		testing.expect(test, evidence != assessment)
		testing.expect_value(test, evidence.cause_id, assessment.cause_id)
		testing.expect_value(test, evidence.affected_id, assessment.affected_id)
	}
}

@(test)
roster_identity_survives_color_change :: proc(test: ^testing.T) {
	roster := Roster_Piece{"persistent_pawn_e", "owner", .Pawn, 4}
	white_piece := Piece_Binding{"white_match_pawn", roster.id, .White, chess.square_at(4, 1), 1}
	black_piece := Piece_Binding{"black_match_pawn", roster.id, .Black, chess.square_at(4, 6), 1}
	testing.expect_value(test, white_piece.roster_piece_id, black_piece.roster_piece_id)
	testing.expect(test, white_piece.id != black_piece.id)
	testing.expect(test, white_piece.side != black_piece.side)
	testing.expect_value(test, chess.file_of(white_piece.initial_square), int(roster.original_file))
	testing.expect_value(test, chess.file_of(black_piece.initial_square), int(roster.original_file))
}
