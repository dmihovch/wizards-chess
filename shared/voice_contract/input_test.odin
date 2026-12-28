package voice_contract

import "core:testing"
import "../chess"

fixture_microphone :: proc(owner_player_id: string) -> Microphone_Session {
	return {
		id = "mic-1",
		binding = {FIXTURE_SEATS.match_id, "friendly-knight", owner_player_id},
		generation = 1,
		scope = .Conversation,
		active = true,
	}
}

fixture_transcript :: proc(session: Microphone_Session, stage: Transcript_Stage) -> Transcript {
	return {
		version = VERSION,
		source = {session.id, "utterance-1", session.generation},
		stage = stage,
		board_revision = FIXTURE_REVISION,
		text = "Hold your nerve, knight.",
	}
}

@(test)
a_seated_player_can_talk_to_a_friendly_piece_off_turn :: proc(test: ^testing.T) {
	game := chess.new_game()
	defer chess.destroy_game(&game)
	testing.expect_value(test, game.position.turn, chess.Side.White)
	session := fixture_microphone("birch")
	conversation := Conversation_Request{
		version = VERSION,
		match_id = FIXTURE_SEATS.match_id,
		request_id = "talk-1",
		piece_id = session.binding.piece_id,
		input = Quick_Action.Encourage,
	}
	testing.expect(test, can_start_conversation(FIXTURE_SEATS, session.binding, conversation, "birch", 32))
	testing.expect(test, !can_start_conversation(FIXTURE_SEATS, session.binding, conversation, "alder", 32))
	conversation.input = Typed_Reply{"Eyes open."}
	testing.expect(test, can_start_conversation(FIXTURE_SEATS, session.binding, conversation, "birch", 32))
	testing.expect(test, !can_start_conversation(FIXTURE_SEATS, session.binding, conversation, "birch", 4))

	transcript := fixture_transcript(session, .Partial)
	conversation.input = transcript.source
	testing.expect(test, !can_start_conversation(FIXTURE_SEATS, session.binding, conversation, "birch", 32))
	testing.expect(test, !can_submit_spoken_conversation(FIXTURE_SEATS, session, conversation, transcript, "birch", 32))
	transcript.stage = .Final
	testing.expect(test, can_submit_spoken_conversation(FIXTURE_SEATS, session, conversation, transcript, "birch", 32))
	session.active = false
	testing.expect(test, !can_submit_spoken_conversation(FIXTURE_SEATS, session, conversation, transcript, "birch", 32))
	testing.expect_value(test, len(game.moves), 0)
}

@(test)
only_a_matching_confirmation_can_submit_a_spoken_move_draft :: proc(test: ^testing.T) {
	game := chess.new_game()
	defer chess.destroy_game(&game)
	match := Move_Context{FIXTURE_SEATS, FIXTURE_REVISION, &game}
	session := fixture_microphone("alder")
	move, parsed := chess.parse_uci("g1f3")
	testing.expect(test, parsed)

	transcript := fixture_transcript(session, .Partial)
	transcript.text = "Knight to f3."
	_, partial_allowed := draft_spoken_move(match, session, transcript, "alder", "draft-1", move, 32)
	testing.expect(test, !partial_allowed)

	transcript.stage = .Final
	draft, allowed := draft_spoken_move(match, session, transcript, "alder", "draft-1", move, 32)
	testing.expect(test, allowed)
	testing.expect_value(test, len(game.moves), 0)

	confirm := Spoken_Order_Confirmation{VERSION, draft.id, draft.match_id, draft.revision, move}
	testing.expect(test, !can_confirm_spoken_move(match, "alder", draft, {}))
	testing.expect(test, !can_confirm_spoken_move(match, "birch", draft, confirm))
	changed_revision := match
	changed_revision.revision += 1
	testing.expect(test, !can_confirm_spoken_move(changed_revision, "alder", draft, confirm))
	_, stale_allowed := draft_spoken_move(changed_revision, session, transcript, "alder", "draft-2", move, 32)
	testing.expect(test, !stale_allowed)

	different_move, _ := chess.parse_uci("g1h3")
	different := confirm
	different.move = different_move
	testing.expect(test, !can_confirm_spoken_move(match, "alder", draft, different))
	illegal_move, _ := chess.parse_uci("g1g5")
	_, illegal_allowed := draft_spoken_move(match, session, transcript, "alder", "draft-3", illegal_move, 32)
	testing.expect(test, !illegal_allowed)
	stale_microphone := session
	stale_microphone.generation += 1
	_, stale_mic_allowed := draft_spoken_move(match, stale_microphone, transcript, "alder", "draft-4", move, 32)
	testing.expect(test, !stale_mic_allowed)
	black_session := fixture_microphone("birch")
	black_transcript := fixture_transcript(black_session, .Final)
	black_move, _ := chess.parse_uci("g8f6")
	_, off_turn_allowed := draft_spoken_move(match, black_session, black_transcript, "birch", "draft-5", black_move, 32)
	testing.expect(test, !off_turn_allowed)

	testing.expect(test, can_confirm_spoken_move(match, "alder", draft, confirm))
	testing.expect_value(test, len(game.moves), 0)
	testing.expect(test, chess.play(&game, confirm.move))
	testing.expect_value(test, len(game.moves), 1)
	testing.expect(test, !can_confirm_spoken_move(match, "alder", draft, confirm))
}

@(test)
single_take_and_mixed_cue_share_a_versioned_voice_profile :: proc(test: ^testing.T) {
	profile := Voice_Profile{
		id = "estate-knight", locale = "en-GB", version = 1,
		approved_delivery_tags = {"calm", "firm"}, rights_reference = "owner-permission-1",
	}
	pack := Recording_Pack{
		id = "knight-cues", profile_id = profile.id, rights_reference = profile.rights_reference, version = 2,
		cues = {
			{id = "salute", caption = "Very good, commander.", clips = {{asset_id = "salute-take", trim_end_millis = 900}}},
			{id = "warn", caption = "Steady. Keep your eyes open.", clips = {
				{asset_id = "steady", trim_end_millis = 400, gain_db = -1, gap_after_millis = 25, crossfade_to_next_millis = 5},
				{asset_id = "eyes-open", trim_end_millis = 650},
			}},
		},
	}
	authorized_stream := fixture_line("recorded-line-1", .Conversation, .Owner).stream
	requests := [2]Speech_Request{}
	for cue, index in pack.cues {
		requests[index] = {
			profile_id = profile.id,
			locale = profile.locale,
			source = Recording_Cue_Reference{pack.id, pack.version, cue.id},
		}
		cue_descriptor := Audio_Stream_Descriptor{
			version = VERSION, stream = authorized_stream,
			audience = .Owner, origin = .Owner_Recording, codec = .PCM, channels = 1,
			recording_version = pack.version,
		}
		testing.expect(test, cue_descriptor.recording_version != nil && cue.caption != "")
	}
	testing.expect_value(test, pack.profile_id, profile.id)
	testing.expect_value(test, len(pack.cues[0].clips), 1)
	testing.expect_value(test, len(pack.cues[1].clips), 2)
	testing.expect(test, requests[0].source != requests[1].source)
}
