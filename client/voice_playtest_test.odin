package client

import "core:testing"
import "../shared/chess"
import "../shared/local_data"

@(test)
spoken_order_fixture_only_creates_a_revision_bound_draft :: proc(test: ^testing.T) {
	app := App{game = chess.new_game()}
	defer chess.destroy_game(&app.game)
	defer local_data.destroy_profile(&app.profile)
	append(&app.profile.matches, local_data.new_match(.White, .Easy, 0))
	voice := &app.voice
	move, _ := chess.parse_uci("e2e4")
	app.board_view.focus = move.from
	if !testing.expect(test, bind_voice_input(&app, .Conversation, move.from)) do return
	generation := voice.input_generation
	accept_voice_transcript(&app, "move to echo four", generation)
	if !testing.expect(test, has_voice_order(&app)) do return
	confirmed, allowed := confirmed_voice_order(&app)
	testing.expect(test, allowed)
	testing.expect_value(test, confirmed, move)
	testing.expect_value(test, len(app.game.moves), 0)

	app.generation += 1
	_, allowed = confirmed_voice_order(&app)
	testing.expect(test, !allowed)
	testing.expect(test, bind_voice_input(&app, .Match, move.from))
	accept_voice_transcript(&app, "move echo two to echo four", generation)
	testing.expect(test, !has_voice_order(&app))
	accept_voice_transcript(&app, "move echo two to echo four", voice.input_generation)
	testing.expect(test, has_voice_order(&app))
	other_piece, _ := chess.parse_square("d2")
	app.board_view.focus = other_piece
	_, allowed = confirmed_voice_order(&app)
	testing.expect(test, !allowed)
	cancel_voice_input(voice)
	testing.expect(test, !has_voice_order(&app))
}

@(test)
conversation_scope_rejects_an_order_to_a_different_piece :: proc(test: ^testing.T) {
	app := App{game = chess.new_game()}
	defer chess.destroy_game(&app.game)
	defer local_data.destroy_profile(&app.profile)
	append(&app.profile.matches, local_data.new_match(.White, .Easy, 0))
	focus, _ := chess.parse_square("d2")
	if !testing.expect(test, bind_voice_input(&app, .Conversation, focus)) do return
	accept_voice_transcript(&app, "move echo two to echo four", app.voice.input_generation)
	testing.expect(test, !has_voice_order(&app))
	testing.expect_value(test, app.voice.input_state, Voice_Input_State.No_Command)
	testing.expect(test, bind_voice_input(&app, .Match, focus))
	accept_voice_transcript(&app, "move echo two to echo five", app.voice.input_generation)
	testing.expect(test, !has_voice_order(&app))
	testing.expect_value(test, app.voice.input_state, Voice_Input_State.Illegal_Command)
}
